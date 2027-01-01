import Foundation
import SDCore
import SDSolve
import Testing

@testable import SDDesign

/// Lets #expect check functions that change the floor.
private func result<T>(_ value: T) -> T { value }

private func home(_ demo: DemoHome) -> Floor { demo.makeProject().building.floors[0] }

private func two() throws -> Floor {
    try FloorBuilder().build(
        name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3), .init("B", .bedroom, x: 4...7, y: 0...3)])
}

private func inner(_ floor: Floor) -> Wall {
    let exterior = floor.exteriorSides()
    return floor.walls.first { exterior[$0.id] == nil }!
}

/// Places of all openings in the home.
private func places(_ floor: Floor) -> [Opening.ID: PlanPoint] {
    Dictionary(
        uniqueKeysWithValues: floor.walls.flatMap { wall in
            wall.openings.map { ($0.id, wall.start + wall.direction * $0.center) }
        })
}

@Test func movingAWallResizesBothRooms() throws {
    var floor = try two()
    let wall = inner(floor)
    let total = floor.rooms.map { floor.area(of: $0, .centerline) }.reduce(0, +)
    let towardsB = wall.normal(.positive).x > 0 ? 0.5 : -0.5
    #expect(result(floor.moveWall(wall.id, by: towardsB)))
    #expect(abs(floor.area(of: floor.rooms[0], .centerline) - 13.5) < 1e-6)
    #expect(abs(floor.rooms.map { floor.area(of: $0, .centerline) }.reduce(0, +) - total) < 1e-6)
    #expect(floor.walls.count == 7)
}

