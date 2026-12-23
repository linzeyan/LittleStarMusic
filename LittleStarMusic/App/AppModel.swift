import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    enum Screen: Equatable {
        case home
        case shelf
        case play
    }

    @Published var screen = Screen.home
    @Published var instrument = Instrument.keyboard
    @Published private(set) var play: PlayModel?
    @Published var naming: NoteNaming {
        didSet { UserDefaults.standard.set(naming.rawValue, forKey: "naming") }
    }
    @Published var language = Language.current {
        didSet { language.choose() }
    }
    let sound = SoundEngine()
    let library = SongLibrary()
    private var voices: [Instrument: Voice] = [.keyboard: .piano, .guitar: .classicalGuitar]

    init() {
        naming = UserDefaults.standard.string(forKey: "naming").flatMap(NoteNaming.init) ?? .numbers
        Task { await sound.load() }
    }

    func openShelf(_ instrument: Instrument) {
        self.instrument = instrument
        screen = .shelf
    }

    func open(_ song: Song?) {
        play = PlayModel(song: song, instrument: instrument, voice: voices[instrument]!, sound: sound)
        screen = .play
    }

    func switchInstrument() {
        guard let play else { return }
        play.stop()
        instrument = instrument.other
        open(play.song)
    }

    func choose(_ voice: Voice) {
        voices[voice.instrument] = voice
        play?.voice = voice
        play?.preview()
    }

    func back() {
        play?.stop()
        screen = screen == .play ? .shelf : .home
    }

    func pause() {
        play?.pause()
        sound.stopAll()
    }
}
