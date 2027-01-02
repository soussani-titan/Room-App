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
        XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 10))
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

    /// Waits until the walkthrough shows rooms instead of only the sky behind them. Without a
    /// real graphics chip, the first picture can take more than ten seconds.
    @MainActor func waitForRooms(timeout: TimeInterval = 45) {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            if shareOfSky() < 0.5 { return }
            usleep(700_000)
        }
        capture("walk-blank")
        XCTFail("The walkthrough stayed empty")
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
