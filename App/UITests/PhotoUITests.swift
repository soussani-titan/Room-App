import XCTest

/// Photos with real light.
@MainActor
final class PhotoUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testTakingAPhoto() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        walkThrough(app)
        app.buttons["Take a Photo"].tap()
        XCTAssertTrue(element(app, "photo").waitForExistence(timeout: 120))
        capture("photo-first-look")
        XCTAssertTrue(element(app, "photo-finished").waitForExistence(timeout: 420))
        capture("photo-wide")
        XCTAssertTrue(app.buttons["Share"].exists)
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.75)
        sleep(2)
        capture("photo-brighter")
        app.segmentedControls.buttons["Upright"].tap()
        XCTAssertTrue(element(app, "photo").waitForExistence(timeout: 120))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Take a Photo"].waitForExistence(timeout: 20))
    }

    private func element(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any)[name].firstMatch
    }
}
