import Foundation

struct SongNote: Equatable, Sendable {
    var midi: Midi?
    var start: Double
    var beats: Double
    var bar: Int

    var end: Double { start + beats }
}

struct ChordChange: Equatable, Sendable {
    var chord: Chord
    var start: Double
}

struct Stroke: Equatable, Sendable {
    var chord: Chord
    var start: Double
    var notes: [Int]
    var string: Int
}

struct Song: Equatable, Sendable {
    static let maxChords = 4
    static let maxWhiteKeys = 10
    static let lowest: Midi = 55
    static let highest: Midi = 84

    var title: String
    var englishTitle: String?
    var bpm: Double
    var beatsPerStrum: Int
    var art: String
    var notes: [SongNote]
    var chords: [ChordChange]

    var length: Double { notes.last?.end ?? 0 }
    var secondsPerBeat: Double { 60 / bpm }
    var hasGuitar: Bool { !chords.isEmpty }

    var pitches: ClosedRange<Midi> {
        let all = notes.compactMap(\.midi)
        return (all.min() ?? Pitch.middleC)...(all.max() ?? Pitch.middleC)
    }

    var chordSet: [Chord] {
        chords.reduce(into: []) { if !$0.contains($1.chord) { $0.append($1.chord) } }
    }

    func chord(at beat: Double) -> Chord? {
        chords.last { $0.start <= beat + 0.001 }?.chord
    }

    func chordToStrum(at beat: Double) -> Chord? {
        let step = Double(beatsPerStrum)
        return chord(at: ((beat + 0.001) / step).rounded(.down) * step)
    }

    var strokes: [Stroke] {
        guard hasGuitar else { return [] }
        let step = Double(beatsPerStrum)
        return stride(from: 0, to: length - 0.001, by: step).compactMap { start in
            guard let chord = chord(at: start) else { return nil }
            let inside = notes.indices.filter {
                notes[$0].midi != nil && notes[$0].start >= start - 0.001
                    && notes[$0].start < start + step - 0.001
            }
            let sung = inside.first ?? notes.lastIndex { $0.midi != nil && $0.start <= start + 0.001 }
            let string = chord.string(for: sung.flatMap { notes[$0].midi })
            return Stroke(chord: chord, start: start, notes: inside, string: string)
        }
    }

    @MainActor var displayTitle: String {
        guard let englishTitle, Language.current == .english else { return title }
        return englishTitle
    }
}
