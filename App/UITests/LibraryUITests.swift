import XCTest

@MainActor
final class LibraryUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testProjectsPersistAcrossLaunchesAndCanBeDeleted() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests"]
        app.launch()
        XCTAssertTrue(app.staticTexts["No Projects Yet"].waitForExistence(timeout: 20))

        app.navigationBars.buttons["New Project"].tap()
        let alert = app.alerts["New Project"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.textFields.firstMatch.typeText("Test Home")
        alert.buttons["Create"].tap()
        let row = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Test Home'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 20), "The project was lost on relaunch")

        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        app.buttons["Delete Test Home"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No Projects Yet"].waitForExistence(timeout: 5))
    }

    func testDeveloperMenuOpensDeviceLabAndDiagnosticsAreCreated() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests"]
        app.launch()
        app.navigationBars.buttons["Settings"].tap()

        app.buttons["Prepare Diagnostics"].tap()
        XCTAssertTrue(app.buttons["Share Diagnostics"].waitForExistence(timeout: 10))

        let version = app.descendants(matching: .any)["version"].firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        version.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        let lab = app.buttons["Device Lab"]
        XCTAssertTrue(lab.waitForExistence(timeout: 5))
        lab.tap()
        XCTAssertTrue(app.navigationBars["Device Lab"].waitForExistence(timeout: 5))
    }
}
