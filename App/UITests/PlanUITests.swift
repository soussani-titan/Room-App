import XCTest

@MainActor
final class PlanUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func openPlan(_ demo: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo(demo, in: app)
        openPlan(of: app)
        return app
    }

    /// Touches the plan itself where something is drawn, like a finger would.
    private func touch(_ app: XCUIApplication, _ label: String) -> XCUICoordinate {
        let element = text(app, containing: label)
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(label) is not on the plan")
        return element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    private func enter(_ value: String, in app: XCUIApplication, understoodAs expected: String) {
        let field = app.textFields["length"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(value)
        XCTAssertEqual(app.staticTexts["understood"].label, expected)
        app.buttons["Save"].tap()
    }

    func testAMeasuredWallCorrectsThePlan() {
        let app = openPlan("Studio")
        sleep(1)
        capture("plan-studio")
        touch(app, "Living Area, 28").tap()
        XCTAssertTrue(text(app, containing: "Ceiling Height").waitForExistence(timeout: 20))
        sleep(1)
        capture("plan-room")

        touch(app, "Wall, 6.00 m").tap()
        let side = text(app, containing: "Living Area, left side")
        XCTAssertTrue(side.waitForExistence(timeout: 20))
        sleep(1)
        capture("plan-wall")
        side.tap()
        enter("5.8", in: app, understoodAs: "5.80 m")
        XCTAssertTrue(text(app, containing: "Corrected.").waitForExistence(timeout: 20))
        XCTAssertTrue(text(app, containing: "Measured").waitForExistence(timeout: 20))
        sleep(1)
        capture("plan-measured")

        app.buttons["Plan Options"].tap()
        app.buttons["Tape Measures"].tap()
        XCTAssertTrue(text(app, containing: "the plan was off by about").waitForExistence(timeout: 20))
        sleep(1)
        capture("tape-measures")
        app.buttons["Done"].tap()

        app.buttons["Undo"].tap()
        XCTAssertTrue(text(app, containing: "Wall, 6.00 m").waitForExistence(timeout: 20))
    }

    func testWallsAndOpeningsCanBeChanged() {
        let app = openPlan("Two-Bedroom Apartment")
        sleep(1)
        capture("plan-apartment")
        // The wall between living room and kitchen.
        touch(app, "Wall, 3.00 m").tap()
        XCTAssertTrue(app.buttons["Window"].waitForExistence(timeout: 20))
        app.buttons["Window"].tap()
        let width = text(app, containing: "Distance to Corner")
        XCTAssertTrue(width.waitForExistence(timeout: 20))
        text(app, containing: "Width").tap()
        enter("80", in: app, understoodAs: "0.80 m")
        XCTAssertTrue(text(app, containing: "Window, 0.80 m").waitForExistence(timeout: 20))
        sleep(1)
        capture("plan-window")

        app.buttons["Close"].tap()
        let bedroom = touch(app, "Bedroom, 13")
        bedroom.tap()
        app.buttons["More"].tap()
        app.buttons["Divide Room"].tap()
        XCTAssertTrue(app.buttons["Open, Without a Wall"].waitForExistence(timeout: 20))
        app.buttons["With a Wall"].tap()
        XCTAssertTrue(text(app, containing: "New Room").waitForExistence(timeout: 20))
        sleep(1)
        capture("plan-divided")

        // The new wall is selected, so it can be dragged right away.
        let wall = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Wall,' AND selected == true")).firstMatch
        XCTAssertTrue(wall.waitForExistence(timeout: 20))
        let before = text(app, containing: "New Room,").label
        let start = wall.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -30)))
        sleep(1)
        XCTAssertNotEqual(text(app, containing: "New Room,").label, before, "The wall didn't move")
        capture("plan-dragged")
    }

    func testTheRulerMeasuresWithoutChangingAnything() {
        let app = openPlan("Two-Floor House")
        app.buttons["Measure"].tap()
        let plan = app.descendants(matching: .any)["plan"].firstMatch
        plan.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.42)).tap()
        plan.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.42)).tap()
        XCTAssertTrue(text(app, containing: "Drag an end").waitForExistence(timeout: 20))
        sleep(1)
        capture("plan-ruler")
        XCTAssertFalse(app.buttons["Undo"].isEnabled)
    }
}
