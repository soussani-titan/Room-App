import XCTest

/// How doors and windows look, and what hangs in front of them.
@MainActor
final class OpeningUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func select(_ label: String, in app: XCUIApplication) {
        let element = text(app, containing: label)
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(label) is not on the plan")
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(text(app, containing: "Style").waitForExistence(timeout: 10))
    }

    /// The choice at the end of a row, not the words at its start.
    private func menu(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    func testStylesOfDoorsAndWindows() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["Plan"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["plan"].firstMatch.waitForExistence(timeout: 10))

        // The kitchen door.
        select("Door, 0.90 m", in: app)
        sleep(1)
        capture("opening-door-card")
        text(app, containing: "Style").tap()
        XCTAssertTrue(app.navigationBars["Style"].waitForExistence(timeout: 10))
        sleep(6)  // Every picture is drawn in the background.
        capture("opening-door")
        app.buttons["Panels"].firstMatch.tap()
        app.buttons["Anthracite"].firstMatch.tap()
        menu("Opens", in: app).tap()
        app.buttons["Sliding"].tap()
        sleep(4)
        capture("opening-door-sliding")
        let all = app.switches["Use for All Inside Doors"]
        scroll(app, to: all)
        all.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        sleep(1)
        capture("opening-door-all")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Slide Other Way"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()

        // The kitchen window.
        select("Window, 1.40 m", in: app)
        text(app, containing: "Style").tap()
        XCTAssertTrue(app.navigationBars["Style"].waitForExistence(timeout: 10))
        menu("Glazing Bars", in: app).tap()
        app.buttons["Cross"].tap()
        sleep(4)
        capture("opening-window")
        app.buttons["Done"].tap()
        let dressing = text(app, containing: "Curtains and Blinds")
        XCTAssertTrue(dressing.waitForExistence(timeout: 10))
        dressing.tap()
        XCTAssertTrue(app.buttons["Venetian Blind"].waitForExistence(timeout: 10))
        app.buttons["Venetian Blind"].tap()
        XCTAssertTrue(text(app, containing: "Venetian Blind").waitForExistence(timeout: 10))
        sleep(1)
        capture("opening-window-card")
        app.buttons["Close"].tap()
        sleep(1)
        capture("opening-plan")

        app.buttons["3D"].tap()
        app.buttons["Walk Through"].tap()
        sleep(15)
        capture("opening-walk")
    }
}
