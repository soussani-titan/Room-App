import SDCore
import Testing

struct FrameTallyTests {
    @Test func slowPicturesAreNotHiddenByTheAverage() {
        var tally = FrameTally()
        for index in 0..<1200 { tally.add(index.isMultiple(of: 60) ? 0.05 : 1.0 / 120) }
        #expect(tally.average > 105 && tally.average < 115)
        #expect(abs(tally.low - 20) < 1)
        #expect(tally.stutters == 20)
        #expect(tally.worst == 0.05)
    }

    @Test func breaksDoNotCount() {
        var tally = FrameTally()
        for _ in 0..<60 { tally.add(1.0 / 60) }
        let before = tally
        tally.add(30)
        tally.add(0)
        #expect(tally == before)
        #expect(abs(tally.low - 60) < 3)
        #expect(tally.stutters == 0)
        #expect(FrameTally().average == 0 && FrameTally().low == 0)
    }
}
