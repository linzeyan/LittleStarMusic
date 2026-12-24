import XCTest

@MainActor
final class PlayThroughTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testFollowingTheStarPlaysAWholeSongOnTheKeyboard() {
        let driver = AppDriver()
        snap("landscape-home", after: 2)
        driver.tap("open-keyboard")
        XCTAssertTrue(driver.element("song-free").waitForExistence(timeout: 5))
        snap("landscape-shelf")
        driver.tap("song-14-hot-cross-buns")
        XCTAssertTrue(driver.next.waitForExistence(timeout: 5))
        snap("landscape-keyboard")
        var presses = 0
        while !driver.element("celebration").exists, presses < 60 {
            guard driver.next.exists else { continue }
            driver.next.tap()
            presses += 1
        }
        XCTAssertTrue(driver.element("celebration").exists)
        snap("landscape-celebration", after: 0.2)
        XCTAssertTrue(driver.next.waitForExistence(timeout: 6), "the song starts again")
    }

    func testChoosingTheStarredChordAndStrummingFinishesASong() {
        let driver = AppDriver("-open", "play", "-instrument", "guitar", "-song", "01-twinkle-twinkle", "-steps", "40")
        XCTAssertTrue(driver.next.waitForExistence(timeout: 8))
        snap("landscape-guitar")
        var strums = 0
        while !driver.element("celebration").exists, strums < 20 {
            if driver.next.exists, !driver.next.isSelected { driver.next.tap() }
            driver.strum()
            strums += 1
        }
        XCTAssertTrue(driver.element("celebration").exists)
        XCTAssertGreaterThanOrEqual(strums, 3)
    }

    func testTouchingOneLitStringAtATimeFinishesASong() {
        let driver = AppDriver("-open", "play", "-instrument", "guitar", "-song", "01-twinkle-twinkle", "-steps", "42")
        XCTAssertTrue(driver.next.waitForExistence(timeout: 8))
        for string in [5, 5, 4, 4, 4, 4] {
            XCTAssertFalse(driver.element("celebration").exists)
            if !driver.next.isSelected { driver.next.tap() }
            driver.pluck(string: string)
        }
        XCTAssertTrue(driver.element("celebration").waitForExistence(timeout: 2))
    }

    func testAnotherSoundAndTheOtherInstrumentAreOneTapAway() {
        let driver = AppDriver("-open", "play", "-song", "01-twinkle-twinkle")
        driver.tap("voice")
        snap("landscape-voices")
        driver.tap("voice-marimba")
        XCTAssertEqual(driver.element("voice").value as? String, "馬林巴")
        driver.tap("switch")
        XCTAssertTrue(driver.element("strings").waitForExistence(timeout: 5))
        driver.tap("demo")
        snap("landscape-demo", after: 2)
        driver.tap("demo")
        XCTAssertTrue(driver.next.waitForExistence(timeout: 5))
        driver.tap("back")
        XCTAssertTrue(driver.element("song-free").waitForExistence(timeout: 5))
    }

    func testAGrownUpsSongIsStillThereAfterARestart() {
        let title = "測試 \(Int.random(in: 1000...9999))"
        var driver = AppDriver()
        driver.element("grown-ups").tap()
        XCTAssertFalse(driver.element("done").waitForExistence(timeout: 1.5), "a tap must not open it")
        driver.element("grown-ups").press(forDuration: 1.4)
        driver.tap("add-song")
        driver.tap("title")
        driver.element("title").typeText(title)
        driver.tap("notes")
        driver.element("notes").typeText("[C] 1 9")
        XCTAssertTrue(driver.element("problem").waitForExistence(timeout: 3))
        XCTAssertFalse(driver.element("save").isEnabled)
        snap("landscape-editor-problem")
        driver.element("notes").typeText(XCUIKeyboardKey.delete.rawValue + "-- 5")
        XCTAssertTrue(driver.element("score").waitForExistence(timeout: 3))
        snap("landscape-editor")
        driver.tap("save")
        XCTAssertTrue(driver.app.staticTexts[title].waitForExistence(timeout: 5))
        snap("landscape-grown-ups")
        driver.app.terminate()

        driver = AppDriver("-open", "shelf", "-instrument", "guitar")
        let card = driver.app.buttons[title]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        card.tap()
        XCTAssertTrue(driver.element("strings").waitForExistence(timeout: 5))
        driver.tap("back")
        driver.tap("back")
        driver.element("grown-ups").press(forDuration: 1.4)
        driver.app.buttons["刪除"].firstMatch.tap()
        driver.app.alerts.buttons["刪除"].tap()
        XCTAssertTrue(driver.app.staticTexts[title].waitForNonExistence(timeout: 5))
    }

    func testTheChosenLanguageIsKeptAfterARestart() {
        for (choice, words) in [("English", "Free play"), ("正體中文", "自由彈")] {
            var driver = AppDriver([], language: nil)
            XCTAssertTrue(driver.element("grown-ups").waitForExistence(timeout: 8))
            driver.element("grown-ups").press(forDuration: 1.4)
            driver.tap(choice)
            driver.tap("done")
            driver.app.terminate()
            driver = AppDriver(["-open", "shelf"], language: nil)
            XCTAssertTrue(driver.app.staticTexts[words].waitForExistence(timeout: 8), choice)
        }
    }

    func testEnglishFits() {
        let driver = AppDriver(["-open", "shelf"], language: "en")
        XCTAssertTrue(driver.app.staticTexts["Free play"].waitForExistence(timeout: 8))
        snap("landscape-shelf-en")
        driver.tap("back")
        driver.element("grown-ups").press(forDuration: 1.4)
        XCTAssertTrue(driver.element("done").waitForExistence(timeout: 5))
        snap("landscape-grown-ups-en")
        driver.tap("正體中文")
        snap("landscape-grown-ups-switched")
        driver.tap("done")
        driver.tap("open-guitar")
        XCTAssertTrue(driver.app.staticTexts["自由彈"].waitForExistence(timeout: 5))
    }
}
