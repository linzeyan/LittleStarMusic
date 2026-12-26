import SwiftUI
import XCTest

@testable import LittleStarMusic

/// Songs of up to 5,000 notes, 500 songs of one's own and 48 sounds at once.
/// Only in the scheme StressUITests; docs/scripts/stress.sh runs it.
@MainActor
final class StressTests: XCTestCase {
    private func now() -> Double { CACurrentMediaTime() * 1000 }

    private func cpu() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &time)
        return Double(time.tv_sec) * 1000 + Double(time.tv_nsec) / 1e6
    }

    private func footprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return Double(info.phys_footprint) / 1_048_576
    }

    private func report(_ item: String, _ values: KeyValuePairs<String, Double>) {
        let numbers = values.map { "\"\($0.key)\": \(String(format: "%.3f", $0.value))" }.joined(separator: ", ")
        print("PERF {\"item\": \"\(item)\", \(numbers)}")
    }

    private func median(_ times: Int = 5, _ body: () throws -> Void) rethrows -> Double {
        var all: [Double] = []
        for _ in 0..<times {
            let begin = now()
            try body()
            all.append(now() - begin)
        }
        return all.sorted()[times / 2]
    }

    private func turn(_ seconds: Double = 0.001) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

    private func text(notes: Int, title: String = "長曲") -> String {
        let bars = ["[C] 1 1 5 5", "[F] 6 6 [C] 5 5", "[F] 4 4 [C] 3 3", "[G] 2 2 [C] 1 1"]
        let body = (0..<notes / 4).map { bars[$0 % 4] }.joined(separator: " | ")
        return "title: \(title)\nbpm: 200\nart: 1f319\n\(body)"
    }

    private func show<Content: View>(_ view: Content) throws -> (UIWindow, UIHostingController<Content>) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: view)
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        CATransaction.flush()
        return (window, host)
    }

    func test1Songs() throws {
        for count in [64, 1_000, 5_000] {
            let text = text(notes: count)
            let song = try SongParser.parse(text)
            XCTAssertEqual(song.notes.count, count)
            let parse = try median { _ = try SongParser.parse(text) }
            let strokes = median { _ = song.strokes }
            let strip = ScoreStrip(song: song, current: 0, naming: .numbers, showsChords: true, tintsByChord: true)
            let colours = median { for index in song.notes.indices { _ = strip.color(ofNote: index) } }
            report("song of \(count) notes", ["parse ms": parse, "strokes ms": strokes, "colours ms": colours])
        }
    }

    func test2Library() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = SongLibrary(folder: folder)
        try first.save(text(notes: 64), id: "a")
        for index in 1..<500 {
            try text(notes: 64, title: "歌 \(index)").write(
                to: folder.appendingPathComponent("s\(index).txt"), atomically: true, encoding: .utf8)
        }
        var library = first
        let open = median { library = SongLibrary(folder: folder) }
        XCTAssertEqual(library.mine.count, 500)
        let save = try median { try library.save(text(notes: 64), id: "a") }
        var index = 1
        let delete = try median {
            try library.delete("s\(index)")
            index += 1
        }
        let words = median { for _ in 0..<100 { _ = tr("返回") } } / 100
        report("500 own songs", ["open ms": open, "save ms": save, "delete ms": delete])
        report("one word", ["tr ms": words])
    }

    func test3Strip() throws {
        for count in [64, 300, 1_000, 3_000] {
            let song = try SongParser.parse(text(notes: count))
            func strip(_ current: Int) -> ScoreStrip {
                ScoreStrip(song: song, current: current, naming: .numbers, showsChords: true, tintsByChord: true)
            }
            let memory = footprint()
            let begin = now()
            let (window, host) = try show(strip(0))
            let first = now() - begin
            turn(0.5)
            let grown = footprint() - memory
            var worst = 0.0
            let used = cpu()
            for step in 1...20 {
                let start = now()
                host.rootView = strip(step * count / 22)
                host.view.layoutIfNeeded()
                CATransaction.flush()
                worst = max(worst, now() - start)
                turn(0.25)
            }
            let spent = (cpu() - used) / 20
            report(
                "score of \(count) notes",
                ["first ms": first, "MB": grown, "worst step ms": worst, "step cpu ms": spent])
            window.isHidden = true
        }
    }

    func test4Playing() throws {
        let app = AppModel()
        for instrument in Instrument.allCases {
            for count in [64, 1_000] {
                app.instrument = instrument
                let song = try SongParser.parse(text(notes: count))
                let begin = now()
                app.open(song)
                let play = try XCTUnwrap(app.play)
                let (window, _) = try show(PlayScreen(app: app, play: play))
                let open = now() - begin
                turn(0.5)
                var worst = 0.0
                let used = cpu()
                for _ in 0..<40 {
                    let start = now()
                    if let midi = play.nextMidi {
                        play.press(midi)
                        turn()
                        play.lift(midi)
                    } else if let stroke = play.litStroke {
                        play.choose(stroke.chord)
                        for string in 0..<6 { _ = play.pluck(string: string, velocity: 0.01, counts: true) }
                    }
                    turn()
                    worst = max(worst, now() - start)
                    turn(0.12)
                }
                let spent = (cpu() - used) / 40
                report(
                    "\(instrument) with \(count) notes",
                    ["open ms": open, "worst step ms": worst, "step cpu ms": spent])
                play.stop()
                window.isHidden = true
            }
        }
    }

    func test5Editor() throws {
        let app = AppModel()
        for count in [64, 300, 1_000] {
            var draft = Draft()
            draft.title = "長曲"
            draft.body = SongParser.body(of: text(notes: count))
            let begin = now()
            let (window, _) = try show(
                SongEditor(draft: draft, app: app))
            turn()
            let open = now() - begin
            turn(0.5)
            let field = try XCTUnwrap(find(UITextView.self, in: window))
            field.selectedRange = NSRange(location: field.text.utf16.count, length: 0)
            var worst = 0.0
            let used = cpu()
            for key in 0..<20 {
                let start = now()
                field.insertText(key.isMultiple(of: 2) ? " " : "5")
                turn()
                worst = max(worst, now() - start)
                turn(0.1)
            }
            let spent = (cpu() - used) / 20
            report("editor with \(count) notes", ["open ms": open, "worst key ms": worst, "key cpu ms": spent])
            window.isHidden = true
        }
    }

    private func find<Wanted: UIView>(_ type: Wanted.Type, in view: UIView) -> Wanted? {
        (view as? Wanted) ?? view.subviews.lazy.compactMap { self.find(type, in: $0) }.first
    }

    func test6Mixer() throws {
        for voice in [Voice.smallOrgan, .piano, .steelGuitar] {
            let bank = try SampleBank.load(voice)
            let mixer = Mixer()
            func begin(_ id: Int) {
                let midi = 55 + id % 30
                mixer.start(
                    Mixer.Start(
                        id: UInt64(id + 1), sample: bank.nearest(to: midi), pitch: Double(midi), gain: 0.02, delay: 0,
                        group: 0))
            }
            var out = [Float](repeating: 0, count: 256)
            var worst = 0.0
            let buffers = Int(10 * mixer.rate / 256)
            let start = now()
            for buffer in 0..<buffers {
                for note in 0..<4 {
                    begin(buffer * 4 + note)
                    if buffer >= 11 { mixer.release(UInt64((buffer - 11) * 4 + note + 1), seconds: 0.5) }
                }
                let one = now()
                out.withUnsafeMutableBufferPointer { mixer.render(into: $0.baseAddress!, count: 256) }
                worst = max(worst, now() - one)
            }
            report(
                "mixer \(voice), 750 notes a second", ["ms per second": (now() - start) / 10, "worst buffer ms": worst])
        }
    }

    func test7Samples() throws {
        for voice in Voice.allCases {
            var bytes = 0
            let time = try median(3) {
                bytes = try SampleBank.load(voice).samples.reduce(0) { $0 + $1.frames.count * 2 }
            }
            report("load \(voice)", ["ms": time, "MB": Double(bytes) / 1_048_576])
        }
    }

    func test8InAndOut() throws {
        let app = AppModel()
        let song = try SongParser.parse(text(notes: 64))
        let (window, _) = try show(RootView(app: app, library: app.library))
        var seen: [() -> PlayModel?] = []
        func round() {
            app.open(song)
            seen.append { [weak play = app.play] in play }
            app.play?.toggleDemo()
            turn(0.05)
            app.back()
            app.openShelf(app.instrument.other)
            turn(0.05)
        }
        for _ in 0..<20 { round() }
        turn(1)
        let before = footprint()
        for _ in 0..<200 { round() }
        turn(6)
        report(
            "200 songs opened and left",
            ["MB grown": footprint() - before, "players alive": Double(seen.filter { $0() != nil }.count)])
        window.isHidden = true
    }

    func test9Shelf() throws {
        let app = AppModel()
        let (window, _) = try show(RootView(app: app, library: app.library))
        turn(1)
        var worst = 0.0
        let used = cpu()
        for _ in 0..<20 {
            let start = now()
            app.openShelf(.keyboard)
            turn()
            worst = max(worst, now() - start)
            turn(0.3)
            app.back()
            turn(0.3)
        }
        report("shelf opened 20 times", ["worst ms": worst, "cpu ms": (cpu() - used) / 20])
        window.isHidden = true
    }

    func test10Strings() throws {
        let view = GuitarView(chords: Chord.freePlay)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.addSubview(view)
        view.frame = window.bounds
        window.makeKeyAndVisible()
        turn(1)
        let used = cpu()
        for _ in 0..<25 {
            for string in 0..<6 {
                let y = view.bounds.height * (CGFloat(string) + 0.5) / 6
                view.land(ObjectIdentifier(view), at: CGPoint(x: 600, y: y), time: CACurrentMediaTime())
            }
            turn(0.2)
        }
        report("six strings swinging", ["cpu ms per second": (cpu() - used) / 5])
        window.isHidden = true
    }
}
