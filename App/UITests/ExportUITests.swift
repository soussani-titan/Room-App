import XCTest

/// Taking a finished design out of the app.
@MainActor
final class ExportUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testExports() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Export"].tap()
        XCTAssertTrue(text(app, containing: "Design Book").waitForExistence(timeout: 20))
        capture("export-presets")

        text(app, containing: "Design Book").tap()
        XCTAssertTrue(text(app, containing: "8 pages").waitForExistence(timeout: 20))
        sleep(1)
        capture("export-plan")
        app.swipeUp()
        sleep(1)
        capture("export-options")
        app.buttons["Create"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["document"].firstMatch.waitForExistence(timeout: 60))
        sleep(2)
        capture("export-document")
        app.swipeUp()
        sleep(1)
        capture("export-document-plans")

        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        text(app, containing: "3D and CAD").tap()
        XCTAssertTrue(app.buttons["Create"].waitForExistence(timeout: 20))
        app.buttons["Create"].tap()
        let model = text(app, containing: "Two-Bedroom Apartment.usdz")
        XCTAssertTrue(model.waitForExistence(timeout: 60))
        XCTAssertTrue(text(app, containing: "Two-Bedroom Apartment.dxf").exists)
        XCTAssertTrue(app.buttons["Share"].exists)
        capture("export-files")
        // For looking at: the virtual iPhone may have no viewer for models.
        model.tap()
        sleep(8)
        capture("export-quick-look")
    }

    func testVideoTour() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Studio", in: app)
        app.buttons["More"].tap()
        app.buttons["Export"].tap()
        XCTAssertTrue(text(app, containing: "Share a Preview").waitForExistence(timeout: 20))
        text(app, containing: "Share a Preview").tap()
        // Photos have a test of their own, and take long here.
        let photos = app.switches.matching(NSPredicate(format: "label CONTAINS 'Photos of Rooms'")).firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 20))
        photos.switches.firstMatch.tap()
        capture("video-plan")
        app.buttons["Create"].tap()
        let video = text(app, containing: "Studio.mp4")
        XCTAssertTrue(video.waitForExistence(timeout: 900))
        XCTAssertTrue(text(app, containing: "Studio.html").exists)
        capture("video-files")
        video.tap()
        for number in 1...6 {
            sleep(3)
            capture("video-\(number)")
        }
    }
}
