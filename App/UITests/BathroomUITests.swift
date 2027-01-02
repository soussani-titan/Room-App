import XCTest

/// Planning a bathroom and adding it.
@MainActor
final class BathroomUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testPlanningABathroom() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Plan Bathroom"].tap()
        let bar = app.navigationBars["Bathroom"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        XCTAssertTrue(wait(until: 60) { bar.buttons["Add"].isEnabled }, "No plan")
        sleep(5)
        capture("bathroom-first")

        front(app, "Plan").tap()
        XCTAssertTrue(app.descendants(matching: .any)["space-plan"].firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        capture("bathroom-plan")
        if app.buttons["Another Layout"].exists {
            app.buttons["Another Layout"].tap()
            sleep(2)
            capture("bathroom-another")
        }

        // Any wall, and a bathtub instead of the shower.
        scroll(app, to: app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Shower'")).firstMatch)
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Shower'")).firstMatch.tap()
        front(app, "None").tap()
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Bathtub'")).firstMatch.tap()
        front(app, "170 cm").tap()
        sleep(2)
        XCTAssertTrue(wait(until: 60) { bar.buttons["Add"].isEnabled }, "No plan with a bathtub")
        front(app, "3D").tap()
        sleep(15)  // The room is built anew.
        capture("bathroom-tub")

        bar.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["Walk Through"].waitForExistence(timeout: 20))
        sleep(3)
        capture("bathroom-home")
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
