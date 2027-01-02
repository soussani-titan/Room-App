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
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        sleep(1)
        set.tap()
        XCTAssertTrue(app.buttons["Set Second Point"].waitForExistence(timeout: 5))
        tap(front(app, "Done")) { !app.buttons["Set Second Point"].exists }

        front(app, "Add Furniture").tap()
        let sofa = text(app, containing: "Two-Seat Sofa")
        XCTAssertTrue(sofa.waitForExistence(timeout: 20))
        sofa.tap()
        app.buttons["Add to Home"].tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 10))
        sleep(2)
        capture("ar-added")
        front(app, "Delete").tap()

        app.buttons["View Options"].tap()
        app.buttons["Place Again With Corners"].tap()
        let mark = app.buttons["Mark Corner"]
        XCTAssertTrue(mark.waitForExistence(timeout: 10))
        sleep(1)
        capture("ar-corner")
        for _ in 0..<2 {
            mark.tap()
            sleep(1)
        }
        XCTAssertTrue(text(app, containing: "A third corner").waitForExistence(timeout: 5))
        sleep(2)
        capture("ar-corners-marked")
        app.buttons["Finish"].tap()
        XCTAssertTrue(text(app, containing: "Walls fit within").waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["View in Your Home"].waitForExistence(timeout: 10))
    }
}
