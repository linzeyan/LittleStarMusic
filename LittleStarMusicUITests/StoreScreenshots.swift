import XCTest

@MainActor
final class StoreScreenshots: XCTestCase {
    func testStoreScreenshotsInChinese() { shoot("zh-Hant") }

    func testStoreScreenshotsInEnglish() { shoot("en") }

    private func shoot(_ language: String) {
        continueAfterFailure = false
        let song = ["-song", "01-twinkle-twinkle", "-steps", "8"]
        for (name, ready, arguments) in [
            ("01-keyboard", "score", ["-open", "play"] + song),
            ("02-guitar", "strings", ["-open", "play", "-instrument", "guitar"] + song),
            ("03-shelf", "song-free", ["-open", "shelf"]),
            ("04-voices", "voice", ["-open", "play"]),
            ("05-home", "open-guitar", []),
        ] {
            let driver = AppDriver(arguments, language: language)
            XCTAssertTrue(driver.element(ready).waitForExistence(timeout: 8), name)
            if ready == "voice" { driver.tap("voice") }
            snap("store-\(language)-\(name)", after: 3)
        }
    }
}
