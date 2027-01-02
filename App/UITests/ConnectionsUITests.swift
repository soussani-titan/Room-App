import XCTest

/// Suggesting sockets, switches and pipes, and giving one an exact place.
@MainActor
final class ConnectionsUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testPlanningSocketsAndLights() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        app.buttons["More"].tap()
        app.buttons["Plan Sockets and Lights"].tap()
        let bar = app.navigationBars["Sockets and Lights"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        let add = bar.buttons["Add"]
        let isReady = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true"), object: add)
        XCTAssertEqual(XCTWaiter().wait(for: [isReady], timeout: 60), .completed, "No suggestions")
        sleep(1)
        capture("connections-topics")
        app.swipeUp()
        capture("connections-heights")

        // The plan shows them, with the symbols installers know.
        let plan = app.descendants(matching: .any)["plan"].firstMatch
        tap(add) { plan.exists }
        sleep(2)
        capture("connections-plan")

        app.buttons["Plan Options"].tap()
        app.buttons["Furniture List"].tap()
        let list = app.navigationBars["Furniture List"]
        XCTAssertTrue(list.waitForExistence(timeout: 20))
        front(app, "Sockets & Pipes").tap()
        let socket = app.buttons.matching(
            NSPredicate(format: "label CONTAINS 'Socket' AND label CONTAINS 'above the floor'")
        ).firstMatch
        XCTAssertTrue(socket.waitForExistence(timeout: 20))
        capture("connections-list")
        let card = app.descendants(matching: .any)["item-card"].firstMatch
        tap(socket) { card.exists }
        sleep(1)
        capture("connections-card")

        let left = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'From Left Corner'")).firstMatch
        let height = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Height to Middle'"))
            .firstMatch
        XCTAssertTrue(left.exists)
        height.tap()
        let field = app.textFields["length"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("45")
        tap(front(app, "Save")) { height.label.contains("45 cm") }
        capture("connections-moved")
    }
}
