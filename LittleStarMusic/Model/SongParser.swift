import Foundation

struct SongError: Error, Equatable {
    enum Reason: Equatable {
        case unknownSymbol(String)
        case unknownChord(String)
        case nothingToHold
        case tooManyChords
        case outOfRange(String)
        case tooWide
        case chordTooLate
        case chordOffStrum(String)
        case badNumber(String)
        case empty
    }

    var reason: Reason
    var range: Range<String.Index>?
}

extension SongError.Reason {
    @MainActor var message: String {
        switch self {
        case .unknownSymbol(let text):
            return tr("看不懂「\(text)」。可以用 1–7、0、-、|，以及 [C] 這樣的和弦。")
        case .unknownChord(let text):
            return tr("沒有「\(text)」這個和弦。可以用 C、Dm、Em、F、G、Am。")
        case .nothingToHold:
            return tr("「-」要放在一個音的後面。")
        case .tooManyChords:
            return tr("一首曲子最多四個不同的和弦。")
        case .outOfRange(let text):
            return tr("「\(text)」太高或太低，琴鍵上沒有這個音。")
        case .tooWide:
            return tr("最高音和最低音差太遠，最多十一個白鍵。")
        case .chordTooLate:
            return tr("第一個音前面就要有和弦。")
        case .chordOffStrum(let text):
            return tr("「\(text)」不在刷弦的那一拍上，移到前後一拍。")
        case .badNumber(let text):
            return tr("「\(text)」要填數字。")
        case .empty:
            return tr("寫下第一個音，例如 1 1 5 5。")
        }
    }
}

enum SongParser {
    private static let closing: Set<Character> = ["]", "】", "］"]
    static let bpmRange = 40.0...200.0
    private static let beatRange = 0.0625...8.0

    private static func split(_ text: String) -> (header: [String: Substring], body: String.Index) {
        var header: [String: Substring] = [:]
        var body = text.startIndex
        text.enumerateSubstrings(in: text.startIndex..., options: .byLines) { line, _, enclosing, stop in
            let parts = (line ?? "").split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let key = parts.first?.trimmingCharacters(in: .whitespaces),
                ["title", "en", "bpm", "strum", "art"].contains(key)
            else {
                stop = true
                return
            }
            header[key] = Substring(parts[1].trimmingCharacters(in: .whitespaces))
            body = enclosing.upperBound
        }
        return (header, body)
    }

    static func parse(_ text: String) throws -> Song {
        let (header, body) = split(text)

        func number(_ key: String, default fallback: Double, in range: ClosedRange<Double>) throws -> Double {
            guard let value = header[key] else { return fallback }
            guard let number = Double(value), range.contains(number) else {
                throw SongError(reason: .badNumber(String(value)), range: nil)
            }
            return number
        }

        var reader = Reader(beatsPerStrum: Int(try number("strum", default: 1, in: 1...6)))
        for token in tokens(in: text[body...]) { try reader.read(token) }
        return try reader.song(
            title: String(header["title"] ?? ""), englishTitle: header["en"].map(String.init),
            bpm: try number("bpm", default: 90, in: bpmRange), art: String(header["art"] ?? "2b50"))
    }

    static func body(of text: String) -> String { String(text[split(text).body...]) }

    static func text(title: String, bpm: Int, strum: Int, art: String, body: String) -> String {
        let oneLine = title.components(separatedBy: .newlines).joined(separator: " ")
        return "title: \(oneLine)\nbpm: \(bpm)\nstrum: \(strum)\nart: \(art)\n\(body)"
    }

    private static func tokens(in text: Substring) -> [Substring] {
        var found: [Substring] = []
        var start: String.Index?
        var index = text.startIndex
        func close(at end: String.Index) {
            if let from = start { found.append(text[from..<end]) }
            start = nil
        }
        while index < text.endIndex {
            let next = text.index(after: index)
            switch text[index] {
            case let c where c.isWhitespace:
                close(at: index)
            case "|", "-", "｜", "－", "–", "—":
                close(at: index)
                found.append(text[index..<next])
            case "[", "【", "［":
                close(at: index)
                let end = text[index...].firstIndex { closing.contains($0) }.map(text.index(after:)) ?? text.endIndex
                found.append(text[index..<end])
                index = end
                continue
            case let c
            where ("0"..."7").contains(c)
                && !(start.map { text[$0..<index] == "#" || text[$0..<index] == "b" } ?? false):
                close(at: index)
                start = index
            case "#", "b":
                close(at: index)
                start = index
            default:
                if start == nil { start = index }
            }
            index = next
        }
        close(at: text.endIndex)
        return found
    }

