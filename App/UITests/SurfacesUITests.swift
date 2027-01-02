import XCTest

/// Painting, tiling and laying floors.
@MainActor
final class SurfacesUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testCoveringWallsAndFloors() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        sleep(20)  // Patterns are drawn in the background.
        capture("surfaces-home")
        app.buttons["More"].tap()
        app.buttons["Walls and Floors"].tap()
        XCTAssertTrue(app.navigationBars["Walls and Floors"].waitForExistence(timeout: 20))
        let room = app.descendants(matching: .any)["room-surfaces"].firstMatch
        XCTAssertTrue(room.waitForExistence(timeout: 20))
        sleep(8)
        capture("surfaces-all-walls")

        // Somewhere in the middle of the picture there is a wall or the floor.
        room.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        sleep(3)
        capture("surfaces-one-wall")

        app.segmentedControls.buttons["Floor"].tap()
        sleep(3)
        capture("surfaces-floor")
        let herringbone = app.buttons["Oak Herringbone"].firstMatch
        let swatches = app.buttons["Natural Oak Planks"].firstMatch
        XCTAssertTrue(swatches.waitForExistence(timeout: 20))
        for _ in 0..<4 where !herringbone.exists || !herringbone.isHittable { swipe(app) }
        herringbone.tap()
        sleep(10)
        capture("surfaces-herringbone")
        app.swipeUp()
        sleep(1)
        capture("surfaces-sizes")

        app.segmentedControls.buttons["Ceiling"].tap()
        sleep(3)
        capture("surfaces-ceiling")
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Lowered Part'")).firstMatch.tap()
        app.buttons["Along the Walls"].tap()
        sleep(3)
        capture("surfaces-lowered")
        XCTAssertTrue(app.navigationBars["Walls and Floors"].buttons["Undo"].isEnabled)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Walk Through"].waitForExistence(timeout: 20))
        app.buttons["Walk Through"].tap()
        waitForRooms()
        capture("surfaces-walk")
        // The strip comes on with the lamps.
        app.buttons["Light"].tap()
        app.buttons["Lamps On"].tap()
        app.buttons["Light"].tap()
        sleep(30)
        capture("surfaces-strip")
    }

    /// Along the row of swatches.
    private func swipe(_ app: XCUIApplication) {
        let row = app.buttons["Natural Oak Planks"].firstMatch
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0))
            .withOffset(CGVector(dx: 0, dy: max(row.frame.midY, 420)))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0))
            .withOffset(CGVector(dx: 0, dy: max(row.frame.midY, 420)))
        from.press(forDuration: 0.05, thenDragTo: to)
        sleep(1)
    }
}
