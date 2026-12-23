# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy", "scipy", "soundfile"]
# ///
"""Build the instrument samples in LittleStarMusic/Resources/Samples.

Downloads the CC0 recordings at pinned commits (cached in build/samples-src), picks the
notes the app can sound, trims, mixes to mono, evens out the levels, bakes a seamless
loop into the organs, and writes one ALAC file per note plus manifest.json.

Usage: uv run tools/build_samples.py          (needs macOS afconvert)
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "LittleStarMusic" / "Resources" / "Samples"
CACHE = ROOT / "build" / "samples-src"
SR = 44100

VCSL = ("sgossner/VCSL", "c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e")
SHINY = ("sfzinstruments/karoryfer.shinyguitar", "57243cca85277dbcc120ce17c6178032f93c80f3")
FREEPATS = ("freepats/spanish-classical-guitar", "6f4eb1b092acc88f5448cea1a0001bd07b971af8")

KEYS = range(55, 85)
STRINGS = range(40, 68)


@dataclass(frozen=True)
class Voice:
    source: tuple[str, str]
    pattern: str
    notes: range
    seconds: float
    sounds_up: int = 0
    loop: bool = False


VOICES = {
    "piano": Voice(VCSL, r"Grand Piano, Kawai/Sustains/.*_v3_rr1", KEYS, 6),
    "electricPiano": Voice(VCSL, r"TX81Z/Piano 1/.*_vl2", KEYS, 5),
    "fmPiano": Voice(VCSL, r"TX81Z/FM Piano/.*_vl2", KEYS, 5),
    "pipeOrgan": Voice(VCSL, r"Pipe Organ/Quiet/", KEYS, 5, loop=True),
    "smallOrgan": Voice(VCSL, r"Renaissance Organ/8'/", KEYS, 5, loop=True),
    "glockenspiel": Voice(VCSL, r"/Glockenspiel/glock_medium_.*_01", KEYS, 5, sounds_up=24),
    "xylophone": Voice(VCSL, r"/Xylophone/Medium Mallets/.*_pp_01", KEYS, 2, sounds_up=12),
    "marimba": Voice(VCSL, r"/Marimba/.*_med_01", KEYS, 3),
    "classicalGuitar": Voice(FREEPATS, r"^samples/[A-G]#?\d\.flac$", STRINGS, 5),
    "steelGuitar": Voice(SHINY, r"Samples/acoustic/[a-g]b?\d_vl3_rr1_1", STRINGS, 5),
}


def get(url: str) -> bytes:
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()


def listing(source: tuple[str, str]) -> list[str]:
    repo, commit = source
    cached = CACHE / f"{repo.replace('/', '_')}-{commit[:8]}.json"
    if not cached.exists():
        cached.write_bytes(get(f"https://api.github.com/repos/{repo}/git/trees/{commit}?recursive=1"))
    return [entry["path"] for entry in json.loads(cached.read_text())["tree"]]


def named_note(path: str) -> int | None:
    match = re.search(r"(?:^|_)([A-Ga-g])(#|b)?(-?\d)(?=_|\.)", Path(path).name)
    if not match:
        return None
    step = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}[match[1].lower()]
    return step + {"#": 1, "b": -1, None: 0}[match[2]] + 12 * (int(match[3]) + 1)


def load(source: tuple[str, str], path: str) -> np.ndarray:
    repo, commit = source
    cached = CACHE / f"{repo.replace('/', '_')}_{path.replace('/', '_')}"
    if not cached.exists():
        cached.write_bytes(get(f"https://raw.githubusercontent.com/{repo}/{commit}/{urllib.parse.quote(path)}"))
    samples, rate = sf.read(cached, dtype="float32", always_2d=True)
    mono = samples.mean(1)
    if rate != SR:
        mono = resample_poly(mono, SR, rate)
    level = np.abs(mono)
    start = int(np.argmax(level > level.max() * 0.02))
    mono = mono[max(0, start - 44):].copy()
    mono[:44] *= np.linspace(0, 1, 44)
    return mono


def rough_pitch(samples: np.ndarray) -> float:
    """MIDI pitch by autocorrelation, good enough to tell octaves apart."""
    part = samples[3000 : 3000 + 32768]
    part = (part - part.mean()) * np.hanning(len(part))
    corr = np.fft.irfft(np.abs(np.fft.rfft(part, 2 * len(part))) ** 2)[: len(part)]
    peaks = [i for i in range(SR // 2500, SR // 60) if corr[i - 1] < corr[i] >= corr[i + 1]]
    top = max(corr[i] for i in peaks)
    return 69 + 12 * np.log2(SR / next(i for i in peaks if corr[i] > 0.9 * top) / 440)


def fine_pitch(samples: np.ndarray, note: int) -> float:
    """MIDI pitch of the fundamental, looked for within 60 cents of `note`."""
    part = samples[3000 : 3000 + SR]
    size = 1 << 19
    spectrum = np.abs(np.fft.rfft(part * np.hanning(len(part)), size))
    low, high = (int(440 * 2 ** ((note + d - 69) / 12) * size / SR) for d in (-0.6, 0.6))
    top = low + int(np.argmax(spectrum[low:high]))
    return 69 + 12 * np.log2(top * SR / size / 440)


def loudness(samples: np.ndarray) -> float:
    """A-weighted RMS of the first 0.4 s, what a tapped key sounds like."""
    part = samples[: int(0.4 * SR)]
    f = np.fft.rfftfreq(len(part), 1 / SR) + 1e-9
    weight = 12194**2 * f**4 / (
        (f**2 + 20.6**2) * np.sqrt((f**2 + 107.7**2) * (f**2 + 737.9**2)) * (f**2 + 12194**2)
    )
    return float(np.sqrt(np.sum(np.abs(np.fft.rfft(part) * weight) ** 2)) / len(part))


def looped(samples: np.ndarray, seconds: float) -> tuple[np.ndarray, int, int]:
    """Cut at `seconds` and crossfade the tail into the audio before the loop start, so
    jumping from the end back to the start is seamless."""
    fade = int(0.25 * SR)
    start = int(1.5 * SR)
    want = int(seconds * SR)
    head = samples[start - fade : start]
    best = max(
        range(want - SR // 20, want),
        key=lambda end: float(np.dot(samples[end - fade : end : 4], head[::4]))
        / float(np.linalg.norm(samples[end - fade : end : 4]) + 1e-9),
    )
    out = samples[:best].copy()
    t = np.linspace(0, 1, fade, dtype="float32")
    out[best - fade : best] = out[best - fade : best] * (1 - t) + head * t
    return out, start, best


def build(name: str, voice: Voice, work: Path) -> dict:
    named = {
        named_note(p): p
        for p in sorted(listing(voice.source))
        if re.search(voice.pattern, p) and p.lower().endswith((".wav", ".flac")) and named_note(p) is not None
    }
    if not named:
        raise SystemExit(f"{name}: no samples match {voice.pattern}")
    # The libraries disagree on which octave "C4" is: measure one sample to find out.
    middle = min(named, key=lambda n: abs(n - 60))
    octave = 12 * round((rough_pitch(load(voice.source, named[middle])) - middle) / 12)
    real = {n + octave: p for n, p in named.items()}
    chosen = sorted({min(real, key=lambda r: (abs(r - (n + voice.sounds_up)), r)) for n in voice.notes})

    notes = []
    for note in chosen:
        full = load(voice.source, real[note])
        measured = fine_pitch(full, note)
        if voice.loop:
            samples, loop_start, loop_end = looped(full, voice.seconds)
        else:
            samples, loop_start, loop_end = full[: int(voice.seconds * SR)].copy(), 0, 0
            tail = min(len(samples) // 3, SR // 2)
            samples[-tail:] *= np.linspace(1, 0, tail, dtype="float32")
        notes.append([note - voice.sounds_up, measured - voice.sounds_up, samples, loop_start, loop_end])

    levels = np.array([loudness(n[2]) for n in notes])
    target = float(np.median(levels))
    for entry, level in zip(notes, levels):
        entry[2] = entry[2] * float(np.clip(target / level, 0.5, 2.0))
    peak = max(float(np.abs(n[2]).max()) for n in notes)
    scale = 0.89 / peak

    folder = OUT / name
    folder.mkdir(parents=True)
    rows = []
    for note, measured, samples, loop_start, loop_end in notes:
        wav = work / f"{name}-{note}.wav"
        sf.write(wav, samples * scale, SR, subtype="PCM_16")
        file = f"{note}.m4a"
        subprocess.run(["afconvert", "-f", "m4af", "-d", "alac", str(wav), str(folder / file)], check=True)
        row = {"file": f"{name}/{file}", "pitch": round(measured, 3)}
        if loop_end:
            row |= {"loopStart": loop_start, "loopEnd": loop_end}
        rows.append(row)
    size = sum(f.stat().st_size for f in folder.iterdir()) / 1e6
    print(f"{name:16} {len(rows):2} notes {chosen[0]}–{chosen[-1]}  {size:4.1f} MB  octave {octave:+d}  "
          f"off by ≤ {max(abs(n[1] - n[0]) for n in notes) * 100:.0f} cents")
    return {"gain": round(0.05 / (target * scale), 3), "samples": rows}


def main() -> int:
    CACHE.mkdir(parents=True, exist_ok=True)
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    for source in {v.source for v in VOICES.values()}:
        listing(source)
    with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(len(VOICES)) as pool:
        done = pool.map(lambda item: (item[0], build(*item, Path(tmp))), VOICES.items())
        manifest = dict(done)
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
