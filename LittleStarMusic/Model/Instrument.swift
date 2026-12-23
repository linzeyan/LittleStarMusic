import Foundation

enum Instrument: String, CaseIterable, Identifiable, Sendable {
    case keyboard, guitar

    var id: String { rawValue }
    var other: Instrument { self == .keyboard ? .guitar : .keyboard }
    var name: String {
        self == .keyboard ? String(localized: "電子琴") : String(localized: "吉他")
    }
    var voices: [Voice] { Voice.allCases.filter { $0.instrument == self } }
}

enum Voice: String, CaseIterable, Identifiable, Sendable {
    case piano, electricPiano, fmPiano, pipeOrgan, smallOrgan, glockenspiel, xylophone, marimba
    case classicalGuitar, steelGuitar

    var id: String { rawValue }

    var instrument: Instrument {
        self == .classicalGuitar || self == .steelGuitar ? .guitar : .keyboard
    }

    var name: String {
        switch self {
        case .piano: return String(localized: "鋼琴")
        case .electricPiano: return String(localized: "電鋼琴")
        case .fmPiano: return String(localized: "亮電鋼琴")
        case .pipeOrgan: return String(localized: "管風琴")
        case .smallOrgan: return String(localized: "小風琴")
        case .glockenspiel: return String(localized: "鐵琴")
        case .xylophone: return String(localized: "木琴")
        case .marimba: return String(localized: "馬林巴")
        case .classicalGuitar: return String(localized: "古典吉他")
        case .steelGuitar: return String(localized: "木吉他")
        }
    }

    var release: Double? {
        switch self {
        case .piano, .electricPiano, .fmPiano: return 0.5
        case .pipeOrgan, .smallOrgan: return 0.12
        default: return nil
        }
    }
}
