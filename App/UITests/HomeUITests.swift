import XCTest

/// Drawing a home, its floors and versions, and walking through it.
@MainActor
final class HomeUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func drag(_ app: XCUIApplication, from start: CGVector, to end: CGVector) {
        let plan = element(app, "plan")
        plan.coordinate(withNormalizedOffset: start)
            .press(forDuration: 0.1, thenDragTo: plan.coordinate(withNormalizedOffset: end))
    }

    private func leave(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 20))
    }

    func testAHomeCanBeDrawn() {
        let app = launch()
        app.navigationBars.buttons["New Project"].tap()
        app.buttons["New Home"].tap()
        let alert = app.alerts["New Project"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        alert.textFields.firstMatch.typeText("Drawn")
        alert.buttons["Create"].tap()
        app.buttons["Draw Plan"].tap()

        XCTAssertTrue(element(app, "plan").waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Add Room"].isEnabled)
        drag(app, from: CGVector(dx: 0.15, dy: 0.25), to: CGVector(dx: 0.6, dy: 0.45))
        XCTAssertTrue(app.buttons["Add Room"].isEnabled)
        sleep(1)
        capture("draw-first-room")
        app.buttons["Add Room"].tap()
        XCTAssertTrue(text(app, containing: "Ceiling Height").waitForExistence(timeout: 20))
        sleep(1)
        capture("draw-room-card")
        app.buttons["Close"].tap()

        app.buttons["Plan Options"].tap()
        app.buttons["Draw Balcony"].tap()
        // Next to the room that is there.
        let room = text(app, containing: "Room 1,").frame
        let screen = app.windows.firstMatch.frame
        let y = room.midY / screen.height
        drag(app, from: CGVector(dx: 0.62, dy: y - 0.05), to: CGVector(dx: 0.85, dy: y + 0.06))
        sleep(1)
        capture("draw-balcony")
        app.buttons["Add Balcony"].tap()
        XCTAssertTrue(text(app, containing: "Railing Height").waitForExistence(timeout: 20))
        app.buttons["Close"].tap()
        sleep(1)
        capture("draw-home")

        app.buttons["3D"].tap()
        sleep(3)
        capture("draw-home-3d")
        leave(app)
    }

    func testWallsCanBeSeenFromInside() {
        let app = launch()
        openDemo("Two-Bedroom Apartment", in: app)
        openPlan(of: app)
        text(app, containing: "Living Room, 1").tap()
        let row = text(app, containing: "Walls From Inside")
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(element(app, "wall-view").waitForExistence(timeout: 20))
        sleep(1)
        capture("wall-first")
        app.buttons["Wall to the Right"].tap()
        sleep(1)
        capture("wall-second")
        app.buttons["Done"].tap()
        leave(app)
    }

    func testWalkingThroughAHome() {
        let app = launch()
        openDemo("Two-Floor House", in: app)
        app.buttons["Walk Through"].tap()
        XCTAssertTrue(element(app, "walkthrough").waitForExistence(timeout: 20))
        waitForRooms()
        capture("walk-start")
        let stick = element(app, "walking-stick")
        let middle = stick.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        expectMove("walk-ahead") {
            middle.press(
                forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -60)),
                withVelocity: .fast, thenHoldForDuration: 2)
        }
        capture("walk-ahead")
        expectMove("walk-turned") { element(app, "walkthrough").swipeLeft() }
        capture("walk-turned")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Walk Through"].waitForExistence(timeout: 20))
        leave(app)
    }

    func testFloorsAndVersions() {
        let app = launch()
        openDemo("Two-Floor House", in: app)
        app.buttons["More"].tap()
        app.buttons["Versions"].tap()
        app.buttons["Save This Version"].tap()
        let alert = app.alerts["Save This Version"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        alert.textFields.firstMatch.typeText("Two floors")
        alert.buttons["Save"].tap()
        XCTAssertTrue(text(app, containing: "Two floors").waitForExistence(timeout: 20))
        app.buttons["Done"].tap()

        app.navigationBars.buttons["Rooms"].tap()
        sleep(1)
        capture("floors")
        app.swipeUp()
        let add = app.buttons["Add Floor Above"]
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.tap()
        app.buttons["The Same Outer Walls"].tap()
        XCTAssertTrue(app.buttons["Floor 2"].waitForExistence(timeout: 20))
        app.buttons["All"].tap()
        sleep(2)
        capture("three-floors")

        app.buttons["More"].tap()
        app.buttons["Versions"].tap()
        text(app, containing: "Two floors").tap()
        app.buttons["Go Back"].tap()
        XCTAssertTrue(app.buttons["Floor 2"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
        leave(app)
    }
}
