import XCTest

@MainActor
final class WalkProbeUITests: XCTestCase {
    private var lines: [String] = []

    private func say(_ line: String) {
        lines.append(line)
        let note = XCTAttachment(string: lines.joined(separator: "\n"))
        note.name = "walk-notes"
        note.lifetime = .keepAlways
        add(note)
    }

    private func wait(_ seconds: TimeInterval) -> String? {
        let start = Date.now
        while Date.now.timeIntervalSince(start) < seconds {
            if sky() < 0.5 { return String(format: "%.1f", Date.now.timeIntervalSince(start)) }
            usleep(300_000)
        }
        return nil
    }

    func testFirst() { probe() }
    func testSecond() { probe() }

    private func probe() {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES"]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        func note() -> String {
            app.buttons["PNote"].tap()
            return app.staticTexts["probe-note"].label
        }
        var order = ["PCam", "PToggle", "PNew", "PNew"]
        for round in 0..<14 {
            app.buttons["Walk Through"].tap()
            if let time = wait(12) {
                say("\(round): \(time), \(note())")
            } else {
                say("\(round): EMPTY, \(note())")
                sleep(3)
                say("  3 s later: \(note())")
                capture("empty-\(round)")
                for remedy in order {
                    app.buttons[remedy].tap()
                    let time = wait(8)
                    say("  \(remedy): \(time ?? "no"), \(note())")
                    if time != nil { break }
                }
                order = Array(order[1..<3] + [order[0], "PNew"])
            }
            app.buttons["Close"].tap()
            _ = app.buttons["Walk Through"].waitForExistence(timeout: 20)
            sleep(2)
        }
    }

    private func sky() -> Double {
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
