import XCTest

/// Every screen with 500 songs of one's own and a song of 1,000 notes. Only in the scheme StressUITests:
/// docs/scripts/stress.sh puts the songs in, adds a monitor of the main thread and cuts its log by the marks here.
@MainActor
final class StressUITests: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment
    private var app: XCUIApplication!
    private var marks: FileHandle?

    override func setUp() async throws {
        let out = try XCTUnwrap(environment["STRESS_OUT"], "run docs/scripts/stress.sh")
        continueAfterFailure = false
        let path = out + "/marks.tsv"
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        marks = FileHandle(forWritingAtPath: path)
        try marks?.seekToEnd()
    }

    func test1Shelf() {
        launch()
        phase("home: idle", settle: 10) {}
        phase("shelf: open") { open("keyboard") }
        phase("shelf: idle", settle: 6) {}
        phase("shelf: scroll 60 screens") { scroll(60) }
        phase("shelf: idle after scrolling", settle: 6) {}
        phase("shelf: in and out 10 times") {
            for _ in 0..<10 {
                tap("back")
                open("keyboard")
            }
        }
    }

    func test2Keyboard() {
        launch()
        open("keyboard")
        phase("keyboard: open a song") { play("own-499") }
        phase("keyboard: hint, 12 s", settle: 12) {}
        phase("keyboard: 24 right keys") {
            for _ in 0..<24 { next.tap() }
        }
        let keys = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'key-'"))
        phase("keyboard: 20 slides") {
            let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.8))
            let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.8))
            for index in 0..<20 {
                (index.isMultiple(of: 2) ? low : high).press(
                    forDuration: 0, thenDragTo: index.isMultiple(of: 2) ? high : low, withVelocity: .fast,
                    thenHoldForDuration: 0)
            }
        }
        XCTAssertGreaterThan(keys.count, 0)
        phase("keyboard: every sound") {
            for voice in [
                "electricPiano", "fmPiano", "pipeOrgan", "smallOrgan", "glockenspiel", "xylophone", "marimba", "piano",
            ] {
                tap("voice")
                tap("voice-" + voice)
            }
        }
        phase("keyboard: demo to the end", settle: 0) {
            tap("demo")
            sleep(36)
        }
        phase("keyboard: in and out 15 times") {
            for _ in 0..<15 {
                tap("back")
                play("own-499")
            }
        }
        phase("keyboard: other instrument 10 times") {
            for _ in 0..<10 { tap("switch") }
        }
        phase("keyboard: free play, idle", settle: 8) {
            tap("back")
            play("free")
        }
    }

    func test3Guitar() {
        launch()
        open("guitar")
        phase("guitar: open a song") { play("own-499") }
        phase("guitar: hint, 12 s", settle: 12) {}
        let strings = element("strings")
        phase("guitar: 40 strums") {
            let top = strings.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.02))
            let bottom = strings.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.98))
            for index in 0..<40 {
                (index.isMultiple(of: 2) ? top : bottom).press(
                    forDuration: 0, thenDragTo: index.isMultiple(of: 2) ? bottom : top, withVelocity: .fast,
                    thenHoldForDuration: 0)
            }
        }
        phase("guitar: demo to the end", settle: 0) {
            tap("demo")
            sleep(36)
        }
        phase("guitar: idle afterwards", settle: 8) {}
    }

    func test4LongSong() {
        launch()
        open("keyboard")
        phase("long: open on the keyboard") { play("long") }
        phase("long: 12 right keys") {
            for _ in 0..<12 { next.tap() }
        }
        phase("long: demo 20 s", settle: 0) {
            tap("demo")
            sleep(20)
            tap("demo")
        }
        phase("long: to the guitar and back, 4 times") {
            for _ in 0..<4 { tap("switch") }
        }
        phase("long: guitar demo 20 s", settle: 0) {
            tap("switch")
            tap("demo")
            sleep(20)
            tap("demo")
        }
    }

    func test5GrownUps() {
        launch()
        phase("grown-ups: open") { grownUps() }
        phase("grown-ups: scroll 30 screens") { scroll(30) }
        tap("done")
        grownUps()
        phase("grown-ups: edit the long song") {
            app.buttons["編輯"].firstMatch.tap()
            see("notes")
        }
        phase("grown-ups: type 12 letters") {
            element("notes").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
            app.typeKey(.downArrow, modifierFlags: .command)
            app.typeText("1 1 5 5 6 6 ")
        }
        let picture = URL(fileURLWithPath: environment["STRESS_OUT"]! + "/editor.png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: picture)
        phase("grown-ups: listen 10 s", settle: 0) {
            app.buttons["聽聽看"].tap()
            sleep(10)
        }
        phase("grown-ups: save") {
            tap("save")
            see("done")
        }
        phase("grown-ups: delete one") {
            app.buttons["刪除"].firstMatch.tap()
            app.alerts.buttons["刪除"].tap()
        }
        phase("grown-ups: back home") { tap("done") }
        phase("home: idle at the end", settle: 8) {}
    }

    private func launch() {
        XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hant)"]
        app.launchEnvironment = [
            "DYLD_INSERT_LIBRARIES": environment["STRESS_DYLIB"] ?? "",
            "STALLMON_OUT": environment["STRESS_OUT"]! + "/stallmon.tsv",
            "STALLMON_APP": "LittleStarMusic",
        ]
        phase("launch", settle: 3) {
            app.launch()
            see("open-keyboard")
            let width = app.windows.firstMatch.frame.width
            XCTAssertGreaterThan(width, 1_100, "the app is in a window: xcrun simctl erase 'Stress iPad mini'")
        }
    }

    private var next: XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "value == '下一個' AND identifier BEGINSWITH 'key-'")
        ).firstMatch
    }

    private func open(_ instrument: String) {
        tap("open-" + instrument)
        see("song-free")
    }

    private func play(_ id: String) {
        tap("song-" + id)
        see("voice")
    }

    private func grownUps() {
        element("grown-ups").press(forDuration: 1.4)
        see("done")
    }

    private func scroll(_ screens: Int) {
        for index in 0..<screens {
            if index % 20 < 14 { app.swipeUp(velocity: 5_000) } else { app.swipeDown(velocity: 5_000) }
        }
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func see(_ id: String) { XCTAssertTrue(element(id).waitForExistence(timeout: 30), id) }

    private func tap(_ id: String) {
        see(id)
        element(id).tap()
    }

    private func phase(_ name: String, settle: UInt32 = 1, _ body: () -> Void) {
        mark(name, "begin")
        body()
        sleep(settle)
        mark(name, "end")
    }

    private func mark(_ name: String, _ edge: String) {
        marks?.write(Data("\(Date().timeIntervalSince1970)\t\(name)\t\(edge)\n".utf8))
    }
}
