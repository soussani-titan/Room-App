import Foundation
import Testing

@testable import SDCore

private func close(_ a: Double, _ b: Double, _ tolerance: Double = 1e-9) -> Bool { abs(a - b) < tolerance }

@Test func twoRoomsShareOneWallAndLoseItsThickness() throws {
    var builder = FloorBuilder()
    builder.exteriorThickness = 0.3
    builder.interiorThickness = 0.1
    let floor = try builder.build(
        name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3), .init("B", .bedroom, x: 4...6, y: 0...3)])
    #expect(floor.walls.count == 7)
    #expect(floor.exteriorSides().count == 6)
    // 4 m minus half of each wall: 0.15 + 0.05. Depth loses 0.15 twice.
    #expect(close(floor.area(of: floor.rooms[0]), 3.8 * 2.7))
    #expect(close(floor.area(of: floor.rooms[1]), 1.8 * 2.7))
    #expect(close(floor.area(of: floor.rooms[0], .centerline), 12))
}

@Test func windingDoesNotMatter() throws {
    let corners: [PlanPoint] = [[0, 0], [4, 0], [4, 3], [0, 3]]
    let a = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, corners)])
    let b = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, corners.reversed())])
    #expect(close(a.area(of: a.rooms[0]), b.area(of: b.rooms[0])))
    #expect(close(a.area(of: a.rooms[0]), 3.7 * 2.7))
}

@Test func finishBuildUpShrinksTheRoomOnlyWhenFinished() throws {
    var floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .kitchen, x: 0...4, y: 0...3)])
    let side = floor.rooms[0].boundary[0].side
    floor.walls[0].buildUp = [side: 0.02]
    #expect(close(floor.area(of: floor.rooms[0], .raw), 3.7 * 2.7))
    #expect(close(floor.area(of: floor.rooms[0], .finished), 3.7 * 2.68))
}

@Test func movingAWallReshapesTheRoom() throws {
    var floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3)])
    let index = try #require(floor.walls.firstIndex { $0.start.x == 4 && $0.end.x == 4 })
    floor.walls[index].start.x = 5
    floor.walls[index].end.x = 5
    #expect(close(floor.area(of: floor.rooms[0]), 4.7 * 2.7))
}

@Test func longWallsSplitAtJunctions() throws {
    let floor = try FloorBuilder().build(
        name: "F",
        rooms: [
            .init("Long", .living, x: 0...6, y: 0...3), .init("A", .bedroom, x: 0...2, y: 3...5),
            .init("B", .bedroom, x: 2...6, y: 3...5),
        ])
    #expect(floor.rooms[0].boundary.count == 5)
    #expect(floor.outline(of: floor.rooms[0]).count == 4, "Collinear walls of equal thickness add no corner")
}

@Test func openingsMustFitAndNotOverlap() throws {
    var floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3)])
    try floor.addOpening(.door, at: [2, 0], width: 1, height: 2)
    #expect(throws: FloorBuilder.BuildError.openingDoesNotFit([2.5, 0])) {
        try floor.addOpening(.window, at: [2.5, 0], width: 1, height: 1, sill: 1)
    }
    #expect(throws: FloorBuilder.BuildError.openingDoesNotFit([0.2, 0])) {
        try floor.addOpening(.window, at: [0.2, 0], width: 1, height: 1)
    }
    #expect(throws: FloorBuilder.BuildError.noWallAt([2, 1])) {
        try floor.addOpening(.door, at: [2, 1], width: 1, height: 2)
    }
}

@Test(arguments: DemoHome.allCases)
func demoHomesAreSound(home: DemoHome) throws {
    let building = try home.makeBuilding()
    for floor in building.floors {
        #expect(Set(floor.walls.map(\.id)).count == floor.walls.count)
        for room in floor.rooms {
            let inner = floor.outline(of: room)
            #expect(inner.count >= 4)
            #expect(floor.area(of: room) > 1)
            #expect(floor.area(of: room) < floor.area(of: room, .centerline))
            // Every outline vertex really is inside the centre-line shape.
            let outer = floor.outline(of: room, .centerline)
            let onEdge = { (point: PlanPoint) in
                outer.indices.contains {
                    PlanGeometry.distance(from: point, toSegment: outer[$0], outer[($0 + 1) % outer.count])
                        < 1e-6
                }
            }
            #expect(inner.allSatisfy { PlanGeometry.contains(outer, $0) || onEdge($0) })
        }
    }
    if home == .apartment { #expect((50...65).contains(building.area), "\(building.area)") }
}

@Test func triangulationCoversConcaveShapes() {
    let shapes: [[PlanPoint]] = [
        [[0, 0], [4, 0], [4, 2], [2, 2], [2, 5], [0, 5]],
        [[0, 0], [1, 0], [2, 0], [2, 1], [0, 1]],
        [[0, 0], [3, 0], [3, 3], [2, 3], [2, 1], [1, 1], [1, 3], [0, 3]],
    ]
    for shape in shapes + shapes.map({ $0.reversed() }) {
        let indices = PlanGeometry.triangulate(shape)
        var total = 0.0
        for start in stride(from: 0, to: indices.count, by: 3) {
            let area = PlanGeometry.signedArea(indices[start..<start + 3].map { shape[$0] })
            #expect(area > 0)
            total += area
        }
        #expect(close(total, abs(PlanGeometry.signedArea(shape))))
    }
}

@Test func editsApplyAndCount() throws {
    var project = DemoHome.studio.makeProject()
    let room = project.building.floors[0].rooms[0].id
    project.apply(.renameRoom(room, "Lounge"), at: Date(timeIntervalSince1970: 5))
    project.apply(.setRoomType(room, .office), at: Date(timeIntervalSince1970: 6))
    project.apply(.renameRoom(UUID(), "Nobody"), at: Date(timeIntervalSince1970: 7))
    #expect(project.building.floors[0].rooms[0].name == "Lounge")
    #expect(project.building.floors[0].rooms[0].type == .office)
    #expect(project.revision == 3)
    #expect(project.modifiedAt == Date(timeIntervalSince1970: 7))
    let data = try JSONEncoder().encode(project)
    #expect(try JSONDecoder().decode(Project.self, from: data) == project)
}
