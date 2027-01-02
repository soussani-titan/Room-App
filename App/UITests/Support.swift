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

    /// Waits until the walkthrough has become brighter or darker. Without a real graphics chip it
    /// draws seconds after a change.
    /// - Parameter isDone: gets the brightness now, from 0 to 1.
    @MainActor func waitForLight(
        _ expectation: String, timeout: TimeInterval = 90, until isDone: (Double) -> Bool
    ) {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            if isDone(brightness()) {
                sleep(2)
                return
            }
            usleep(700_000)
        }
        capture("light-unchanged")
        XCTFail("\(expectation), but the brightness is \(brightness())")
    }

    /// Does something that has to change what the walkthrough shows, and waits until the picture
    /// has changed and stands still again. Without that, a picture drawn late would be taken for
    /// the effect of the next touch.
    @MainActor func expectMove(_ name: String, timeout: TimeInterval = 90, after action: () -> Void) {
        let before = smallScreen().pixels
        action()
        let end = Date.now.addingTimeInterval(timeout)
        var last = before
        var still = Date.now
        while Date.now < end {
            let now = smallScreen().pixels
            if difference(now, last) > 0.3 {
                last = now
                still = .now
            }
            if difference(last, before) > 1, Date.now.timeIntervalSince(still) > 6 { return }
            usleep(700_000)
        }
        capture("\(name)-unchanged")
        XCTFail("The view did not change: \(name)")
    }

    /// How far apart two pictures are on average, from 0 to 255, without what is above and below
    /// the walkthrough's own buttons.
    private func difference(_ one: [UInt8], _ other: [UInt8]) -> Double {
        let middle = one.count / 4..<one.count * 2 / 3
        let sum = middle.reduce(0) { $0 + abs(Int(one[$1]) - Int(other[$1])) }
        return Double(sum) / Double(max(middle.count, 1))
    }

    /// Of the walkthrough, below its panels and above the stick.
    @MainActor func brightness() -> Double {
        let (pixels, side) = smallScreen()
        let middle = (side / 2..<side * 2 / 3).flatMap { y in (0..<side).map { (y * side + $0) * 4 } }
        let sum = middle.reduce(0) { $0 + Int(pixels[$1]) + Int(pixels[$1 + 1]) + Int(pixels[$1 + 2]) }
        return Double(sum) / Double(max(middle.count, 1) * 3 * 255)
    }

    /// Of the middle of the screen, where no buttons are. The sky is the only thing in blue.
    @MainActor private func shareOfSky() -> Double {
        let (pixels, side) = smallScreen()
        let middle = (side / 4..<side * 2 / 3).flatMap { y in (0..<side).map { (y * side + $0) * 4 } }
        let sky = middle.count { Int(pixels[$0 + 2]) > Int(pixels[$0]) + 10 }
        return Double(sky) / Double(middle.count)
    }

    /// A few coloured pixels. All blue when there is no picture, which counts as not drawn yet.
    @MainActor private func smallScreen() -> (pixels: [UInt8], side: Int) {
        let side = 12
        guard let image = XCUIScreen.main.screenshot().image.cgImage else {
            return ((0..<side * side * 4).map { $0 % 4 > 1 ? 255 : 0 }, side)
        }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return (pixels, side)
    }
}
