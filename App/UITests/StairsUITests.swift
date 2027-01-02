import XCTest

/// Stairs from one floor to the next.
@MainActor
final class StairsUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func waitForPicture(_ app: XCUIApplication) {
        let picture = app.descendants(matching: .any)["design-picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 60), "The stairs were never drawn")
        sleep(5)  // A change replaces the picture a little later.
    }

    func testStairs() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Floor House", in: app)
        app.buttons["Ground Floor"].tap()
        app.buttons["More"].tap()
        app.buttons["Stairs"].tap()
        XCTAssertTrue(app.navigationBars["Stairs"].waitForExistence(timeout: 20))
        waitForPicture(app)
        XCTAssertTrue(text(app, containing: "They fit here").waitForExistence(timeout: 30))
        capture("stairs-best")

        tap(app.buttons["U-Shaped"]) { app.buttons["U-Shaped"].isSelected }
        waitForPicture(app)
        capture("stairs-u")
        front(app, "Plan").tap()
        XCTAssertTrue(app.descendants(matching: .any)["stairs-plan"].firstMatch.waitForExistence(timeout: 10))
        sleep(2)
        capture("stairs-place")

        app.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 20))
        sleep(3)
        capture("stairs-3d")
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Upper Floor"].tap()
        sleep(3)
        capture("stairs-3d-upper")
        openPlan(of: app)
        sleep(2)
        capture("stairs-plan-upper")
    }
}
