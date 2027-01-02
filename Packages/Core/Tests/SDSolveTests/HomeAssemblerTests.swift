import Foundation
import SDCore
import Testing

@testable import SDSolve

private func home(_ demo: DemoHome) -> Floor { demo.makeProject().building.floors[0] }

private func rectangle(
    x: ClosedRange<Double>, y: ClosedRange<Double>, base: Double = 0, withFloor: Bool = true
) -> ScannedRoom {
    let corners: [PlanPoint] = [
        [x.lowerBound, y.lowerBound], [x.upperBound, y.lowerBound], [x.upperBound, y.upperBound],
        [x.lowerBound, y.upperBound],
    ]
    return ScannedRoom(
        walls: corners.indices.map {
            .init(start: corners[$0], end: corners[($0 + 1) % 4], bottom: base, top: base + 2.6)
        }, floor: withFloor ? corners : [])
}

@Test(arguments: DemoHome.allCases, [true, false])
func perfectScansGiveTheHomeBack(demo: DemoHome, hasFloorShape: Bool) throws {
    let original = home(demo)
    // Without a floor shape an open side can't be told from a missed wall. Skip that pair.
    if !hasFloorShape, original.walls.contains(where: { $0.kind == .open }) { return }
    var scan = SimulatedScan()
    scan.hasFloorShape = hasFloorShape
    let result = HomeAssembler().assemble(scan.rooms(of: original))
    let floor = try #require(result.building.floors.first)
    #expect(result.issues.isEmpty)
    #expect(floor.rooms.map(\.id) == original.rooms.map(\.id))
    for (room, expected) in zip(floor.rooms, original.rooms) {
        #expect(abs(floor.area(of: room) - original.area(of: expected)) < 1e-6, "\(expected.name)")
        #expect(room.type == expected.type)
    }
    #expect(floor.walls.count == original.walls.count)
    #expect(floor.walls.count { $0.kind == .open } == original.walls.count { $0.kind == .open })
    #expect(
        floor.walls.reduce(0) { $0 + $1.openings.count }
            == original.walls.reduce(0) { $0 + $1.openings.count })
    let shared = Set(original.exteriorSides().keys)
    #expect(
        result.measuredWalls == original.walls.count { $0.kind == .solid && !shared.contains($0.id) })
    for id in Set(floor.walls.map(\.id)).subtracting(floor.exteriorSides().keys) {
        let wall = try #require(floor.wall(id))
        if wall.kind == .solid { #expect(abs(wall.thickness - 0.12) < 1e-6) }
    }
}

@Test(arguments: DemoHome.allCases, 1...100)
func driftingScansKeepRoomSizesAndLayout(demo: DemoHome, seed: Int) throws {
    let original = home(demo)
    var scan = SimulatedScan()
    scan.drift = 0.02
    scan.turn = 0.005  // 0.3 degrees: 2.6 cm over 5 m.
    scan.noise = 0.01
    scan.seed = UInt64(seed)
    let scans = scan.rooms(of: original)
    let result = HomeAssembler().assemble(scans)
    let floor = try #require(result.building.floors.first)
    #expect(floor.rooms.count == original.rooms.count)
    #expect(!result.issues.contains { if case .overlappingRooms = $0 { true } else { false } })
    for (room, expected) in zip(floor.rooms, original.rooms) {
        let area = floor.area(of: room)
        // Scanned alone, a room has nothing to adapt to. Joining a home must not resize it.
        let alone = try #require(
            HomeAssembler().assemble(scans.filter { $0.id == room.id }).building.floors.first)
        // An open side has no wall, so where a zone ends there is a matter of definition.
        let isClosed = room.boundary.allSatisfy { floor.wall($0.wall)?.kind == .solid }
        let change = abs(area - alone.area(of: alone.rooms[0])) / area
        #expect(change < (isClosed ? 0.01 : 0.08), "\(expected.name)")
        let outline = original.outline(of: expected)
        let perimeter = outline.indices.reduce(0) {
            $0 + (outline[$1] - outline[($1 + 1) % outline.count]).length
        }
        #expect(abs(area - original.area(of: expected)) < perimeter * scan.noise, "\(expected.name)")
    }
    #expect(floor.walls.allSatisfy { $0.length >= 0.03 }, "No slivers")
    #expect(
        floor.walls.reduce(0) { $0 + $1.openings.count }
            == original.walls.reduce(0) { $0 + $1.openings.count })
    // Every door between two rooms is found once, from both sides.
    let inner = Set(original.walls.map(\.id)).subtracting(original.exteriorSides().keys).count
    let found = Set(floor.walls.map(\.id)).subtracting(floor.exteriorSides().keys).count
    #expect(found == inner, "Rooms must share their walls")
}

