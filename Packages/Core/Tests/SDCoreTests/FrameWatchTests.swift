import SDCore
import Testing

struct FrameWatchTests {
    private func run(_ watch: inout FrameWatch, _ rate: Double, seconds: Double) {
        for _ in 0..<Int(rate * seconds) { _ = watch.add(1 / rate) }
    }

    @Test func aSmoothPictureKeepsEverything() {
        var watch = FrameWatch(levels: 2)
        run(&watch, 60, seconds: 30)
        #expect(watch.level == 0)
        #expect(abs(watch.rate - 60) < 1)
    }

    @Test func aSlowOneGoesDownStepByStepAndStays() {
        var watch = FrameWatch(levels: 2)
        run(&watch, 30, seconds: 4.5)
        #expect(watch.level == 1)
        run(&watch, 60, seconds: 20)
        #expect(watch.level == 1)
        run(&watch, 30, seconds: 30)
        #expect(watch.level == 2)
    }

    @Test func oneHiccupIsNothing() {
        var watch = FrameWatch(levels: 2)
        run(&watch, 60, seconds: 6)
        run(&watch, 20, seconds: 2)
        run(&watch, 60, seconds: 6)
        // Away in another app.
        let counted = watch.add(40)
        #expect(!counted)
        #expect(watch.level == 0)
    }
}
