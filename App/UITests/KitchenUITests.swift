import XCTest

/// Planning a fitted kitchen and changing it.
@MainActor
final class KitchenUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func waitForPicture(_ app: XCUIApplication) {
        let picture = app.descendants(matching: .any)["design-picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 120), "The kitchen was never drawn")
        // A changed kitchen replaces the picture some seconds later.
        sleep(12)
    }

    func testPlanningAKitchen() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Floor House", in: app)
        app.buttons["More"].tap()
        app.buttons["Plan Kitchen"].tap()
        XCTAssertTrue(app.navigationBars["Kitchen"].waitForExistence(timeout: 20))
        waitForPicture(app)
        capture("kitchen-cabinets")

        let drawers = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Drawers, '")).firstMatch
        XCTAssertTrue(drawers.waitForExistence(timeout: 5))
        drawers.tap()
        sleep(2)
        capture("kitchen-selected")
        scroll(app, to: app.buttons["Split in Two"])

        app.buttons["Layout"].tap()
        sleep(2)
        capture("kitchen-layout")
        // The appliances are below the plan of the room.
        app.swipeUp()
        XCTAssertTrue(app.switches["Washing Machine"].waitForExistence(timeout: 10))
        sleep(1)
        capture("kitchen-appliances")

        app.buttons["Look"].tap()
        scroll(app, to: app.buttons["Navy"].firstMatch)
        app.buttons["Navy"].firstMatch.tap()
        scroll(app, to: app.buttons["White Stone"].firstMatch)
        app.buttons["White Stone"].firstMatch.tap()
        app.buttons["Another Layout"].tap()
        waitForPicture(app)
        capture("kitchen-look")
        XCTAssertTrue(app.navigationBars["Kitchen"].buttons["Undo"].isEnabled)

        app.buttons["Update"].tap()
        if app.buttons["Remove It"].waitForExistence(timeout: 3) { app.buttons["Remove It"].tap() }
        XCTAssertTrue(app.buttons["Edit Kitchen"].waitForExistence(timeout: 20))
        sleep(3)
        capture("kitchen-3d")
        app.buttons["Plan"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["plan"].firstMatch.waitForExistence(timeout: 10))
        sleep(2)
        capture("kitchen-plan")
    }
}
