import Foundation
import SDCore
import Testing

@testable import SDSolve

private func scan(_ floors: [Floor], drift: Double = 0, seed: UInt64 = 1) -> [ScannedRoom] {
    var scan = SimulatedScan()
    scan.drift = drift
    scan.noise = drift / 2
    scan.turn = drift / 5
    scan.seed = seed
    return floors.flatMap { scan.rooms(of: $0) }
}

/// How often floors are the same apart from the one room.
private func others(_ building: Building, than id: Room.ID) -> [Room.ID: Double] {
    var areas: [Room.ID: Double] = [:]
    for floor in building.floors {
        for room in floor.rooms where room.id != id { areas[room.id] = floor.area(of: room) }
    }
    return areas
}

@Test(arguments: DemoHome.allCases, 1...60)
func roomsScannedAgainKeepEveryEdit(demo: DemoHome, seed: Int) throws {
    let original = demo.makeProject().building
    let first = scan(original.floors, drift: 0.02, seed: UInt64(seed))
    let home = HomeAssembler().assemble(first).building
    let second = scan(original.floors, drift: 0.02, seed: UInt64(seed + 1000))
    for again in second {
        var edited = home
        let floor = try #require(edited.floors.firstIndex { $0.rooms.contains { $0.id == again.id } })
        let index = try #require(edited.floors[floor].rooms.firstIndex { $0.id == again.id })
        edited.floors[floor].rooms[index].name = "My Room"
        edited.floors[floor].rooms[index].type = .office
        let result = HomeUpdater().add([again], to: edited, known: first)
        let name = try #require(original.floors.flatMap(\.rooms).first { $0.id == again.id }?.name)
        #expect(
            !result.issues.contains {
                if case .roomDoesNotFit = $0 { true } else if case .roomInTheWay = $0 { true } else { false }
            }, "\(name): \(result.issues)")
        let room = try #require(result.building.floors[floor].rooms.first { $0.id == again.id })
        #expect(room.name == "My Room")
        #expect(room.type == .office)
        #expect(result.building.floors[floor].rooms.map(\.id) == edited.floors[floor].rooms.map(\.id))
        for (id, area) in others(edited, than: again.id) {
            let now = try #require(others(result.building, than: again.id)[id])
            #expect(abs(now - area) < 0.02 * area + 0.02, "\(name) changed another room")
        }
        let truth = try #require(
            original.floors[floor].rooms.first { $0.id == again.id }.map {
                original.floors[floor].area(of: $0)
            })
        #expect(abs(result.building.floors[floor].area(of: room) - truth) < 0.05 * truth + 0.1, "\(name)")
    }
}

@Test func measurementsAndLayersMoveToTheNewWalls() throws {
    let original = DemoHome.apartment.makeProject().building
    let first = scan(original.floors, drift: 0.02)
    var home = HomeAssembler().assemble(first).building
    let bedroom = home.floors[0].rooms[2]
    let sides = home.floors[0].sides(of: bedroom)
    for side in sides.prefix(2) {
        home.floors[0].record(
            TapeMeasure(
                target: .side(side.edges[0].wall, side.edges[0].side),
                distance: (side.length * 100).rounded() / 100 + 0.03))
    }
    let kitchen = home.floors[0].sides(of: home.floors[0].rooms[1])[0]
    home.floors[0].record(
        TapeMeasure(target: .side(kitchen.edges[0].wall, kitchen.edges[0].side), distance: 2.9))
    for edge in bedroom.boundary {
        let index = try #require(home.floors[0].walls.firstIndex { $0.id == edge.wall })
        home.floors[0].walls[index].buildUp[edge.side] = 0.02
    }
    home.floors[0] = Calibrator().fit(home.floors[0]).floor

    let again = scan(original.floors, drift: 0.02, seed: 7).first { $0.id == bedroom.id }!
    let result = HomeUpdater().add([again], to: home, known: first)
    let floor = result.building.floors[0]
    #expect(result.issues.isEmpty)
    #expect(floor.measurements.count == 3)
    for measurement in floor.measurements {
        #expect(abs(try #require(floor.distance(of: measurement.target)) - measurement.distance) < 0.003)
    }
    let room = try #require(floor.rooms.first { $0.id == bedroom.id })
    #expect(room.boundary.allSatisfy { floor.wall($0.wall)?.buildUp[$0.side] == 0.02 })
}

@Test func laterRoomsJoinAnEditedHome() throws {
    let original = DemoHome.house.makeProject().building
    let all = scan(original.floors, drift: 0.01)
    // First only the living room and the kitchen.
    var home = HomeAssembler().assemble(Array(all.prefix(2))).building
    home.floors[0].rooms[0].name = "Den"
    let living = home.floors[0].rooms[0].id
    let result = HomeUpdater().add(Array(all.dropFirst(2)), to: home, known: Array(all.prefix(2)))
    #expect(result.issues.isEmpty)
    let building = result.building
    #expect(building.floors.map(\.name) == ["Ground Floor", "Floor 1"])
    #expect(abs(building.floors[1].elevation - 3) < 0.05)
    #expect(building.floors.map(\.rooms.count) == original.floors.map(\.rooms.count))
    #expect(building.floors[0].rooms.first { $0.id == living }?.name == "Den")
    #expect(abs(building.area - original.area) < 0.03 * original.area)
    for (floor, expected) in zip(building.floors, original.floors) {
        #expect(floor.walls.flatMap(\.openings).count == expected.walls.flatMap(\.openings).count)
        #expect(floor.exteriorSides().count == expected.exteriorSides().count)
    }
}

@Test func aRoomOnTopOfAnotherIsLeftOut() throws {
    let original = DemoHome.apartment.makeProject().building
    let scans = scan(original.floors)
    let home = HomeAssembler().assemble(scans).building
    var copy = scans[0]
    copy.id = UUID()
    let result = HomeUpdater().add([copy], to: home, known: scans)
    #expect(result.issues == [.roomInTheWay(copy.id, scans[0].id)])
    #expect(result.building == home)
}
