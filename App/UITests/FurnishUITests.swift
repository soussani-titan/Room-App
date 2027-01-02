import XCTest

/// The app furnishes a room, and then the whole home.
@MainActor
final class FurnishUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testFurnishingAHome() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Furnish for Me"].tap()
        let bar = app.navigationBars["Furnish for Me"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        XCTAssertTrue(wait(until: 60) { bar.buttons["Add"].isEnabled }, "No idea")
        sleep(5)
        capture("furnish-first")

        choose("Industrial", in: app)
        choose("Concrete", in: app)
        scroll(app, to: app.switches["Keep the Furniture I Have"])
        app.swipeUp(velocity: .slow)  // Away from the very bottom, where it can't be tapped.
        let keep = app.switches["Keep the Furniture I Have"].switches.firstMatch
        tap(keep) { keep.value as? String == "0" }
        XCTAssertTrue(wait(until: 60) { app.buttons["Another Idea"].exists }, "Only one idea")
        sleep(5)
        capture("furnish-industrial")
        app.buttons["Another Idea"].tap()
        sleep(5)
        capture("furnish-another")
        front(app, "Plan").tap()
        XCTAssertTrue(app.descendants(matching: .any)["space-plan"].firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        capture("furnish-plan")

        app.swipeDown()
        scroll(app, to: app.switches["All Rooms"])
        app.switches["All Rooms"].switches.firstMatch.tap()
        XCTAssertTrue(wait(until: 120) { bar.buttons["Add"].isEnabled }, "Not every room was furnished")
        bar.buttons["Add"].tap()
        XCTAssertTrue(text(app, containing: "Saved as the design Industrial").waitForExistence(timeout: 20))
        sleep(5)
        capture("furnish-home")
        openPlan(of: app)
        sleep(1)
        capture("furnish-home-plan")
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
    }

    private func wait(until seconds: TimeInterval, _ isDone: () -> Bool) -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
        while Date.now < end {
            if isDone() { return true }
            usleep(500_000)
        }
        return false
    }
}