@Test func openingsStayWhereTheyAreWhenAWallMoves() throws {
    var floor = home(.apartment)
    let before = places(floor)
    let wall = try #require(floor.walls.first { abs($0.start.x - 7.6) < 1e-6 && abs($0.end.x - 7.6) < 1e-6 })
    let east = wall.normal(.positive).x > 0 ? 0.3 : -0.3
    #expect(!result(floor.moveWall(wall.id, by: -east)), "The front door is in the way")
    #expect(result(floor.moveWall(wall.id, by: east)))
    for (id, place) in places(floor) {
        let moved = place - before[id]!
        #expect(abs(moved.y) < 1e-6, "Only the moved wall's own doors may move, and only with it")
        #expect(abs(moved.x) < 1e-6 || abs(abs(moved.x) - 0.3) < 1e-6)
    }
    for room in floor.rooms { #expect(floor.area(of: room) > 0) }
}

@Test func impossibleEditsChangeNothing() throws {
    var floor = try two()
    let original = floor
    let wall = inner(floor)
    #expect(!result(floor.moveWall(wall.id, by: 10)))
    #expect(!result(floor.moveWall(wall.id, by: -10)))
    #expect(!result(floor.moveWall(wall.id, by: .nan)))
    #expect(!result(floor.moveWall(UUID(), by: 0.1)))
    #expect(!result(floor.moveCorner(at: [0, 0], to: [9, 9])))
    #expect(!result(floor.moveCorner(at: [0.5, 0.5], to: [1, 1])))
    #expect(!result(floor.setCeilingHeight(floor.rooms[0].id, 0.2)))
    #expect(floor == original)
}

@Test func movingACornerTurnsItsWalls() throws {
    var floor = try two()
    #expect(result(floor.moveCorner(at: [0, 0], to: [0.4, -0.2])))
    #expect(floor.walls.count { $0.start == [0.4, -0.2] || $0.end == [0.4, -0.2] } == 2)
    #expect(floor.rooms.allSatisfy { floor.area(of: $0) > 0 })
}

@Test func measurementsGoWhenTheirWallIsMoved() throws {
    var floor = try two()
    for room in floor.rooms {
        let side = floor.sides(of: room).first { abs($0.direction.x) > 0.9 }!
        floor.record(
            .init(target: .side(side.edges[0].wall, side.edges[0].side), distance: side.length + 0.02))
    }
    let wall = inner(floor)
    floor.record(.init(target: .thickness(wall.id), distance: 0.15))
    floor = Calibrator().fit(floor).floor
    #expect(floor.measurements.count == 3 && floor.unfittedWalls != nil)
    let left = try #require(floor.walls.first { abs($0.start.x) < 0.05 && abs($0.end.x) < 0.05 })
    #expect(result(floor.moveWall(left.id, by: 0.3)))
    #expect(floor.measurements.count == 2, "Only room A changed")
    #expect(floor.unfittedWalls == nil)
}

@Test(arguments: DemoHome.allCases)
func everyRoomCanBeDividedAndJoinedAgain(demo: DemoHome) throws {
    let original = home(demo)
    for room in original.rooms where original.area(of: room) > 3 {
        var floor = original
        let before = floor.area(of: room, .centerline)
        let new = try #require(result(floor.divide(room.id, name: "New")), "\(room.name)")
        let a = try #require(floor.rooms.first { $0.id == room.id })
        let b = try #require(floor.rooms.first { $0.id == new })
        #expect(abs(floor.area(of: a, .centerline) + floor.area(of: b, .centerline) - before) < 1e-6)
        #expect(floor.area(of: a) >= floor.area(of: b), "The larger part keeps the name")
        #expect(places(floor).count == places(original).count)
        for (id, place) in places(floor) { #expect((place - places(original)[id]!).length < 1e-9) }

        let shared = try #require(a.boundary.first { edge in b.boundary.contains { $0.wall == edge.wall } })
        #expect(result(floor.joinRooms(across: shared.wall)))
        #expect(floor.rooms.count == original.rooms.count)
        let joined = try #require(floor.rooms.first { $0.id == room.id })
        #expect(abs(floor.area(of: joined, .centerline) - before) < 1e-6)
        #expect(joined.name == room.name)
    }
}

@Test func outsideWallsCannotBeTakenOut() throws {
    var floor = try two()
    let outer = try #require(floor.walls.first { $0.id != inner(floor).id })
    #expect(!result(floor.joinRooms(across: outer.id)))
    #expect(result(floor.joinRooms(across: inner(floor).id)))
    #expect(floor.rooms.map(\.name) == ["A"])
}

@Test func wallsOpenAndClose() throws {
    var floor = home(.apartment)
    let door = try #require(floor.walls.first { !$0.openings.isEmpty && floor.exteriorSides()[$0.id] == nil })
    #expect(result(floor.setOpen(door.id, true)))
    #expect(floor.wall(door.id)?.openings.isEmpty == true)
    #expect(result(floor.setOpen(door.id, false)))
    #expect(floor.wall(door.id)?.thickness == 0.12)
}

@Test func heightsFollowTheHigherRoom() throws {
    var floor = try two()
    #expect(result(floor.setCeilingHeight(floor.rooms[0].id, 3.1)))
    #expect(result(floor.setCeilingHeight(floor.rooms[1].id, 2.5)))
    #expect(floor.wall(inner(floor).id)?.height == 3.1)
    let outer = floor.rooms[1].boundary.map(\.wall).filter { $0 != inner(floor).id }
    #expect(outer.allSatisfy { floor.wall($0)?.height == 2.5 })
}

@Test func openingsFitThemselvesIn() throws {
    var floor = try two()
    let wall = inner(floor)
    let door = try #require(result(floor.add(.door, to: wall.id, at: 0)))
    #expect(floor.opening(door)!.range.lowerBound >= 0.15 - 1e-9, "Clear of the corner")
    let second = try #require(result(floor.add(.door, to: wall.id, at: 0.5)))
    #expect(floor.opening(door)!.range.upperBound <= floor.opening(second)!.range.lowerBound + 1e-9)
    #expect(result(floor.moveOpening(second, to: 100)))
    #expect(abs(floor.opening(second)!.range.upperBound - 2.85) < 1e-9)
    #expect(result(floor.moveOpening(door, to: 1.4)))
    #expect(!result(floor.updateOpening(door) { $0.width = 2.9 }))
    #expect(result(floor.updateOpening(door) { $0.swing = .init(hingeAtStart: false, opensTo: .negative) }))
    #expect(floor.opening(door)?.swing?.opensTo == .negative)
    #expect(result(floor.updateOpening(door) { $0.kind = .passage }))
    #expect(floor.opening(door)?.swing == nil)
    #expect(result(floor.updateOpening(door) { $0.height = 9 }))
    #expect(floor.opening(door)?.height == 2.7)
    floor.removeOpening(door)
    #expect(floor.opening(door) == nil && floor.opening(second) != nil)
}

@Test func randomEditsNeverBreakAFloor() {
    var random = SeededGenerator(seed: 7)
    for demo in DemoHome.allCases {
        for _ in 0..<40 {
            var floor = home(demo)
            for _ in 0..<15 {
                let wall = floor.walls.randomElement(using: &random)!
                switch Int.random(in: 0..<7, using: &random) {
                case 0: floor.moveWall(wall.id, by: .random(in: -1...1, using: &random))
                case 1:
                    let step: PlanPoint = [
                        .random(in: -0.6...0.6, using: &random), .random(in: -0.6...0.6, using: &random),
                    ]
                    floor.moveCorner(at: wall.start, to: wall.start + step)
                case 2: _ = floor.divide(floor.rooms.randomElement(using: &random)!.id, name: "New")
                case 3: if floor.rooms.count > 2 { floor.joinRooms(across: wall.id) }
                case 4: _ = floor.add(.window, to: wall.id, at: .random(in: 0...wall.length, using: &random))
                case 5:
                    if let side = floor.sides(of: floor.rooms[0]).first {
                        floor.record(
                            .init(
                                target: .side(side.edges[0].wall, side.edges[0].side),
                                distance: side.length * .random(in: 0.98...1.02, using: &random)))
                        floor = Calibrator().fit(floor).floor
                    }
                default: floor.replaceWallPositions(with: Straightener.squareUp(floor))
                }
                #expect(floor.walls.allSatisfy { $0.length > 0.05 && $0.thickness >= 0 })
                for room in floor.rooms {
                    #expect(floor.area(of: room, .centerline) > 0.2)
                    #expect(room.boundary.allSatisfy { floor.wall($0.wall) != nil })
                }
            }
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
