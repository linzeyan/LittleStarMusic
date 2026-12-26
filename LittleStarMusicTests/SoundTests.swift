import XCTest

@testable import LittleStarMusic

final class SoundTests: XCTestCase {
    private func render(_ mixer: Mixer, seconds: Double) -> [Float] {
        var out = [Float](repeating: 0, count: Int(seconds * mixer.rate))
        out.withUnsafeMutableBufferPointer { buffer in
            for start in stride(from: 0, to: buffer.count, by: 256) {
                mixer.render(into: buffer.baseAddress! + start, count: min(256, buffer.count - start))
            }
        }
        return out
    }

    private func level(_ samples: ArraySlice<Float>) -> Float {
        sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(1, samples.count)))
    }

    private func start(
        _ mixer: Mixer, _ bank: SampleBank, _ midi: Midi, id: UInt64 = 1, gain: Float = 0.6, delay: Double = 0,
        group: Int = 0
    ) {
        mixer.start(
            Mixer.Start(
                id: id, sample: bank.nearest(to: midi), pitch: Double(midi), gain: bank.gain * gain, delay: delay,
                group: group))
    }

    private func strength(of midi: Double, in samples: ArraySlice<Float>, rate: Double) -> Double {
        let step = 2 * Double.pi * 440 * pow(2, (midi - 69) / 12) / rate
        var re = 0.0
        var im = 0.0
        for (index, sample) in samples.enumerated() {
            let window = 0.5 - 0.5 * cos(2 * .pi * Double(index) / Double(samples.count))
            re += Double(sample) * window * cos(step * Double(index))
            im += Double(sample) * window * sin(step * Double(index))
        }
        return (re * re + im * im).squareRoot()
    }

    func testEveryVoiceSoundsTheNoteThatWasAskedFor() throws {
        for voice in Voice.allCases {
            let bank = try SampleBank.load(voice)
            let up = voice == .glockenspiel ? 24.0 : voice == .xylophone ? 12.0 : 0
            for midi in voice.instrument == .keyboard ? [55, 61, 66, 72, 84] : [40, 47, 55, 61, 67] {
                let mixer = Mixer()
                start(mixer, bank, midi)
                let out = render(mixer, seconds: 0.6)[4800...]
                let right = strength(of: Double(midi) + up, in: out, rate: mixer.rate)
                for off in [-1.0, 1.0] {
                    XCTAssertGreaterThan(
                        right, 2 * strength(of: Double(midi) + up + off, in: out, rate: mixer.rate), "\(voice) \(midi)")
                }
            }
        }
    }

    func testVoicesAreAboutAsLoudAsEachOtherAndNoSingleNoteDistorts() throws {
        for voice in Voice.allCases {
            let bank = try SampleBank.load(voice)
            for midi in voice.instrument == .keyboard ? Array(55...84) : Array(40...67) {
                let mixer = Mixer()
                start(mixer, bank, midi)
                let peak = render(mixer, seconds: 0.5).map(abs).max()!
                XCTAssertLessThanOrEqual(peak, 0.72, "\(voice) \(midi)")
                XCTAssertGreaterThan(peak, 0.04, "\(voice) \(midi)")
            }
        }
    }

    func testTenFingersAtOnceNeverClip() throws {
        for voice in Voice.allCases {
            let mixer = Mixer()
            let bank = try SampleBank.load(voice)
            for index in 0..<10 {
                start(mixer, bank, (voice.instrument == .keyboard ? 60 : 45) + index * 2, id: UInt64(index))
            }
            XCTAssertLessThan(render(mixer, seconds: 0.5).map(abs).max()!, 1)
        }
    }

    func testAHeldOrganKeyKeepsSoundingAndStopsWhenLifted() throws {
        for voice in [Voice.pipeOrgan, .smallOrgan] {
            let mixer = Mixer()
            start(mixer, try SampleBank.load(voice), 60)
            let held = render(mixer, seconds: 14)
            let early = level(held[48_000..<96_000])
            for second in 2..<14 {
                let now = level(held[(second * 48_000)..<((second + 1) * 48_000)])
                XCTAssertEqual(now, early, accuracy: early * 0.5, "\(voice) at \(second) s")
            }
            mixer.release(1, seconds: 0.12)
            XCTAssertEqual(level(render(mixer, seconds: 0.5)[12_000...]), 0, accuracy: 0.0001)
        }
    }

    func testTheOrganLoopHasNoClick() throws {
        for voice in [Voice.pipeOrgan, .smallOrgan] {
            for sample in try SampleBank.load(voice).samples {
                let loop = try XCTUnwrap(sample.loop, "\(voice) \(sample.pitch)")
                let jump = abs(Int(sample.frames[loop.upperBound - 1]) - Int(sample.frames[loop.lowerBound]))
                let steps = (loop.lowerBound..<loop.lowerBound + 4000).map {
                    abs(Int(sample.frames[$0 + 1]) - Int(sample.frames[$0]))
                }
                XCTAssertLessThanOrEqual(jump, steps.max()! * 2 + 8, "\(voice) \(sample.pitch)")
            }
        }
    }

    func testRepluckingAStringSilencesItAndLeavesTheOthers() throws {
        let bank = try SampleBank.load(.classicalGuitar)
        let mixer = Mixer()
        start(mixer, bank, 40, id: 1, group: 1)
        start(mixer, bank, 64, id: 2, group: 6)
        _ = render(mixer, seconds: 0.3)
        start(mixer, bank, 45, id: 3, group: 1)
        let out = render(mixer, seconds: 0.5)[4800...]
        let old = strength(of: 40, in: out, rate: mixer.rate)
        XCTAssertGreaterThan(strength(of: 45, in: out, rate: mixer.rate), 10 * old)
        XCTAssertGreaterThan(strength(of: 64, in: out, rate: mixer.rate), 5 * old)
    }

    func testADelayedNoteWaits() throws {
        let mixer = Mixer()
        start(mixer, try SampleBank.load(.piano), 60, delay: 0.25)
        let out = render(mixer, seconds: 0.5)
        XCTAssertEqual(out[..<11_900].map(abs).max(), 0)
        XCTAssertGreaterThan(level(out[12_500...]), 0.005)
    }

    func testMoreNotesThanSlotsDropsTheOldest() throws {
        let mixer = Mixer()
        let bank = try SampleBank.load(.piano)
        for id in 1...Mixer.slotCount { start(mixer, bank, 60, id: UInt64(id), gain: 0.01) }
        _ = render(mixer, seconds: 0.05)
        start(mixer, bank, 84, id: 1000)
        let out = render(mixer, seconds: 0.4)[2400...]
        XCTAssertGreaterThan(strength(of: 84, in: out, rate: mixer.rate), 1)
    }

    func testFB20261226b_KeysPressedWhileTheSoundWasInterruptedStaySilentAfterwards() throws {
        let bank = try SampleBank.load(.piano)
        let mixer = Mixer()
        for note in 1...30 { start(mixer, bank, 60, id: UInt64(note)) }
        _ = mixer.makeNode(rate: 48_000)
        XCTAssertEqual(level(render(mixer, seconds: 0.2)[...]), 0)
        start(mixer, bank, 60, id: 31)
        XCTAssertGreaterThan(level(render(mixer, seconds: 0.2)[...]), 0.01)
    }

    @MainActor
    func testFB20261226a_AnOrganNoteEndsWhenItsKeyIsLiftedAfterAnotherSoundWasChosen() async throws {
        let sound = SoundEngine()
        await sound.load()
        let play = PlayModel(song: nil, instrument: .keyboard, voice: .smallOrgan, sound: sound)
        play.press(60)
        XCTAssertGreaterThan(level(render(sound.mixer, seconds: 0.3)[...]), 0.01)
        play.voice = .xylophone
        play.lift(60)
        XCTAssertEqual(level(render(sound.mixer, seconds: 1).suffix(4_800)), 0)
    }

    @MainActor
    func testFB20261226a_AnOrganNoteOfTheDemoEndsAfterAnotherSoundWasChosen() async throws {
        let sound = SoundEngine()
        await sound.load()
        let song = try SongParser.parse("bpm: 200\n1 - 0 0 0 0")
        let play = PlayModel(song: song, instrument: .keyboard, voice: .pipeOrgan, sound: sound)
        play.toggleDemo()
        while play.demoKeys.isEmpty { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertGreaterThan(level(render(sound.mixer, seconds: 0.3)[...]), 0.01)
        play.voice = .glockenspiel
        while !play.demoKeys.isEmpty { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(level(render(sound.mixer, seconds: 1).suffix(4_800)), 0)
        play.stop()
    }

    @MainActor
    func testFB20261226c_ASongBeingWrittenStopsPlayingWhenTheAppIsLeft() throws {
        let app = AppModel()
        app.listen(to: try SongParser.parse("bpm: 200\n1 2 3 4 5 6 7 1 2 3 4 5 6 7"))
        while app.sound.lastID == 0 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
        app.pause()
        let played = app.sound.lastID
        Thread.sleep(forTimeInterval: 1.5)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        XCTAssertEqual(app.sound.lastID, played, "the notes missed while the app was away came all at once")
        app.stopListening()
    }
}
