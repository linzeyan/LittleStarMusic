struct Guide: Equatable {
    let song: Song
    let strokes: [Stroke]
    let instrument: Instrument
    private(set) var position = 0

    init(song: Song, instrument: Instrument) {
        self.song = song
        self.instrument = instrument
        strokes = song.strokes
        skipRests()
    }

    var isFinished: Bool {
        position >= (instrument == .keyboard ? song.notes.count : strokes.count)
    }

    var nextMidi: Midi? {
        guard instrument == .keyboard, !isFinished else { return nil }
        return song.notes[position].midi
    }

    var nextStroke: Stroke? {
        guard instrument == .guitar, !isFinished else { return nil }
        return strokes[position]
    }

    var noteIndex: Int {
        if instrument == .keyboard { return min(position, song.notes.count - 1) }
        guard let stroke = nextStroke else { return song.notes.count - 1 }
        return stroke.notes.first ?? song.notes.lastIndex { $0.start <= stroke.start + 0.001 } ?? 0
    }

    mutating func press(_ midi: Midi) -> Bool {
        guard let next = nextMidi, Pitch.pitchClass(next) == Pitch.pitchClass(midi) else { return false }
        advance()
        return true
    }

    mutating func pluck(string: Int, chord: Chord) -> Stroke? {
        guard let stroke = nextStroke, stroke.chord == chord, stroke.string == string else { return nil }
        advance()
        return stroke
    }

    mutating func advance() {
        guard !isFinished else { return }
        position += 1
        skipRests()
    }

    private mutating func skipRests() {
        guard instrument == .keyboard else { return }
        while position < song.notes.count, song.notes[position].midi == nil { position += 1 }
    }
}
