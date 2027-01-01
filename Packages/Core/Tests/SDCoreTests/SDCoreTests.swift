import Foundation
import Testing

@testable import SDCore

@Test func projectNamesAreTrimmedAndBounded() {
    #expect(Project.validatedName("  Home \n") == "Home")
    #expect(Project.validatedName(" \n ") == nil)
    #expect(Project.validatedName(String(repeating: "a", count: 200))?.count == 80)
}

@Test func frameStatsExposeStutterThatTheAverageHides() throws {
    let stats = try #require(
        FrameStats(durations: [Double](repeating: 1.0 / 120, count: 98) + [0.05, 0.05]))
    #expect(stats.frameCount == 100)
    #expect(stats.averageFPS > 100)
    #expect(abs(stats.onePercentLowFPS - 20) < 0.001)
    #expect(abs(stats.worstFrameMilliseconds - 50) < 0.001)
}

@Test func frameStatsRejectUnusableInput() {
    #expect(FrameStats(durations: []) == nil)
    #expect(FrameStats(durations: [0, -1, .nan, .infinity]) == nil)
    #expect(FrameStats(durations: [0, 0.01])?.frameCount == 1)
}

@Test func labReportRoundTrips() throws {
    var report = LabReport()
    var room = LabReport.RoomScan(index: 1)
    room.instructions = ["lowTexture": 3]
    report.scan = [room]
    report.relocalization = [.init(date: Date(timeIntervalSince1970: 10), seconds: nil)]
    let data = try JSONEncoder().encode(report)
    #expect(try JSONDecoder().decode(LabReport.self, from: data) == report)
}
