import XCTest

/// Does this fit here? The Simulator plays the real room with the walls of a demo home.
@MainActor
final class FitUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testFurnitureInTheRealRoom() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        app.navigationBars.buttons["Does It Fit?"].tap()
        let put = app.buttons["Put It Here"]
        XCTAssertTrue(put.waitForExistence(timeout: 20))
        XCTAssertTrue(text(app, containing: "fit").waitForExistence(timeout: 30))
        XCTAssertTrue(text(app, containing: "Behind").waitForExistence(timeout: 30))
        sleep(2)
        capture("fit-sofa")
        put.tap()
        XCTAssertTrue(app.buttons["Move It"].waitForExistence(timeout: 20))

        // Wider than the room.
        text(app, containing: "Width").tap()
        let field = app.textFields["length"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("600")
        app.buttons["Save"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["fit-status"].firstMatch.waitForExistence(timeout: 20))
        sleep(4)
        capture("fit-too-wide")

        app.buttons["Choose Furniture"].tap()
        text(app, containing: "Two-Seat Sofa").tap()
        app.buttons["Check This Size"].tap()
        app.buttons["Move It"].tap()
        sleep(4)
        capture("fit-catalog")
        XCTAssertTrue(text(app, containing: "Two-Seat Sofa").exists)
        app.buttons["Turn"].tap()
        sleep(3)
        capture("fit-turned")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 20))
    }
}