@Test func wallThicknessIsMeasuredFromBothSides() throws {
    let result = HomeAssembler().assemble([rectangle(x: 0...4, y: 0...3), rectangle(x: 4.17...7, y: 0...3)])
    let floor = result.building.floors[0]
    let shared = try #require(floor.walls.first { floor.exteriorSides()[$0.id] == nil })
    #expect(abs(shared.thickness - 0.17) < 1e-9)
    #expect(result.measuredWalls == 1)
    #expect(floor.rooms.map(\.name) == ["Room 1", "Room 2"])
}

@Test func aPillarInASharedWallKeepsBothRoomsExact() throws {
    // Room A has a 20 cm deep pillar against the wall to room B.
    let corners: [PlanPoint] = [
        [0, 0], [4, 0], [4, 1], [3.8, 1], [3.8, 1.5], [4, 1.5], [4, 3], [0, 3],
    ]
    let a = ScannedRoom(
        walls: corners.indices.map {
            .init(start: corners[$0], end: corners[($0 + 1) % corners.count], bottom: 0, top: 2.6)
        }, floor: corners)
    let b = rectangle(x: 4.1...7, y: 0...3)
    let floor = HomeAssembler().assemble([a, b]).building.floors[0]
    #expect(abs(floor.area(of: floor.rooms[0]) - 11.9) < 1e-6)
    #expect(abs(floor.area(of: floor.rooms[1]) - 8.7) < 1e-6)
}

@Test func levelsBecomeFloors() {
    let result = HomeAssembler().assemble([
        rectangle(x: 0...4, y: 0...3, base: -1.4), rectangle(x: 0...4, y: 0...3, base: 1.5),
        rectangle(x: 4.1...6, y: 0...3, base: -1.38),
    ])
    #expect(result.issues.isEmpty)
    #expect(result.building.floors.map(\.rooms.count) == [2, 1])
    #expect(abs(result.building.floors[1].elevation - 2.9) < 1e-9)
}

@Test func problemsAreReportedNotHidden() {
    let good = rectangle(x: 0...4, y: 0...3)
    let twice = rectangle(x: 0.1...4.1, y: 0...3)
    #expect(HomeAssembler().assemble([good, twice]).issues == [.overlappingRooms(good.id, twice.id)])

    var oneWall = good
    oneWall.walls = [good.walls[0]]
    oneWall.floor = []
    let result = HomeAssembler().assemble([oneWall])
    #expect(result.issues == [.unusableRoom(oneWall.id)])
    #expect(result.building.isEmpty)
    #expect(HomeAssembler().assemble([]).building.isEmpty)

    var missing = good
    missing.walls.remove(at: 1)
    #expect(HomeAssembler().assemble([missing]).issues == [.openSide(good.id)])

    var odd = good
    odd.openings = [.init(kind: .door, center: [2, 1.5], direction: [1, 0], width: 0.9, bottom: 0, top: 2)]
    #expect(HomeAssembler().assemble([odd]).issues == [.openingDropped(good.id)])
}

