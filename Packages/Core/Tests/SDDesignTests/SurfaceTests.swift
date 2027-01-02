import Foundation
import SDCatalog
import SDCore
import SDExport
import SDParametric
import SDSolve
import Testing

@testable import SDDesign

private let paint = Covering(.paint, 0xff0000)
private let tiles = Covering(.tiles, 0xffffff, pieces: .init(0.2, 0.1, joint: 0.002))

private func makeProject() throws -> Project {
    let floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .bathroom, x: 0...4, y: 0...3)])
    var project = Project(name: "P")
    project.apply(.replaceBuilding(Building(floors: [floor])), at: .now)
    return project
}

@Test func wallsAreCoveredTogetherOrOneByOne() throws {
    let project = try makeProject()
    let room = project.building.floors[0].rooms[0]
    var surfaces = RoomSurfaces(id: room.id)
    let one = SurfaceChoice.wall([room.boundary[0]])
    surfaces.cover(.allWalls, with: paint)
    #expect(surfaces.covering(one) == paint && !surfaces.hasOwnCovering(one))
    surfaces.divide(one, at: 1.2)
    #expect(surfaces.dividedHeight(one) == 1.2 && surfaces.covering(one, below: true) == paint)
    surfaces.cover(one, with: tiles, below: true)
    surfaces.cover(.allWalls, with: nil)
    // The one that was changed on its own keeps what it has.
    #expect(surfaces.covering(one) == paint && surfaces.covering(one, below: true) == tiles)
    #expect(surfaces.covering(of: room.boundary[1]).isPlain)
    surfaces.divide(one, at: nil)
    #expect(surfaces.dividedHeight(one) == nil)
    surfaces.set(nil, of: [room.boundary[0]])
    #expect(surfaces.isPlain)
}

@Test func aTapFindsTheSurface() throws {
    let project = try makeProject()
    let building = project.building
    let room = building.floors[0].rooms[0]
    let parts = HomeScene.parts(for: building).filter { $0.role != .ceiling }
    func look(_ direction: SIMD3<Double>) -> RoomSurface? {
        HomeScene.surface(along: Ray(origin: [2, 1.5, 1.5], direction: direction), parts, in: building)
    }
    #expect(look([0, -1, 0]) == RoomSurface(room: room.id, place: .floor))
    #expect(look([0, 1, 0]) == nil)
    var found: Set<RoomSurface> = []
    for direction in [[1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1]] as [SIMD3<Double>] {
        found.formUnion([look(direction)].compactMap(\.self))
    }
    #expect(found == Set(room.boundary.map { RoomSurface(room: room.id, place: .wall($0)) }))
    // From outside there is no room on that side.
    let outside = Ray(origin: [2, 1.5, -5], direction: [0, 0, 1])
    #expect(HomeScene.surface(along: outside, parts, in: building) == nil)
    for surface in found {
        #expect(!HomeOverlay.frame(surface.place, of: room, in: building.floors[0]).isEmpty)
    }
}

@Test func coveringsStayWhenARoomIsDivided() throws {
    var project = try makeProject()
    let old = project.building
    let room = old.floors[0].rooms[0]
    var surfaces = RoomSurfaces(id: room.id, walls: WallCovering(paint), floor: tiles)
    surfaces.set(WallCovering(tiles), of: [room.boundary[0]])
    project.apply(.setSurfaces(room.id, surfaces), at: .now)
    #expect(project.surfacesFollowing(old).isEmpty)

    var floor = old.floors[0]
    let id = room.boundary[0].wall
    let cut = floor.splitWall(id, at: 1.5)
    let second = try #require(cut)
    project.apply(.replaceFloor(floor), at: .now)
    for edit in project.surfacesFollowing(old) { project.apply(edit, at: .now) }
    let after = project.surfaces(of: room.id)
    #expect(after.covering(of: .init(wall: second, side: room.boundary[0].side)).upper == tiles)
    #expect(after.covering(of: room.boundary[1]).upper == paint)

    // The same space as two rooms.
    let halves = try FloorBuilder().build(
        name: "F",
        rooms: [.init("A", .bathroom, x: 0...2, y: 0...3), .init("B", .bathroom, x: 2...4, y: 0...3)])
    var divided = old.floors[0]
    divided.walls = halves.walls
    divided.rooms = halves.rooms
    project.apply(.replaceFloor(divided), at: .now)
    for edit in project.surfacesFollowing(old) { project.apply(edit, at: .now) }
    for room in halves.rooms {
        let own = project.surfaces(of: room.id)
        #expect(own.floor == tiles && own.walls.upper == paint)
        #expect(own.accents.count == 1)
    }
}

@Test func theListSaysHowMuchToOrder() throws {
    var project = try makeProject()
    let room = project.building.floors[0].rooms[0]
    let metro = try #require(Coverings.item("tiles-White Metro", for: .wall)).covering
    project.apply(
        .setSurfaces(
            room.id,
            RoomSurfaces(id: room.id, walls: WallCovering(paint, lower: metro, height: 1), floor: tiles)),
        at: .now)
    let table = Schedules.finishes(project)
    let rows = try #require(table.sections.first?.rows)
    #expect(rows.count == 3)
    let floor = project.building.floors[0]
    let around = floor.sides(of: room, .finished).reduce(0) { $0 + $1.length }
    let all = Schedules.wallArea(of: room, in: floor, .finished)
    func area(_ row: [Table.Cell], _ column: Int) -> Double {
        if case .area(let area) = row[column] { area } else { 0 }
    }
    let tiled = try #require(rows.first { $0[1] == .text("White Metro") })
    let painted = try #require(rows.first { $0[1] == .text("Paint #FF0000") })
    #expect(abs(area(tiled, 4) - around) < 1e-6 && abs(area(tiled, 5) - around * 1.1) < 1e-6)
    #expect(abs(area(tiled, 4) + area(painted, 4) - all) < 1e-6)
    #expect(painted[5] == .none)
}

@Test func theDraftUndoesAndSaves() throws {
    var project = try makeProject()
    let room = project.building.floors[0].rooms[0].id
    var draft = SurfacesDraft(project)
    draft.edit(room) { $0.cover(.floor, with: tiles) }
    for shade in [0x100000, 0x200000, 0x300000] as [UInt32] {
        draft.edit(room, about: "walls") { $0.cover(.allWalls, with: Covering(.paint, shade)) }
    }
    #expect(draft.surfaces(of: room).walls.upper?.tint == Tint(0x300000))
    draft.undo()
    #expect(draft.surfaces(of: room).walls.isPlain && draft.surfaces(of: room).floor == tiles)
    #expect(draft.edits.count == 1)
    for edit in draft.edits { project.apply(edit, at: .now) }
    #expect(project.surfaces(of: room).floor == tiles)
    var again = SurfacesDraft(project)
    #expect(again.edits.isEmpty)
    again.edit(room) { $0.cover(.floor, with: nil) }
    for edit in again.edits { project.apply(edit, at: .now) }
    #expect(project.surfaces.isEmpty)
}
