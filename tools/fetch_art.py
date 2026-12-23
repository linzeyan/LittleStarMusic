# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow"]
# ///
"""Fetch the song pictures into LittleStarMusic/Resources/Art.

One 256 px PNG per `art:` code point used by Resources/Songs, plus a few extra for the
songs families write, from Microsoft Fluent Emoji (3D, MIT) at a pinned commit. The
licence is saved beside them and shown in the app.

Usage: uv run tools/fetch_art.py
"""

from __future__ import annotations

import io
import json
import re
import shutil
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "LittleStarMusic" / "Resources"
OUT = RESOURCES / "Art"
COMMIT = "1ffb34c752ecf5d402f04cfb4b392c77f57c54bc"
RAW = f"https://raw.githubusercontent.com/microsoft/fluentui-emoji/{COMMIT}/"
TREE = f"https://api.github.com/repos/microsoft/fluentui-emoji/git/trees/{COMMIT}?recursive=1"
SIZE = 256
EXTRA = ["2b50", "1f43b", "1f431", "1f436", "1f430", "1f697", "1f682", "1f33b", "1f308", "1f353", "1f388", "1f680"]


def get(url: str) -> bytes:
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()


def raw(path: str) -> bytes:
    return get(RAW + urllib.parse.quote(path))


def main() -> int:
    songs = (RESOURCES / "Songs").glob("*.txt")
    wanted = {m for s in songs for m in re.findall(r"^art: *(\S+)", s.read_text(encoding="utf-8"), re.M)}
    wanted |= set(EXTRA)
    paths = [entry["path"] for entry in json.loads(get(TREE))["tree"]]
    metas = [p for p in paths if p.endswith("/metadata.json")]
    with ThreadPoolExecutor(32) as pool:
        codes = pool.map(lambda p: json.loads(raw(p))["unicode"], metas)
        pictures = {}
        for meta, unicode in zip(metas, codes):
            code = "-".join(c for c in unicode.split() if c != "fe0f")
            folder = meta.removesuffix("metadata.json")
            mine = sorted(p for p in paths if p.startswith(folder) and "/3D/" in p and p.endswith(".png"))
            if code in wanted and mine:
                pictures[code] = next((p for p in mine if "/Default/" in p), mine[0])
        if missing := wanted - pictures.keys():
            print(f"no picture for: {' '.join(sorted(missing))}", file=sys.stderr)
            return 1
        images = dict(zip(pictures, pool.map(raw, pictures.values())))
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    for code, png in images.items():
        image = Image.open(io.BytesIO(png)).convert("RGBA")
        image.thumbnail((SIZE, SIZE), Image.LANCZOS)
        square = Image.new("RGBA", (SIZE, SIZE))
        square.paste(image, ((SIZE - image.width) // 2, (SIZE - image.height) // 2))
        square.save(OUT / f"{code}.png")
    (OUT / "LICENSE").write_bytes(raw("LICENSE"))
    print(f"{len(images)} pictures")
    return 0


if __name__ == "__main__":
    sys.exit(main())
