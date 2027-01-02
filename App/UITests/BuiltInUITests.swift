import XCTest

/// Building furniture to measure.
@MainActor
final class BuiltInUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func waitForPicture(_ app: XCUIApplication) {
        let picture = app.descendants(matching: .any)["design-picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 60), "The furniture was never drawn")
        sleep(5)  // A change replaces the picture a little later.
    }

    func testBuildingToMeasure() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Studio", in: app)
        app.buttons["More"].tap()
        app.buttons["Build to Measure"].tap()
        app.buttons["Built-In Wardrobe"].tap()
        XCTAssertTrue(app.navigationBars["Built-In Wardrobe"].waitForExistence(timeout: 20))
        waitForPicture(app)
        app.buttons["Look Inside"].tap()
        waitForPicture(app)
        capture("built-in-inside")

        let drawer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Drawer, '")).firstMatch
        XCTAssertTrue(drawer.waitForExistence(timeout: 5))
        drawer.tap()
        XCTAssertTrue(app.buttons["Add a Board"].waitForExistence(timeout: 10))
        sleep(1)
        capture("built-in-selected")
        app.buttons["Add a Board"].tap()

        app.buttons["Size and Place"].tap()
        let fill = app.buttons["Fill This Wall From End to End"]
        XCTAssertTrue(fill.waitForExistence(timeout: 10))
        if fill.isEnabled { fill.tap() }
        waitForPicture(app)
        capture("built-in-place")
        app.swipeUp()
        sleep(1)
        capture("built-in-size")

        app.buttons["Look"].tap()
        XCTAssertTrue(app.buttons["Navy"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Navy"].firstMatch.tap()
        waitForPicture(app)
        capture("built-in-look")

        app.buttons["Add"].tap()
        if app.buttons["Remove It"].waitForExistence(timeout: 3) { app.buttons["Remove It"].tap() }
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 20))
        sleep(3)
        capture("built-in-3d")
        app.buttons["Customize"].tap()
        XCTAssertTrue(app.navigationBars["Built-In Wardrobe"].waitForExistence(timeout: 20))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 10))
    }
}
