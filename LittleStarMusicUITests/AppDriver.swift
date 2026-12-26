import XCTest

@MainActor
struct AppDriver {
    let app = XCUIApplication()

    init(_ arguments: String...) { self.init(arguments, language: "zh-Hant") }

    init(_ arguments: [String], language: String?) {
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = (language.map { ["-AppleLanguages", "(\($0))"] } ?? []) + ["-silent", "YES"] + arguments
        app.launch()
    }

    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(id).waitForExistence(timeout: 8), id, file: file, line: line)
        element(id).tap()
    }

    var next: XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "value == %@ AND (identifier BEGINSWITH 'key-' OR identifier BEGINSWITH 'chord-')", "下一個")
        ).firstMatch
    }

    func pluck(string: Int) {
        element("strings").coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: (Double(string) + 0.5) / 6)).tap()
    }

    func strum() {
        let strings = element("strings")
        strings.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.02)).press(
            forDuration: 0, thenDragTo: strings.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.98)),
            withVelocity: .fast, thenHoldForDuration: 0)
    }
}

extension XCTestCase {
    @MainActor
    func snap(_ name: String, after seconds: Double = 0.6) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
