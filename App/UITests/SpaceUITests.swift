import XCTest

/// Finding places that are too narrow.
@MainActor
final class SpaceUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testCheckingTheSpace() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Space Check"].tap()
        XCTAssertTrue(app.navigationBars["Space Check"].waitForExistence(timeout: 20))
        let wardrobe = text(app, containing: "In Front of Built-In Wardrobe")
        XCTAssertTrue(wardrobe.waitForExistence(timeout: 20))
        capture("space-list")
        wardrobe.tap()
        let select = app.buttons["Select Built-In Wardrobe"]
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        sleep(1)
        capture("space-chosen")
        let toggle = app.switches["Show on Plan and in 3D"].firstMatch
        scroll(app, to: toggle)
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        scroll(app, to: select)
        select.tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 10))
        sleep(3)
        capture("space-3d")
        app.buttons["Plan"].tap()
        sleep(3)
        capture("space-plan")

        // Into the sofa or a wall: it turns red.
        let sofa = text(app, containing: "Three-Seat Sofa,")
        XCTAssertTrue(sofa.waitForExistence(timeout: 5))
        sofa.tap()
        app.buttons["Turn"].tap()
        sleep(1)
        capture("space-turned")
    }
}