@Test func damagedInputNeverCrashes() {
    var random = SystemRandomNumberGenerator()
    for _ in 0..<300 {
        let scans = (0..<Int.random(in: 1...4, using: &random)).map { _ in
            func point() -> PlanPoint { [.random(in: -4...4), .random(in: -4...4)] }
            let corners = (0..<Int.random(in: 0...7, using: &random)).map { _ in point() }
            return ScannedRoom(
                walls: (0..<Int.random(in: 0...7, using: &random)).map { _ in
                    .init(start: point(), end: point(), bottom: 0, top: 2.5)
                },
                openings: [
                    .init(kind: .door, center: point(), direction: [1, 0], width: 0.9, bottom: 0, top: 2)
                ], floor: corners)
        }
        let building = HomeAssembler().assemble(scans).building
        for wall in building.floors.flatMap(\.walls) {
            #expect(wall.thickness.isFinite && wall.start.x.isFinite && wall.end.y.isFinite)
        }
    }
}

@Test func theBetterAlignmentWins() {
    let original = home(.apartment)
    let clean = SimulatedScan().rooms(of: original)
    var shaken = SimulatedScan()
    shaken.drift = 0.15
    let messy = shaken.rooms(of: original)
    let best = HomeAssembler().assemble(clean)
    for versions in [[clean, messy], [messy, clean]] {
        let result = HomeAssembler().assembleBest(of: versions)
        #expect(result.measuredWalls == best.measuredWalls)
        #expect(result.issues == best.issues)
    }
    #expect(HomeAssembler().assembleBest(of: []).building.isEmpty)
}

@Test func aRoomScannedTwiceCountsOnce() {
    let good = rectangle(x: 0...4, y: 0...3)
    let again = rectangle(x: 0.1...3, y: 0.1...3)
    let upstairs = rectangle(x: 0...4, y: 0...3, base: 2.8)
    let neighbour = rectangle(x: 4.1...7, y: 0...3)
    let kept = HomeAssembler.removingRepeats([again, good, upstairs, neighbour]).map(\.id)
    #expect(kept == [good.id, upstairs.id, neighbour.id])
}

@Test func rescanningKeepsRoomNames() {
    let scans = SimulatedScan().rooms(of: home(.studio))
    var old = HomeAssembler().assemble(Array(scans.prefix(1))).building
    old.floors[0].rooms[0].name = "Den"
    old.floors[0].rooms[0].type = .office
    old.floors[0].rooms[0].floorBuildUp = 0.06
    let new = HomeAssembler().assemble(scans).building.adoptingRoomDetails(from: old)
    #expect(new.floors[0].rooms.map(\.name) == ["Den", "Kitchen", "Bathroom"])
    #expect(new.floors[0].rooms[0].type == .office)
    #expect(new.floors[0].rooms[0].floorBuildUp == 0.06)
}

@Test func wallsSeenFromOneSideGetTheDefaultThickness() throws {
    // The bathroom behind the living area's side wall wasn't scanned. The kitchen's open side
    // lies on the same line and must not make that wall thin.
    let scans = Array(SimulatedScan().rooms(of: home(.studio)).prefix(2))
    let floor = HomeAssembler().assemble(scans).building.floors[0]
    let exterior = floor.exteriorSides()
    let walls = floor.walls.filter { $0.kind == .solid && exterior[$0.id] != nil }
    #expect(!walls.isEmpty)
    for wall in walls { #expect(abs(wall.thickness - 0.3) < 0.01, "\(wall.start) to \(wall.end)") }
}

/// A phone often misses the last bit of a wall at a corner that sticks into the room.
@Test(arguments: [0.0, 0.1, 0.17, 0.24])
func anUnseenBitOfWallKeepsCornersSquare(missing: Double) throws {
    let floor = try FloorBuilder().build(
        name: "", rooms: [.init("Room", .living, [[0, 0], [9, 0], [9, 3], [6, 3], [6, 5], [0, 5]])])
    var scans = SimulatedScan().rooms(of: floor)
    for index in scans[0].walls.indices {
        let wall = scans[0].walls[index]
        scans[0].walls[index].start += (wall.end - wall.start).normalized * missing
    }
    let result = HomeAssembler().assemble(scans)
    #expect(result.issues.isEmpty)
    for wall in result.building.floors[0].walls {
        #expect(wall.kind == .solid)
        #expect(min(abs(wall.direction.x), abs(wall.direction.y)) < 1e-6)
    }
    #expect(abs(result.building.area - floor.area(of: floor.rooms[0])) < 0.05)
}
