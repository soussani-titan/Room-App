import XCTest

/// Several ways to furnish one home.
@MainActor
final class DesignsUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testCopyingComparingAndSwitching() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Designs"].tap()
        let copy = app.buttons["Copy Design 1"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        copy.tap()
        let save = app.alerts.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["Compare"].waitForExistence(timeout: 5))
        sleep(1)
        capture("designs")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Add Furniture"].isHittable, "The name of the design needs too much space")
        XCTAssertTrue(app.buttons["Rooms"].isHittable)

        // The copy loses its sofa.
        app.buttons["Plan"].tap()
        let sofa = text(app, containing: "Three-Seat Sofa,")
        XCTAssertTrue(sofa.waitForExistence(timeout: 10))
        sofa.tap()
        front(app, "Delete").tap()

        app.buttons["Plan Options"].tap()
        app.buttons["Designs"].tap()
        XCTAssertTrue(app.buttons["Compare"].waitForExistence(timeout: 10))
        app.buttons["Compare"].tap()
        let missing = text(app, containing: "Only in Design 1")
        scroll(app, to: missing)
        sleep(1)
        capture("designs-differences")
        app.swipeDown()
        sleep(1)
        capture("designs-compared")
        app.navigationBars.buttons["Designs"].tap()
        app.buttons["Done"].tap()

        // In the real home, one tap brings the sofa back.
        app.buttons["3D"].tap()
        app.buttons["View in Your Home"].tap()
        XCTAssertTrue(text(app, containing: "Walls fit within").waitForExistence(timeout: 60))
        let first = app.segmentedControls.buttons["Design 1"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        sleep(2)
        capture("designs-ar-second")
        first.tap()
        sleep(2)
        XCTAssertTrue(first.isSelected)
        capture("designs-ar-first")
        app.buttons["Close"].tap()
        app.buttons["Plan"].tap()
        XCTAssertTrue(text(app, containing: "Three-Seat Sofa,").waitForExistence(timeout: 10))
    }
}
