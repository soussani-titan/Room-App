import SDCore
import SDScan
import Testing

private func room(_ sides: Int = 4, confidence: ScannedRoom.Confidence = .high) -> ScannedRoom {
    let corners: [PlanPoint] = [[0, 0], [4, 0], [4, 3], [0, 3]]
    return ScannedRoom(
        walls: (0..<sides).map {
            .init(start: corners[$0], end: corners[($0 + 1) % 4], bottom: 0, top: 2.7, confidence: confidence)
        }, floor: corners)
}

@Test func aCleanScanIsGood() {
    let quality = ScanQuality(room(), goodTracking: 0.97)
    #expect(quality.grade == .good)
    #expect(quality.weaknesses.isEmpty)
}

@Test func eachFaultLowersTheGrade() {
    #expect(ScanQuality(room(), goodTracking: 0.8).grade == .fair)
    #expect(ScanQuality(room(), goodTracking: 0.5).grade == .poor)
    #expect(ScanQuality(room(confidence: .medium), goodTracking: 1).grade == .fair)
    #expect(ScanQuality(room(confidence: .low), goodTracking: 1).grade == .poor)
    #expect(ScanQuality(room(3), goodTracking: 1).weaknesses == [.missingWalls(3.0 / 14)])
}

@Test func aPassageIsNotAMissingWall() {
    var open = room(3)
    open.openings = [
        .init(kind: .passage, center: [0, 1.5], direction: [0, 1], width: 3, bottom: 0, top: 2.7)
    ]
    #expect(ScanQuality(open, goodTracking: 1).grade == .good)
}

@Test func theWorstComesFirst() {
    let quality = ScanQuality(room(3), goodTracking: 0.5)
    #expect(quality.weaknesses == [.lostTracking(0.5), .missingWalls(3.0 / 14)])
}
