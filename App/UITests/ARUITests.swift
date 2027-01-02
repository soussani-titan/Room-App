import XCTest

/// Seeing the design in the real home. The Simulator makes up the camera picture.
@MainActor
final class ARUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testDesignInTheRealHome() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["View in Your Home"].tap()
        XCTAssertTrue(text(app, containing: "Walk slowly").waitForExistence(timeout: 20))
        // Recognizes the walls by itself.
        XCTAssertTrue(text(app, containing: "Walls fit within").waitForExistence(timeout: 40))
        sleep(2)
        capture("ar-furniture")

        app.buttons["View Options"].tap()
        app.buttons["Finished Home"].tap()
        sleep(6)
        capture("ar-finished")

        front(app, "Measure").tap()
        let set = app.buttons["Set First Point"]
        XCTAssertTrue(set.waitForExistence(timeout: 20))
        sleep(1)
        set.tap()
        XCTAssertTrue(app.buttons["Set Second Point"].waitForExistence(timeout: 20))
        tap(front(app, "Done")) { !app.buttons["Set Second Point"].exists }

        front(app, "Add Furniture").tap()
        let sofa = text(app, containing: "Two-Seat Sofa")
        XCTAssertTrue(sofa.waitForExistence(timeout: 20))
        sofa.tap()
        app.buttons["Add to Home"].tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 20))
        sleep(2)
        capture("ar-added")
        front(app, "Delete").tap()

        front(app, "Walls and Floors").tap()
        XCTAssertTrue(text(app, containing: "Tap a Wall").waitForExistence(timeout: 20))
        sleep(2)
        capture("ar-colors-empty")
        // Up in the picture there is a wall.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)).tap()
        XCTAssertTrue(app.switches["All Walls"].waitForExistence(timeout: 20))
        choose("Linen", in: app)
        sleep(2)
        capture("ar-colors")
        front(app, "Done").tap()
        XCTAssertTrue(app.buttons["View Options"].waitForExistence(timeout: 20))
        app.buttons["View Options"].tap()
        app.buttons["Before and After"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["before-after"].firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        capture("ar-before-after")

        app.buttons["View Options"].tap()
        app.buttons["Before and After"].tap()
        app.buttons["View Options"].tap()
        app.buttons["Photos of Walls"].tap()
        XCTAssertTrue(text(app, containing: "Photograph pipes").waitForExistence(timeout: 20))
        tap(app.buttons["Take Photo"]) { text(app, containing: "1 photo in this room").exists }
        sleep(4)
        capture("ar-photos")

        app.buttons["View Options"].tap()
        app.buttons["Place Again With Corners"].tap()
        let mark = app.buttons["Mark Corner"]
        XCTAssertTrue(mark.waitForExistence(timeout: 20))
        sleep(1)
        capture("ar-corner")
        tap(mark) { text(app, containing: "Now the next corner").exists }
        sleep(1)
        tap(mark) { text(app, containing: "A third corner").exists }
        sleep(2)
        capture("ar-corners-marked")
        app.buttons["Finish"].tap()
        XCTAssertTrue(text(app, containing: "Walls fit within").waitForExistence(timeout: 20))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["View in Your Home"].waitForExistence(timeout: 20))

        app.buttons["More"].tap()
        app.buttons["Photos of Walls"].tap()
        let photo = app.cells.firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        sleep(1)
        capture("site-photos")
        photo.tap()
        XCTAssertTrue(app.buttons["Delete Photo"].waitForExistence(timeout: 20))
        sleep(1)
        capture("site-photo")
    }
}
