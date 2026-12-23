import Foundation

typealias Midi = Int

enum Pitch {
    static let middleC: Midi = 60
    private static let steps = [0, 2, 4, 5, 7, 9, 11]

    static func degree(of midi: Midi) -> Int? {
        steps.firstIndex(of: pitchClass(midi)).map { $0 + 1 }
    }

    static func degreeBelow(_ midi: Midi) -> Int {
        degree(of: midi) ?? degree(of: midi - 1)!
    }

    static func midi(degree: Int, octave: Int, accidental: Int = 0) -> Midi {
        middleC + steps[degree - 1] + 12 * octave + accidental
    }

    static func pitchClass(_ midi: Midi) -> Int { ((midi % 12) + 12) % 12 }

    static func octave(of midi: Midi) -> Int {
        Int((Double(midi - middleC) / 12).rounded(.down))
    }

    static func isWhite(_ midi: Midi) -> Bool { degree(of: midi) != nil }
}

enum NoteNaming: String, CaseIterable, Identifiable {
    case numbers, solfege, letters

    var id: String { rawValue }

    func name(ofDegree degree: Int) -> String {
        switch self {
        case .numbers: return String(degree)
        case .solfege: return ["Do", "Re", "Mi", "Fa", "Sol", "La", "Si"][degree - 1]
        case .letters: return ["C", "D", "E", "F", "G", "A", "B"][degree - 1]
        }
    }

    func name(of midi: Midi) -> String {
        let name = name(ofDegree: Pitch.degreeBelow(midi))
        return Pitch.isWhite(midi) ? name : "♯" + name
    }
}
