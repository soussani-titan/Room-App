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

@Test func aSideThatIsOpenToAScannedRoomIsNotAMissingWall() {
    #expect(ScanQuality(room(3), goodTracking: 1, open: 3).grade == .good)
}

@Test func openSidesCountOnlyTowardsScannedRooms() throws {
    let floor = DemoHome.studio.makeProject().building.floors[0]
    let living = try #require(floor.rooms.first { $0.type == .living })
    let kitchen = try #require(floor.rooms.first { $0.type == .kitchen })
    let open = floor.openLength(of: living.id, to: [living.id, kitchen.id])
    #expect(open > 2)
    #expect(floor.openLength(of: kitchen.id, to: [living.id]) == open)
    #expect(floor.openLength(of: living.id, to: [living.id]) == 0)
}
