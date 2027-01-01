import XCTest

/// Runs the real scan screens on the simulated scanner.
@MainActor
final class ScanUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ app: XCUIApplication, containing value: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    func testAScanSurvivesAKillAndBecomesAHome() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-hasSeenOnboarding", "YES"]
        app.launch()
        app.navigationBars.buttons["New Project"].tap()
        app.buttons["New Home"].tap()
        let alert = app.alerts["New Project"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.textFields.firstMatch.typeText("Scanned")
        alert.buttons["Create"].tap()
        app.buttons["Scan Home"].tap()

        // The simulated person walks through a door, so the second room starts without a tap.
        XCTAssertTrue(text(app, containing: "1 room done").waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Next Room"].waitForExistence(timeout: 5))
        capture("scan-second-room")
        app.terminate()

        app.launchArguments = ["-hasSeenOnboarding", "YES"]
        app.launch()
        text(app, containing: "Scanned").tap()
        XCTAssertTrue(app.buttons["Continue Scan"].waitForExistence(timeout: 10))
        app.buttons["Continue Scan"].tap()
        XCTAssertTrue(text(app, containing: "2 rooms done").waitForExistence(timeout: 60))
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.buttons["Open Home"].waitForExistence(timeout: 20))
        capture("scan-summary")
        app.buttons["Open Home"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dollhouse"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Add Rooms"].waitForExistence(timeout: 5))
        sleep(3)
        capture("scan-home")
    }
}