    private struct Reader {
        let beatsPerStrum: Int
        var notes: [SongNote] = []
        var chords: [ChordChange] = []
        var kinds: Set<Chord> = []
        var beat = 0.0
        var bar = 0
        var barHasNotes = false

        mutating func read(_ token: Substring) throws {
            func fail(_ reason: SongError.Reason) -> SongError {
                SongError(reason: reason, range: token.startIndex..<token.endIndex)
            }
            switch token.first {
            case "|", "｜":
                if barHasNotes { bar += 1 }
                barHasNotes = false
            case "-", "－", "–", "—":
                guard !notes.isEmpty else { throw fail(.nothingToHold) }
                let held = token == "—" ? 2.0 : 1
                notes[notes.count - 1].beats += held
                beat += held
                barHasNotes = true
            case "[", "【", "［":
                let name = token.dropFirst().prefix { !SongParser.closing.contains($0) }
                guard token.last.map(SongParser.closing.contains) == true, let chord = Chord(rawValue: name.capitalized)
                else {
                    throw fail(.unknownChord(String(name)))
                }
                let strokes = beat / Double(beatsPerStrum)
                guard abs(strokes - strokes.rounded()) < 0.001 else { throw fail(.chordOffStrum(String(token))) }
                guard !notes.isEmpty || chords.isEmpty else { throw fail(.unknownSymbol(String(token))) }
                if chords.isEmpty, !notes.isEmpty { throw fail(.chordTooLate) }
                chords.append(ChordChange(chord: chord, start: beat))
                kinds.insert(chord)
                if kinds.count > Song.maxChords { throw fail(.tooManyChords) }
            default:
                let note = try note(token, fail: fail)
                notes.append(note)
                beat += note.beats
                barHasNotes = true
            }
        }

        private func note(_ token: Substring, fail: (SongError.Reason) -> SongError) throws -> SongNote {
            var rest = token
            var accidental = 0
            if rest.first == "#" || rest.first == "b" {
                accidental = rest.removeFirst() == "#" ? 1 : -1
            }
            guard let digit = rest.popFirst()?.wholeNumberValue, (0...7).contains(digit),
                digit > 0 || accidental == 0
            else { throw fail(.unknownSymbol(String(token))) }
            var octave = 0
            var beats = 1.0
            for mark in rest {
                switch mark {
                case "'", "’", "‘", "′": octave += 1
                case ",", "，": octave -= 1
                case "_": beats /= 2
                case ".": beats *= 1.5
                default: throw fail(.unknownSymbol(String(token)))
                }
            }
            guard SongParser.beatRange.contains(beats) else { throw fail(.unknownSymbol(String(token))) }
            guard digit > 0 else { return SongNote(midi: nil, start: beat, beats: beats, bar: bar) }
            let midi = Pitch.midi(degree: digit, octave: octave, accidental: accidental)
            guard (Song.lowest...Song.highest).contains(midi) else { throw fail(.outOfRange(String(token))) }
            return SongNote(midi: midi, start: beat, beats: beats, bar: bar)
        }

        func song(title: String, englishTitle: String?, bpm: Double, art: String) throws -> Song {
            guard notes.contains(where: { $0.midi != nil }) else { throw SongError(reason: .empty, range: nil) }
            let song = Song(
                title: title, englishTitle: englishTitle, bpm: bpm, beatsPerStrum: beatsPerStrum, art: art,
                notes: notes, chords: chords)
            guard KeyLayout.whites(covering: song.pitches).count <= Song.maxWhiteKeys else {
                throw SongError(reason: .tooWide, range: nil)
            }
            return song
        }
    }
}
