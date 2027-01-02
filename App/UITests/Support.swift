import XCTest

extension XCTestCase {
    /// Kept in the test results so the screens can be looked at without a Mac.
    @MainActor func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func text(_ app: XCUIApplication, containing value: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", value)).firstMatch
    }

    /// A button of the screen in front. The one behind may have buttons with the same name.
    @MainActor func front(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let all = app.buttons.matching(NSPredicate(format: "label == %@", name))
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 20))
        return all.allElementsBoundByIndex.first(where: \.isHittable) ?? all.firstMatch
    }

    /// Rows below the edge of the screen don't exist before the list is scrolled.
    @MainActor func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<4 where !element.waitForExistence(timeout: 3) || !element.isHittable {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.exists, "Not in the list")
    }

    /// iOS ignores touches while a screen slides in, which takes long without a real graphics chip.
    /// A tap that did nothing is repeated, and noted in the results.
    @MainActor func tap(_ button: XCUIElement, until isDone: () -> Bool) {
        for attempt in 1...3 {
            if button.exists { button.tap() }
            let end = Date.now.addingTimeInterval(10)
            while Date.now < end {
                if isDone() { return }
                usleep(300_000)
            }
            let note = XCTAttachment(string: "Tap \(attempt) did nothing: \(button)")
            note.name = "lost-tap"
            note.lifetime = .keepAlways
            add(note)
        }
        XCTFail("Three taps did nothing: \(button)")
    }

    /// Taps a colour or material and makes sure that it is the chosen one afterwards.
    @MainActor func choose(_ name: String, in app: XCUIApplication) {
        let swatch = app.buttons[name].firstMatch
        scroll(app, to: swatch)
        tap(swatch) { swatch.isSelected }
    }

    @MainActor func openPlan(of app: XCUIApplication) {
        let plan = app.descendants(matching: .any)["plan"].firstMatch
        tap(app.buttons["Plan"]) { plan.exists }
    }

    @MainActor func openDemo(_ title: String, in app: XCUIApplication) {
        app.navigationBars.buttons["New Project"].tap()
        app.buttons[title].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dollhouse"].firstMatch.waitForExistence(timeout: 20))
    }

    /// Opens the walkthrough and waits until it shows rooms instead of only the sky behind them.
    ///
    /// Without a real graphics chip, the first picture can take most of a minute. From the third 3D
    /// view of a launch on, some stay empty there: the scene is complete and running, but the system
    /// logs that it has no memory for the picture ("nextDrawable returning nil because allocation
    /// failed"). Then the app is started again, and the empty picture is kept in the results.
    @MainActor func walkThrough(_ app: XCUIApplication) {
        for attempt in 1...3 {
            app.buttons["Walk Through"].tap()
            let view = app.descendants(matching: .any)["walkthrough"].firstMatch
            XCTAssertTrue(view.waitForExistence(timeout: 20))
            let end = Date.now.addingTimeInterval(60)
            while Date.now < end {
                if shareOfSky() < 0.5 { return }
                usleep(700_000)
            }
            capture("walk-blank-\(attempt)")
            app.terminate()
            app.launchArguments.removeAll { $0 == "--reset-for-ui-tests" }
            app.launch()
            app.cells.firstMatch.tap()
            XCTAssertTrue(app.buttons["Walk Through"].waitForExistence(timeout: 20))
        }
        XCTFail("The walkthrough stayed empty after three starts of the app")
    }

    /// Of the middle of the screen, where no buttons are. The sky is the only thing in blue.
    @MainActor private func shareOfSky() -> Double {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return 1 }
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        let middle = (3..<8).flatMap { y in (0..<side).map { (y * side + $0) * 4 } }
        let sky = middle.count { Int(pixels[$0 + 2]) > Int(pixels[$0]) + 10 }
        return Double(sky) / Double(middle.count)
    }
}
