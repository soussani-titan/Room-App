import Foundation
import SDCore
import Testing

@testable import SDSolve

private func sides(_ corners: [PlanPoint], height: Double? = 2.7) -> [RoomInserter.Side] {
    corners.indices.map {
        .init(start: corners[$0], end: corners[($0 + 1) % corners.count], height: height)
    }
}

/// The inner surfaces of a room that exists, as a scan would see them.
private func sides(of room: Room, in floor: Floor) -> [RoomInserter.Side] {
    sides(floor.outline(of: room))
}

@Test(arguments: DemoHome.allCases)
func everyRoomCanBeTakenOutAndPutBack(demo: DemoHome) throws {
    for floor in demo.makeProject().building.floors {
        for (index, room) in floor.rooms.enumerated() {
            let open = room.boundary.contains { floor.wall($0.wall)?.kind == .open }
            if open { continue }
            var without = floor
            without.removeRoom(room.id)
            #expect(without.rooms.count == floor.rooms.count - 1)
            var inserter = RoomInserter()
            inserter.measuresSharedWalls = true
            guard
                let again = try? inserter.insert(
                    room, sides: sides(of: room, in: floor), into: without, at: index)
            else {
                Issue.record("\(room.name) doesn't fit back")
                continue
            }
            #expect(again.rooms.map(\.id) == floor.rooms.map(\.id))
            for other in again.rooms {
                let before = try #require(floor.rooms.first { $0.id == other.id })
                #expect(
                    abs(again.area(of: other) - floor.area(of: before)) < 1e-6,
                    "\(room.name) changed \(other.name)")
            }
            let shared = { (floor: Floor) in floor.walls.count - floor.exteriorSides().count }
            #expect(shared(again) == shared(floor), "\(room.name) shares other walls")
            #expect(again.exteriorSides().count == floor.exteriorSides().count, "\(room.name)")
        }
    }
}

@Test func aBalconyUsesTheWallsBehindIt() throws {
    let floor = DemoHome.apartment.makeProject().building.floors[0]
    // In front of the living room and part of the kitchen; their outer surface is at y = -0.15.
    var inserter = RoomInserter()
    inserter.thickness = 0.1
    let balcony = Room(name: "Balcony", type: .balcony, boundary: [], ceilingHeight: 2.7)
    let added = try inserter.insert(
        balcony, sides: sides([[0, -1.65], [4, -1.65], [4, -0.15], [0, -0.15]], height: 1), into: floor)
    let room = try #require(added.rooms.last)
    #expect(abs(added.area(of: room) - 4 * 1.5) < 1e-6)
    // Three railings and the house wall, cut at one end.
    #expect(added.walls.count == floor.walls.count + 4)
    for other in floor.rooms { #expect(abs(added.area(of: other) - floor.area(of: other)) < 1e-9) }
    // The window stays in the wall that both now share.
    let window = try #require(added.walls.first { $0.openings.contains { $0.width == 2.4 } })
    #expect(added.exteriorSides()[window.id] == nil)
    #expect(window.thickness == 0.3)

    var without = added
    without.removeRoom(room.id)
    #expect(without.walls.count == floor.walls.count)
}

@Test func roomsThatCannotBeAreRefused() throws {
    let floor = DemoHome.apartment.makeProject().building.floors[0]
    let room = Room(name: "New", type: .other, boundary: [], ceilingHeight: 2.7)
    #expect(throws: RoomInserter.Failure.overlaps(floor.rooms[0].id)) {
        try RoomInserter().insert(
            room, sides: sides([[-2, 1], [2, 1], [2, 3], [-2, 3]]), into: floor)
    }
    #expect(throws: RoomInserter.Failure.tooSmall) {
        try RoomInserter().insert(room, sides: sides([[-3, 0], [-2.9, 0], [-2.9, 0.1]]), into: floor)
    }
    // Its side wall would stand in the middle of the living room's window.
    #expect(throws: RoomInserter.Failure.doesNotFit) {
        try RoomInserter().insert(
            room, sides: sides([[0, -2], [2.3, -2], [2.3, -0.15], [0, -0.15]]), into: floor)
    }
}

@Test func anEmptyFloorTakesItsFirstRoom() throws {
    let room = Room(name: "Room", type: .other, boundary: [], ceilingHeight: 2.7)
    let floor = try RoomInserter().insert(
        room, sides: sides([[0, 0], [0, 3], [4, 3], [4, 0]]), into: Floor(name: "Ground Floor"))
    #expect(floor.walls.count == 4)
    #expect(abs(floor.area(of: floor.rooms[0]) - 12) < 1e-9)
}

/// Rooms scanned in one go and rooms added one by one should give the same home.
@Test(arguments: DemoHome.allCases, 1...60)
func roomsAddedOneByOneKeepTheirSize(demo: DemoHome, seed: Int) throws {
    let original = demo.makeProject().building.floors[0]
    var scan = SimulatedScan()
    scan.drift = 0.02
    scan.turn = 0.005
    scan.noise = 0.01
    scan.seed = UInt64(seed)
    let scans = scan.rooms(of: original)
    let outlines = scans.map { RoomOutliner.outline(of: $0)! }
    var inserter = RoomInserter()
    inserter.measuresSharedWalls = true
    var floor = Floor(name: "")
    for (room, outline) in zip(original.rooms, outlines) {
        do {
            floor = try inserter.insert(
                room, sides: outline.map { .init(start: $0.start, end: $0.end, height: $0.height) },
                into: floor)
        } catch {
            Issue.record("\(room.name): \(error)")
            return
        }
    }
    for (room, outline) in zip(floor.rooms, outlines) {
        let scanned = abs(PlanGeometry.signedArea(outline.map(\.start)))
        #expect(abs(floor.area(of: room) - scanned) < 0.03 * scanned + 0.05, "\(room.name)")
    }
}
