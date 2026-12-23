import Foundation

enum Chord: String, CaseIterable, Sendable {
    case c = "C"
    case dm = "Dm"
    case em = "Em"
    case f = "F"
    case g = "G"
    case am = "Am"

    var strings: [Midi] {
        switch self {
        case .c: return [43, 48, 52, 55, 60, 64]
        case .dm: return [41, 45, 50, 57, 62, 65]
        case .em: return [40, 47, 52, 55, 59, 64]
        case .f: return [41, 48, 53, 57, 60, 65]
        case .g: return [43, 47, 50, 55, 62, 67]
        case .am: return [40, 45, 52, 57, 60, 64]
        }
    }

    var root: Int {
        switch self {
        case .c: return 1
        case .dm: return 2
        case .em: return 3
        case .f: return 4
        case .g: return 5
        case .am: return 6
        }
    }

    static let freePlay: [Chord] = [.c, .f, .g, .am]
}
