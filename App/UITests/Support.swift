import XCTest

extension XCTestCase {
    /// Kept in the test results so the screens can be looked at without a Mac.
    @MainActor func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func text(_ app: XCUIApplication, containing value: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    @MainActor func openDemo(_ title: String, in app: XCUIApplication) {
        app.navigationBars.buttons["New Project"].tap()
        app.buttons[title].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dollhouse"].firstMatch.waitForExistence(timeout: 20))
    }
}
