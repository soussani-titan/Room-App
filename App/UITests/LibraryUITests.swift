import XCTest

@MainActor
final class LibraryUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(reset: Bool = true, onboarding: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            (reset ? ["--reset-for-ui-tests"] : []) + ["-hasSeenOnboarding", onboarding ? "NO" : "YES"]
        app.launch()
        return app
    }

    /// Kept in the test results so the screens can be looked at without a Mac.
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func text(_ app: XCUIApplication, containing value: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    private func openDemo(_ title: String, in app: XCUIApplication) {
        app.navigationBars.buttons["New Project"].tap()
        app.buttons[title].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dollhouse"].firstMatch.waitForExistence(timeout: 20))
    }

    func testDemoHomeOpensInTheDollhouse() {
        let app = launch()
        openDemo("Two-Bedroom Apartment", in: app)
        sleep(4)  // Let the first frames render for the picture.
        capture("dollhouse-apartment")
        let view = app.descendants(matching: .any)["dollhouse"].firstMatch
        view.swipeLeft()
        view.pinch(withScale: 1.6, velocity: 1)
        sleep(1)
        capture("dollhouse-after-gestures")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        openDemo("Two-Floor House", in: app)
        app.buttons["Upper Floor"].tap()
        sleep(2)
        capture("dollhouse-upper-floor")
    }

    func testRoomEditsSurviveAnImmediateKill() {
        let app = launch()
        openDemo("Studio", in: app)
        app.navigationBars.buttons["Rooms"].tap()
        text(app, containing: "Living Area").tap()
        app.buttons["Rename"].tap()
        let alert = app.alerts["Rename Room"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.textFields.firstMatch.typeText(" Renamed")
        alert.buttons["Rename"].tap()
        XCTAssertTrue(text(app, containing: "Renamed").waitForExistence(timeout: 5))
        capture("rooms")
        app.terminate()

        let again = launch(reset: false)
        text(again, containing: "Studio").tap()
        XCTAssertTrue(again.navigationBars.buttons["Rooms"].waitForExistence(timeout: 10))
        again.navigationBars.buttons["Rooms"].tap()
        XCTAssertTrue(text(again, containing: "Renamed").waitForExistence(timeout: 5), "The edit was lost")
    }

    func testDeletedProjectsCanBeRestored() {
        let app = launch()
        app.navigationBars.buttons["New Project"].tap()
        app.buttons["Empty Project"].tap()
        let alert = app.alerts["New Project"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.textFields.firstMatch.typeText("Test Home")
        alert.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["Nothing Here Yet"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let row = text(app, containing: "Test Home")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("library")
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No Projects Yet"].waitForExistence(timeout: 5))

        app.navigationBars.buttons["Settings"].tap()
        app.buttons["Recently Deleted"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1.2)
        app.buttons["Restore"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing Here"].waitForExistence(timeout: 5))
    }

    func testOnboardingEndsInTheLibrary() {
        let app = launch(onboarding: true)
        XCTAssertTrue(app.staticTexts["Your Home in 3D"].waitForExistence(timeout: 20))
        capture("onboarding")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Good, Not Perfect"].waitForExistence(timeout: 5))
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Get Started"].waitForExistence(timeout: 5))
    }

    func testSettingsMakeBackupAndDiagnosticsAndOpenTheLab() {
        let app = launch()
        app.navigationBars.buttons["Settings"].tap()
        app.buttons["Back Up All Projects"].tap()
        XCTAssertTrue(app.buttons["Save Backup"].waitForExistence(timeout: 10))
        app.buttons["Prepare Diagnostics"].tap()
        XCTAssertTrue(app.buttons["Share Diagnostics"].waitForExistence(timeout: 10))
        capture("settings")

        let version = app.descendants(matching: .any)["version"].firstMatch
        if !version.isHittable { app.swipeUp() }
        version.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        let lab = app.buttons["Device Lab"]
        if !lab.waitForExistence(timeout: 3) { app.swipeDown() }
        XCTAssertTrue(lab.waitForExistence(timeout: 5))
        lab.tap()
        XCTAssertTrue(app.navigationBars["Device Lab"].waitForExistence(timeout: 5))
    }
}
