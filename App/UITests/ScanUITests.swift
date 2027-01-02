import XCTest

/// Runs the real scan screens on the simulated scanner.
@MainActor
final class ScanUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    /// RoomPlan may report nothing while it scans. The rooms must be there all the same.
    func testRoomsAreKeptWithoutLiveUpdates() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES", "-simulatesSilentScan",
            "YES",
        ]
        app.launch()
        app.navigationBars.buttons["New Project"].tap()
        app.buttons["New Home"].tap()
        let alert = app.alerts["New Project"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        alert.textFields.firstMatch.typeText("Silent")
        alert.buttons["Create"].tap()
        app.buttons["Scan Home"].tap()
        XCTAssertTrue(app.buttons["Next Room"].waitForExistence(timeout: 20))
        app.buttons["Next Room"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["scan-loss"].firstMatch.waitForExistence(timeout: 20))
        capture("scan-too-short")
        sleep(7)
        app.buttons["Next Room"].tap()
        XCTAssertTrue(text(app, containing: "1 room done").waitForExistence(timeout: 20))
        sleep(7)
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.buttons["Open Home"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.switches["Add Furniture to the Plan"].exists)
        capture("scan-furniture")
        app.buttons["Open Home"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dollhouse"].firstMatch.waitForExistence(timeout: 20))
        sleep(3)
        capture("scan-furnished-home")
    }

    func testAScanSurvivesAKillAndBecomesAHome() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        app.navigationBars.buttons["New Project"].tap()
        app.buttons["New Home"].tap()
        let alert = app.alerts["New Project"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        alert.textFields.firstMatch.typeText("Scanned")
        alert.buttons["Create"].tap()
        app.buttons["Scan Home"].tap()

        // The simulated person walks through a door, so the second room starts without a tap.
        XCTAssertTrue(text(app, containing: "1 room done").waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Next Room"].waitForExistence(timeout: 20))
        capture("scan-second-room")
        app.terminate()

        app.launchArguments = ["-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        text(app, containing: "Scanned").tap()
        XCTAssertTrue(app.buttons["Continue Scan"].waitForExistence(timeout: 20))
        app.buttons["Continue Scan"].tap()
        XCTAssertTrue(text(app, containing: "2 rooms done").waitForExistence(timeout: 60))
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.buttons["Open Home"].waitForExistence(timeout: 20))
        capture("scan-summary")
        app.buttons["Open Home"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dollhouse"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Add Rooms"].waitForExistence(timeout: 20))
        sleep(3)
        capture("scan-home")

        // A changed name must survive scanning the room again.
        app.navigationBars.buttons["Rooms"].tap()
        text(app, containing: "Kitchen").tap()
        app.buttons["Rename"].tap()
        let rename = app.alerts["Rename Room"]
        XCTAssertTrue(rename.waitForExistence(timeout: 20))
        rename.textFields.firstMatch.typeText(" Renamed")
        rename.buttons["Rename"].tap()
        XCTAssertTrue(text(app, containing: "Kitchen Renamed").waitForExistence(timeout: 20))
        capture("scan-rooms")
        // The kitchen is open to the living room, which is no fault of the scan.
        XCTAssertFalse(text(app, containing: "outline are missing").exists)
        text(app, containing: "Kitchen Renamed").tap()
        app.buttons["Scan Again"].tap()
        XCTAssertTrue(text(app, containing: "Scanning Kitchen Renamed again").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 20))
        sleep(6)
        capture("scan-again")
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.buttons["Open Home"].waitForExistence(timeout: 20))
        app.buttons["Open Home"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Rooms"].waitForExistence(timeout: 20))
        app.navigationBars.buttons["Rooms"].tap()
        XCTAssertTrue(text(app, containing: "Kitchen Renamed").waitForExistence(timeout: 20))
        XCTAssertTrue(text(app, containing: "Living").exists)
        app.buttons["Done"].tap()
    }
}
