import XCTest

/// Choosing furniture, placing it and changing it.
@MainActor
final class FurnitureUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    func testFurnishingAHome() {
        let app = launch()
        openDemo("Studio", in: app)
        sleep(3)
        capture("furnished-3d")

        app.navigationBars.buttons["Add Furniture"].tap()
        XCTAssertTrue(text(app, containing: "Two-Seat Sofa").waitForExistence(timeout: 20))
        sleep(6)  // The pictures are drawn on the spot.
        capture("catalog")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("samsung")
        XCTAssertTrue(text(app, containing: "Samsung").waitForExistence(timeout: 20))
        sleep(5)
        capture("catalog-samsung")
        // The list is still busy with pictures, and a tap can get lost.
        for _ in 0..<3 where (search.value as? String)?.contains("samsung") == true {
            search.buttons["Clear text"].tap()
            sleep(3)
        }
        search.typeText("armchair")
        XCTAssertTrue(text(app, containing: "Leather Armchair").waitForExistence(timeout: 20))
        text(app, containing: "Leather Armchair").tap()
        XCTAssertTrue(app.buttons["Add to Home"].waitForExistence(timeout: 20))
        sleep(4)
        capture("catalog-item")
        app.buttons["Add to Home"].tap()

        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 20))
        sleep(2)
        capture("item-added-3d")
        openPlan(of: app)
        XCTAssertTrue(element(app, "plan").waitForExistence(timeout: 20))
        sleep(1)
        capture("item-plan")
        app.buttons["Turn"].tap()
        app.buttons["Duplicate"].tap()
        sleep(1)
        capture("item-copied")
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForNonExistence(timeout: 5))
        leave(app)
    }

    func testMovingAndChangingFurniture() {
        let app = launch()
        openDemo("Two-Bedroom Apartment", in: app)
        openPlan(of: app)
        XCTAssertTrue(element(app, "plan").waitForExistence(timeout: 20))
        sleep(1)
        capture("furnished-plan")
        let sofa = text(app, containing: "Three-Seat Sofa,")
        XCTAssertTrue(sofa.waitForExistence(timeout: 20))
        sofa.tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 20))
        sleep(1)
        let before = sofa.frame
        let start = sofa.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 60)), withVelocity: .slow,
            thenHoldForDuration: 0.3)
        sleep(1)
        XCTAssertNotEqual(before.midY, sofa.frame.midY, accuracy: 5, "The sofa didn't move")
        capture("item-moved")
        app.buttons["Undo"].tap()

        // What a scan took for the wrong thing becomes the right one in its place.
        sofa.tap()
        element(app, "item-card").buttons["More"].firstMatch.tap()
        app.buttons["Change to Something Else"].tap()
        XCTAssertTrue(app.navigationBars["Furniture"].waitForExistence(timeout: 20))
        text(app, containing: "Two-Seat Sofa").tap()
        app.buttons["Change to This"].tap()
        XCTAssertTrue(app.buttons["Change to This"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "Two-Seat Sofa").waitForExistence(timeout: 20))
        sleep(1)
        capture("item-replaced")
        app.buttons["Undo"].tap()

        sofa.tap()
        app.buttons["Colors"].tap()
        XCTAssertTrue(app.buttons["Color 2d4763"].firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        capture("item-colors")
        app.buttons["Color 2d4763"].firstMatch.tap()
        app.buttons["Done"].tap()
        app.buttons["3D"].tap()
        sleep(3)
        capture("item-painted-3d")
        element(app, "item-card").buttons["Close"].tap()

        app.buttons["More"].tap()
        app.buttons["Furniture List"].tap()
        XCTAssertTrue(app.navigationBars["Furniture List"].waitForExistence(timeout: 20))
        sleep(1)
        capture("item-list")
        app.buttons["Done"].tap()
        walkThrough(app)
        capture("walk-furnished")
        app.buttons["Close"].tap()
        leave(app)
    }

    private func leave(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 20))
    }

    func testImportAModel() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--reset-for-ui-tests", "--sample-model", "-units", "metric", "-hasSeenOnboarding", "YES",
        ]
        app.launch()
        openDemo("Studio", in: app)
        app.navigationBars.buttons["Add Furniture"].tap()
        XCTAssertTrue(text(app, containing: "Two-Seat Sofa").waitForExistence(timeout: 20))
        app.buttons["My Models"].tap()
        tap(app.buttons["Import 3D Model"]) { app.navigationBars["Import 3D Model"].exists }
        let picture = app.descendants(matching: .any)["model-picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 60))
        capture("import-model")
        // As wide as the app wrote it.
        XCTAssertTrue(text(app, containing: "160 cm").exists)
        app.buttons["Turn"].tap()
        app.buttons["Turn"].tap()
        sleep(3)
        capture("import-model-turned")
        app.buttons["Turn"].tap()
        app.buttons["Turn"].tap()
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Add to Home"].waitForExistence(timeout: 20))
        sleep(2)
        capture("import-model-saved")
        app.buttons["Add to Home"].tap()
        XCTAssertTrue(app.buttons["Duplicate"].waitForExistence(timeout: 20))
        sleep(3)
        capture("import-model-placed")
    }

    /// A model with a picture on it gets the colours of the picture, in the right places.
    func testImportAPaintedModel() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--reset-for-ui-tests", "--painted-model", "-units", "metric", "-hasSeenOnboarding", "YES",
        ]
        app.launch()
        openDemo("Studio", in: app)
        app.navigationBars.buttons["Add Furniture"].tap()
        XCTAssertTrue(text(app, containing: "Two-Seat Sofa").waitForExistence(timeout: 20))
        app.buttons["My Models"].tap()
        tap(app.buttons["Import 3D Model"]) { app.navigationBars["Import 3D Model"].exists }
        let picture = app.descendants(matching: .any)["model-picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 60))
        capture("import-model-painted")
    }
}
