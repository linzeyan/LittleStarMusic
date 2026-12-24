#if PROBE
    import AVFoundation
    import UIKit

    @MainActor
    enum Probe {
        static func run(_ app: AppModel) {
            let defaults = UserDefaults.standard
            if let raw = defaults.string(forKey: "instrument"), let instrument = Instrument(rawValue: raw) {
                app.instrument = instrument
            }
            switch defaults.string(forKey: "open") {
            case "shelf": app.openShelf(app.instrument)
            case "play": open(app, defaults)
            default: break
            }
            if defaults.bool(forKey: "measure") { Task { await measure(app.sound) } }
        }

        private static func open(_ app: AppModel, _ defaults: UserDefaults) {
            app.open(app.library.builtIn.first { $0.id == defaults.string(forKey: "song") }?.song)
            for _ in 0..<defaults.integer(forKey: "steps") {
                if let midi = app.play?.nextMidi {
                    app.play?.press(midi)
                    app.play?.lift(midi)
                } else if let stroke = app.play?.litStroke {
                    app.play?.choose(stroke.chord)
                    _ = app.play?.pluck(string: stroke.string, velocity: 0.5, counts: true)
                }
            }
            if defaults.bool(forKey: "demo") { app.play?.toggleDemo() }
        }

        static func touched(_ touch: UITouch?) {
            guard let touch else { return }
            let late = (ProcessInfo.processInfo.systemUptime - touch.timestamp) * 1000
            SoundEngine.log.notice("probe touch reached the view after \(late, format: .fixed(precision: 1)) ms")
        }

        private static func measure(_ sound: SoundEngine) async {
            while Voice.allCases.contains(where: { !sound.isLoaded($0) }) {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            let session = AVAudioSession.sharedInstance()
            var lines = [
                "buffer \(session.ioBufferDuration * 1000) ms, output \(session.outputLatency * 1000) ms, "
                    + "rate \(session.sampleRate)",
                "memory \(footprint()) MB with all voices loaded",
            ]
            for voice in Voice.allCases {
                let low = voice.instrument == .keyboard ? 60 : 45
                for note in 0..<10 { sound.play(low + note * 2, voice: voice, velocity: 0.4) }
                try? await Task.sleep(nanoseconds: 700_000_000)
                sound.stopAll()
            }
            lines.append(mixerLoad(seconds: 1))
            lines.append("memory \(footprint()) MB after playing")
            let text = lines.joined(separator: "\n")
            SoundEngine.log.notice("probe \(text, privacy: .public)")
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? text.write(to: folder.appendingPathComponent("probe.txt"), atomically: true, encoding: .utf8)
        }

        private static func mixerLoad(seconds: Double) -> String {
            let mixer = Mixer()
            guard let bank = try? SampleBank.load(.smallOrgan) else { return "no bank" }
            for slot in 0..<Mixer.slotCount {
                let pitch = 60 + Double(slot % 12)
                mixer.start(
                    Mixer.Start(
                        id: UInt64(slot), sample: bank.nearest(to: 60), pitch: pitch, gain: 0.01, delay: 0, group: 0))
            }
            var out = [Float](repeating: 0, count: 256)
            let begin = ProcessInfo.processInfo.systemUptime
            for _ in 0..<Int(seconds * mixer.rate / 256) {
                out.withUnsafeMutableBufferPointer { mixer.render(into: $0.baseAddress!, count: 256) }
            }
            let used = (ProcessInfo.processInfo.systemUptime - begin) / seconds * 1000
            return "\(Mixer.slotCount) notes at once take \(Int(used)) ms per second of sound"
        }

        private static func footprint() -> Int {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            _ = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            return Int(info.phys_footprint / 1_048_576)
        }
    }
#endif
