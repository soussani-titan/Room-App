import XCTest

/// Day and night in the walkthrough, and which way is north.
@MainActor
final class LightUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    /// `adjust` stops after a few points, and a quick drag ends before the slow Simulator follows.
    private func drag(_ slider: XCUIElement, to position: Double) {
        func isThere() -> Bool { abs(slider.normalizedSliderPosition - position) < 0.06 }
        for _ in 0..<6 where !isThere() {
            slider.coordinate(withNormalizedOffset: CGVector(dx: slider.normalizedSliderPosition, dy: 0.5))
                .press(
                    forDuration: 0.3,
                    thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: position, dy: 0.5)),
                    withVelocity: .slow, thenHoldForDuration: 1)
            sleep(2)
        }
        XCTAssertTrue(isThere(), "The slider stopped at \(slider.normalizedSliderPosition)")
    }

    func testDayAndNight() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["Plan"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["plan"].firstMatch.waitForExistence(timeout: 10))

        app.buttons["Plan Options"].tap()
        app.buttons["Set North"].tap()
        let dial = app.descendants(matching: .any)["north-dial"].firstMatch
        XCTAssertTrue(dial.waitForExistence(timeout: 10))
        // North is down, so the sun comes in through the living room's window.
        dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.94)).tap()
        sleep(1)
        capture("light-north")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["north"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        capture("light-plan")

        app.buttons["3D"].tap()
        app.buttons["Walk Through"].tap()
        let walk = app.descendants(matching: .any)["walkthrough"].firstMatch
        XCTAssertTrue(walk.waitForExistence(timeout: 20))
        waitForRooms(timeout: 90)
        sleep(5)
        capture("light-morning")
        let morning = brightness()

        app.buttons["Light"].tap()
        let time = app.sliders["Time of Day"]
        XCTAssertTrue(time.waitForExistence(timeout: 10))
        capture("light-panel")
        app.buttons["Lamps Off"].tap()
        drag(time, to: 0.92)
        waitForLight("A night without lamps is darker than a morning") { $0 < morning * 0.85 }
        capture("light-dark")
        let dark = brightness()
        app.buttons["Lamps On"].tap()
        waitForLight("Lamps light the room") { $0 > dark * 1.15 }
        capture("light-night")
        drag(time, to: 0.7)
        sleep(20)
        app.buttons["Light"].tap()
        sleep(2)
        capture("light-evening")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Walk Through"].waitForExistence(timeout: 10))
    }
}
