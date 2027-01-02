import XCTest

/// Prices for furniture and paint, and what is there already.
@MainActor
final class ShoppingUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testPricesAddUp() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Shopping List"].tap()
        XCTAssertTrue(app.navigationBars["Shopping List"].waitForExistence(timeout: 20))
        sleep(1)
        capture("shopping-list")

        let armchair = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Armchair'")).firstMatch
        scroll(app, to: armchair)
        let price = app.textFields["price"]
        tap(armchair) { price.exists }
        price.tap()
        price.typeText("250,50")
        let cost = app.descendants(matching: .any)["cost"].firstMatch
        XCTAssertTrue(cost.waitForExistence(timeout: 20))
        capture("shopping-price")
        app.navigationBars.buttons["Shopping List"].tap()
        let sum = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS '250.50' OR value CONTAINS '250.50'")).firstMatch
        XCTAssertTrue(sum.waitForExistence(timeout: 20))
        capture("shopping-sum")
    }
}
