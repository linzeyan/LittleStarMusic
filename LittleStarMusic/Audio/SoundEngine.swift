import AVFoundation
import os

@MainActor
final class SoundEngine {
    struct Note {
        fileprivate let id: UInt64
        fileprivate let release: Double?
    }

    static let log = Logger(subsystem: "com.zeyanlin.littlestarmusic", category: "sound")
    private static let level: Float = 0.6

    let mixer = Mixer()
    private var engine = AVAudioEngine()
    private var banks: [Voice: SampleBank] = [:]
    private(set) var lastID: UInt64 = 0

    init() {
        let center = NotificationCenter.default
        for name in [
            AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification,
            .AVAudioEngineConfigurationChange,
        ] {
            center.addObserver(self, selector: #selector(restart(_:)), name: name, object: nil)
        }
    }

    func load() async {
        let order: [Voice] = [.piano, .classicalGuitar] + Voice.allCases
        for voice in order where banks[voice] == nil {
            do {
                banks[voice] = try await Task.detached(priority: .userInitiated) { try SampleBank.load(voice) }.value
            } catch {
                Self.log.error("cannot load \(voice.rawValue): \(error)")
            }
        }
    }

    func isLoaded(_ voice: Voice) -> Bool { banks[voice] != nil }

    func start() {
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            engine = AVAudioEngine()
            let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
            let node = mixer.makeNode(rate: rate > 0 ? rate : 48_000)
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: node.outputFormat(forBus: 0))
            #if PROBE
                if UserDefaults.standard.bool(forKey: "silent") { engine.mainMixerNode.outputVolume = 0 }
            #endif
            engine.prepare()
            try engine.start()
        } catch {
            Self.log.error("cannot start: \(error)")
        }
    }

    @discardableResult
    func play(
        _ midi: Midi, voice: Voice, velocity: Float = 1, after delay: Double = 0, string: Int? = nil
    ) -> Note {
        lastID += 1
        let note = Note(id: lastID, release: voice.release)
        guard let bank = banks[voice] else { return note }
        mixer.start(
            Mixer.Start(
                id: lastID, sample: bank.nearest(to: midi), pitch: Double(midi),
                gain: bank.gain * Self.level * velocity, delay: delay, group: string.map { $0 + 1 } ?? 0))
        return note
    }

    func lift(_ note: Note) {
        if let seconds = note.release { mixer.release(note.id, seconds: seconds) }
    }

    func stopAll() { mixer.releaseAll(seconds: 0.15) }

    var isOnBluetooth: Bool {
        let wireless: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .airPlay]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { wireless.contains($0.portType) }
    }

    @objc nonisolated private func restart(_ notification: Notification) {
        let began =
            (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
            == AVAudioSession.InterruptionType.began.rawValue
        Task { @MainActor in
            engine.stop()
            if !began { start() }
        }
    }
}
