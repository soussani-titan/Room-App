import XCTest

@MainActor
final class WalkProbeUITests: XCTestCase {
    func testOld() { run(old: true) }
    func testNew() { run(old: false) }

    private func run(old: Bool) {
        let app = XCUIApplication()
        app.launchArguments = [
            "--reset-for-ui-tests", "-units", "metric", "-hasSeenOnboarding", "YES", "-oldWay", old ? "YES" : "NO",
        ]
        app.launch()
        openDemo("Two-Bedroom Apartment", in: app)
        var times: [String] = []
        for round in 0..<7 {
            if round % 2 == 1 {
                openPlan(of: app)
                app.buttons["3D"].tap()
                _ = app.buttons["Walk Through"].waitForExistence(timeout: 20)
            }
            app.buttons["Walk Through"].tap()
            let start = Date.now
            var found = false
            while Date.now.timeIntervalSince(start) < 80 {
                if sky() < 0.5 { found = true; break }
                usleep(300_000)
            }
            times.append(found ? String(format: "%.1f", Date.now.timeIntervalSince(start)) : "never")
            let note = XCTAttachment(string: times.joined(separator: " "))
            note.name = old ? "times-old" : "times-new"
            note.lifetime = .keepAlways
            add(note)
            app.buttons["Close"].tap()
            _ = app.buttons["Walk Through"].waitForExistence(timeout: 20)
            sleep(2)
            if round == 1 { capture(old ? "back-old" : "back-new") }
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
