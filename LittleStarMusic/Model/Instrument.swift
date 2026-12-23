import Foundation

enum Instrument: String, CaseIterable, Identifiable, Sendable {
    case keyboard, guitar

    var id: String { rawValue }
    var other: Instrument { self == .keyboard ? .guitar : .keyboard }
    @MainActor var name: String {
        self == .keyboard ? tr("電子琴") : tr("吉他")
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

    @MainActor var name: String {
        switch self {
        case .piano: return tr("鋼琴")
        case .electricPiano: return tr("電鋼琴")
        case .fmPiano: return tr("亮電鋼琴")
        case .pipeOrgan: return tr("管風琴")
        case .smallOrgan: return tr("小風琴")
        case .glockenspiel: return tr("鐵琴")
        case .xylophone: return tr("木琴")
        case .marimba: return tr("馬林巴")
        case .classicalGuitar: return tr("古典吉他")
        case .steelGuitar: return tr("木吉他")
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
