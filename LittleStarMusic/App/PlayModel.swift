import SwiftUI

@MainActor
final class PlayModel: ObservableObject {
    static let hintDelay = 4.0
    private static let tuneLevel: Float = 0.75

    let song: Song?
    let instrument: Instrument
    let chords: [Chord]
    @Published var voice: Voice
    @Published private(set) var guide: Guide?
    @Published private(set) var isDemo = false
    @Published private(set) var isCelebrating = false
    @Published private(set) var isHinting = false
    @Published var selectedChord: Chord
    @Published private(set) var demoKeys: Set<Midi> = []
    @Published private(set) var autoStrums = 0

    private let sound: SoundEngine
    private var held: [Midi: SoundEngine.NoteID] = [:]
    private var demo: Task<Void, Never>?
    private var hint: Task<Void, Never>?

    init(song: Song?, instrument: Instrument, voice: Voice, sound: SoundEngine) {
        self.song = song
        self.instrument = instrument
        self.voice = voice
        self.sound = sound
        let chords = song.map(\.chordSet).flatMap { $0.isEmpty ? nil : $0 } ?? Chord.freePlay
        self.chords = chords
        selectedChord = chords[0]
        guide = song.map { Guide(song: $0, instrument: instrument) }
        waitForHint()
    }

    var nextMidi: Midi? { isDemo || isCelebrating ? nil : guide?.nextMidi }
    var nextChord: Chord? { isDemo || isCelebrating ? nil : guide?.nextStroke?.chord }
    var litStroke: Stroke? { isCelebrating ? nil : guide?.nextStroke }

    func press(_ midi: Midi) {
        if let old = held[midi] { sound.lift(old, voice: voice) }
        held[midi] = sound.play(midi, voice: voice)
        guard !isDemo, !isCelebrating, guide?.press(midi) == true else { return }
        moved()
    }

    func lift(_ midi: Midi) {
        guard let note = held.removeValue(forKey: midi) else { return }
        sound.lift(note, voice: voice)
    }

    func pluck(string: Int, velocity: Float, counts: Bool) -> Bool {
        sound.play(selectedChord.strings[string], voice: voice, velocity: velocity, string: string)
        guard counts, !isDemo, !isCelebrating, let stroke = guide?.pluck(string: string, chord: selectedChord) else {
            return false
        }
        playTune(of: stroke)
        moved()
        return true
    }

    func choose(_ chord: Chord) { selectedChord = chord }

    func preview() {
        if instrument == .guitar {
            strumAlone(velocity: 0.8)
        } else {
            let note = sound.play(Pitch.middleC, voice: voice)
            let voice = voice
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                sound.lift(note, voice: voice)
            }
        }
    }

    func toggleDemo() {
        if isDemo {
            stop()
            restart()
        } else if let song {
            demo?.cancel()
            hint?.cancel()
            isHinting = false
            isCelebrating = false
            isDemo = true
            guide = Guide(song: song, instrument: instrument)
            demo = Task { [weak self] in await self?.runDemo(song) }
        }
    }

    func stop() {
        demo?.cancel()
        demo = nil
        hint?.cancel()
        isDemo = false
        isHinting = false
        demoKeys = []
        for note in held.values { sound.lift(note, voice: voice) }
        held = [:]
    }

    func pause() {
        let startsOver = isDemo || isCelebrating
        stop()
        if startsOver { restart() } else { waitForHint() }
    }

    private func restart() {
        isCelebrating = false
        guide = song.map { Guide(song: $0, instrument: instrument) }
        waitForHint()
    }

    private func moved() {
        guard guide?.isFinished == true else { return waitForHint() }
        hint?.cancel()
        isHinting = false
        celebrate()
    }

    private func celebrate() {
        isCelebrating = true
        demo = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            self?.restart()
        }
    }

    private func waitForHint() {
        hint?.cancel()
        isHinting = false
        guard guide != nil else { return }
        hint = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.hintDelay * 1e9))
            guard !Task.isCancelled else { return }
            self?.isHinting = true
        }
    }

    private func strumAlone(velocity: Float) {
        for (string, midi) in selectedChord.strings.enumerated() {
            sound.play(midi, voice: voice, velocity: velocity, after: Double(string) * 0.022, string: string)
        }
        autoStrums += 1
    }

    private func playTune(of stroke: Stroke) {
        guard let song else { return }
        for index in stroke.notes {
            let note = song.notes[index]
            guard let midi = note.midi else { continue }
            sound.play(
                midi, voice: .piano, velocity: Self.tuneLevel,
                after: (note.start - stroke.start) * song.secondsPerBeat)
        }
    }

    private func runDemo(_ song: Song) async {
        let begin = CACurrentMediaTime() + 0.4
        func wait(until beat: Double) async -> Bool {
            let left = begin + beat * song.secondsPerBeat - CACurrentMediaTime()
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1e9)) }
            return !Task.isCancelled
        }
        if instrument == .keyboard {
            for note in song.notes {
                guard let midi = note.midi else { continue }
                guard await wait(until: note.start) else { return }
                let id = sound.play(midi, voice: voice)
                demoKeys = [midi]
                let running = await wait(until: note.end - min(0.15, note.beats * 0.2))
                sound.lift(id, voice: voice)
                demoKeys = []
                guard running else { return }
                guide?.advance()
            }
        } else {
            for stroke in guide?.strokes ?? [] {
                guard await wait(until: stroke.start) else { return }
                selectedChord = stroke.chord
                strumAlone(velocity: 0.75)
                playTune(of: stroke)
                guard await wait(until: stroke.start + Double(song.beatsPerStrum) * 0.9) else { return }
                guide?.advance()
            }
        }
        guard await wait(until: song.length + 0.5) else { return }
        isDemo = false
        restart()
    }
}
