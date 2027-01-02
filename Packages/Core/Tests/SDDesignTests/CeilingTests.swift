import Foundation
import SDCatalog
import SDCore
import SDPlan2D
import Testing

@testable import SDDesign
@testable import SDExport
@testable import SDParametric

private let paint = Covering(.paint, 0xff0000)

private func makeProject(_ outline: [PlanPoint]) throws -> (Project, Floor, Room) {
    let floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, outline)])
    var project = Project(name: "P")
    project.apply(.replaceBuilding(Building(floors: [floor])), at: .now)
    return (project, project.building.floors[0], project.building.floors[0].rooms[0])
}

private let square: [PlanPoint] = [[0, 0], [5, 0], [5, 4], [0, 4]]
private let corner: [PlanPoint] = [[0, 0], [6, 0], [6, 3], [3, 3], [3, 5], [0, 5]]

@Test func aBorderGoesAroundTheRoom() throws {
    let (_, floor, room) = try makeProject(square)
    let shape = try #require(floor.shape(of: LoweredCeiling(.border, drop: 0.2, width: 0.5), in: room))
    let inside = floor.area(of: room, .finished)
    let sides = floor.sides(of: room, .finished).map(\.length)
    let around = sides.reduce(0, +)
    #expect(abs(shape.edgeLength - (around - 4)) < 1e-6)
    #expect(abs(shape.area - (around * 0.5 - 1)) < 1e-6)
    #expect(abs(shape.low - (room.finishedHeight - 0.2)) < 1e-9)
    #expect(shape.isLow(at: [0.3, 2]) && !shape.isLow(at: [2.5, 2]) && !shape.isLow(at: [-1, 2]))

    let panel = try #require(floor.shape(of: LoweredCeiling(.panel, width: 0.5), in: room))
    #expect(abs(panel.area + shape.area - inside) < 1e-6)
    #expect(!panel.isLow(at: [0.3, 2]) && panel.isLow(at: [2.5, 2]))
}

@Test func aBorderFollowsOnlyTheChosenWalls() throws {
    let (_, floor, room) = try makeProject(corner)
    for side in floor.sides(of: room, .finished) {
        let ceiling = LoweredCeiling(.border, width: 0.4, edges: [side.edges[0]])
        let shape = try #require(floor.shape(of: ceiling, in: room))
        #expect(shape.steps.count == 1)
        let middle = (side.start + side.end) / 2
        #expect(shape.isLow(at: middle + side.inward * 0.35) && !shape.isLow(at: middle + side.inward * 0.45))
    }
    #expect(floor.shape(of: LoweredCeiling(.border, edges: []), in: room) == nil)
}

@Test(arguments: DemoHome.allCases) func edgesRunAlongTheWalls(home: DemoHome) throws {
    // Some straight sides of these rooms have a thick wall and a thin one.
    for floor in home.makeProject().building.floors {
        for room in floor.rooms where !room.type.isOutdoor {
            let shape = try #require(floor.shape(of: LoweredCeiling(.border, width: 0.3), in: room))
            let sides = floor.sides(of: room, .finished)
            #expect(shape.steps.count == sides.count)
            for (step, side) in zip(shape.steps, sides) {
                #expect(abs((step.to - step.from).normalized.cross(side.direction)) < 1e-9)
            }
            let corners = floor.outline(of: room, .finished)
            for corner in corners {
                #expect(!PlanGeometry.contains(shape.inner, corner))
                let middle = PlanGeometry.labelPoint(in: corners)
                #expect(PlanGeometry.contains(shape.outline, corner + (middle - corner) * 0.001))
            }
        }
    }
}

@Test(arguments: [square, corner], LoweredCeiling.Form.allCases)
func tooWideGetsAsWideAsPossible(outline: [PlanPoint], form: LoweredCeiling.Form) throws {
    let (_, floor, room) = try makeProject(outline)
    let shape = try #require(floor.shape(of: LoweredCeiling(form, width: 3), in: room))
    // The walls of the narrow part meet in the middle.
    let narrow = floor.sides(of: room, .finished).map(\.length).min() ?? 0
    #expect(shape.width < 2.05 && shape.width > narrow / 2 - 0.3)
    #expect(shape.area > 0)
}

@Test(arguments: [square, corner], LoweredCeiling.Form.allCases)
func boardsLookDownAndIntoTheRoom(outline: [PlanPoint], form: LoweredCeiling.Form) throws {
    let (project, floor, room) = try makeProject(outline)
    let lowered = LoweredCeiling(form, drop: 0.3, width: 0.5)
    let surfaces = [RoomSurfaces(id: room.id, ceiling: paint, lowered: lowered)]
    let shape = try #require(floor.shape(of: lowered, in: room))
    let parts = HomeScene.parts(for: project.building, surfaces: surfaces)
    let boards = try #require(parts.first { $0.id == "ceiling-\(room.id)-low" })
    #expect(boards.covering == paint)
    /// Square metres that face one way.
    func area(_ mesh: MeshData, _ counts: (SIMD3<Float>) -> Bool) -> Double {
        stride(from: 0, to: mesh.indices.count, by: 3).reduce(0) { sum, start in
            let corners = (0..<3).map { Int(mesh.indices[start + $0]) }
            let p = corners.map { SIMD3<Double>(mesh.positions[$0]) }
            let way = cross(p[1] - p[0], p[2] - p[0])
            let normal = mesh.normals[corners[0]]
            // Triangles are wound the way their normals point.
            #expect((way * SIMD3<Double>(normal)).sum() > 0)
            return counts(normal) ? sum + (way * way).sum().squareRoot() / 2 : sum
        }
    }
    #expect(abs(area(boards.mesh) { $0.y < -0.9 } - shape.area) < 1e-4)
    #expect(abs(area(boards.mesh) { abs($0.y) < 0.1 } - shape.edgeLength * 0.2) < 1e-4)
    let strip = try #require(parts.first { $0.id == "ceiling-\(room.id)-strip" })
    // A little behind the edge, so around corners it is a little longer or shorter.
    #expect(abs(area(strip.mesh) { _ in true } - shape.edgeLength * 0.1) < 0.04)
    let shine = try #require(parts.first { $0.id == "ceiling-\(room.id)-shine" })
    #expect(area(shine.mesh) { $0.y < -0.9 } > shape.edgeLength * 0.2)
    // It stays on the high part.
    for start in stride(from: 0, to: shine.mesh.indices.count, by: 3) {
        let corners = (0..<3).map { shine.mesh.positions[Int(shine.mesh.indices[start + $0])] }
        let middle = (corners[0] + corners[1] + corners[2]) / 3
        #expect(!shape.isLow(at: [Double(middle.x), Double(middle.z)]))
    }
}

@Test func lampsFollowTheCeiling() throws {
    var (project, floor, room) = try makeProject(square)
    let light = try #require(Catalog.item("ceiling-light"))
    let placed = ItemSpots(floor, []).place(light, in: room)
    project.apply(.changeItems([placed], removed: []), at: .now)
    func top() -> Double { project.items[0].heights.upperBound }
    #expect(abs(top() - room.finishedHeight) < 1e-9)

    func lower(_ ceiling: LoweredCeiling?) {
        let old = project
        project.apply(.setSurfaces(room.id, RoomSurfaces(id: room.id, lowered: ceiling)), at: .now)
        if let follow = project.lampsFollowing(old) { project.apply(follow, at: .now) }
    }
    lower(LoweredCeiling(.panel, drop: 0.2, width: 0.5))
    #expect(abs(top() - (room.finishedHeight - 0.2)) < 1e-9)
    lower(LoweredCeiling(.panel, drop: 0.3, width: 0.5))
    #expect(abs(top() - (room.finishedHeight - 0.3)) < 1e-9)
    // A border leaves the middle high.
    lower(LoweredCeiling(.border, drop: 0.3, width: 0.5))
    #expect(abs(top() - room.finishedHeight) < 1e-9)

    let old = project
    var moved = project.items[0]
    moved.position = [0.3, 2]
    project.apply(.changeItems([moved], removed: []), at: .now)
    project.apply(try #require(project.lampsFollowing(old)), at: .now)
    #expect(abs(top() - (room.finishedHeight - 0.3)) < 1e-9)
    lower(nil)
    #expect(abs(top() - room.finishedHeight) < 1e-9)
    // One that hangs lower on purpose stays.
    moved = project.items[0]
    moved.elevation = 1
    project.apply(.changeItems([moved], removed: []), at: .now)
    lower(LoweredCeiling(.panel, drop: 0.2, width: 0.2))
    #expect(project.items[0].elevation == 1)
}

@Test func tallFurnitureIsCheckedAgainstTheLowerPart() throws {
    var (project, floor, room) = try makeProject(square)
    let wardrobe = try #require(Catalog.items.first { $0.id.hasPrefix("wardrobe") })
    var item = wardrobe.placed(on: floor.id, at: [2.5, 0.6])
    item.size.y = room.finishedHeight - 0.1
    project.apply(.changeItems([item], removed: []), at: .now)
    func excess() -> Double? { DesignChecker.findings(in: project).first { $0.kind == .height }?.value }
    #expect(excess() == nil)
    let ceiling = LoweredCeiling(.border, drop: 0.2, width: 0.5)
    project.apply(.setSurfaces(room.id, RoomSurfaces(id: room.id, lowered: ceiling)), at: .now)
    #expect(abs(try #require(excess()) - 0.1) < 1e-9)
    item.position = [2.5, 2]
    project.apply(.changeItems([item], removed: []), at: .now)
    #expect(excess() == nil)
}

@Test func stripsLightTheRoom() throws {
    let (project, _, room) = try makeProject(square)
    func surfaces(_ strip: LoweredCeiling.Strip?) -> [RoomSurfaces] {
        [RoomSurfaces(id: room.id, lowered: LoweredCeiling(strip: strip))]
    }
    let sky = Sky(SunPosition(at: .init(timeIntervalSince1970: 0), latitude: 52, longitude: 13))
    func level(_ strip: LoweredCeiling.Strip?) -> Double {
        let light = HomeLight(project.building, [], surfaces(strip))
        // Without other lamps, a strip takes the place of the bare bulb.
        #expect(light.lamps.count == (strip == nil ? 1 : 0))
        return light.levels(sky, north: 0, lampsOn: true).lamps[room.id] ?? 0
    }
    // 14 m of strip: as an electrician would expect, a bright room.
    #expect((100...400).contains(level(.warm)))
    #expect(level(nil) > 20)
}

@Test func amountsOfALoweredCeiling() throws {
    var (project, floor, room) = try makeProject(square)
    let lowered = LoweredCeiling(.border, drop: 0.2, width: 0.5)
    project.apply(.setSurfaces(room.id, RoomSurfaces(id: room.id, lowered: lowered)), at: .now)
    #expect(Schedules.finishes(project).isEmpty)
    let table = Schedules.ceilings(project)
    let shape = try #require(floor.shape(of: lowered, in: room))
    #expect(table.sections[0].rows[0][6] == .length(shape.edgeLength))
    #expect(ExportPlan.isAvailable(.finishes, for: project))

    let all = RoomSurfaces(id: room.id, ceiling: paint, lowered: lowered)
    let rows = Schedules.finishes(of: room, in: floor, all)
    guard rows.count == 1, case .area(let area) = rows[0][4] else {
        Issue.record("\(rows)")
        return
    }
    // All of the ceiling, and the edge below the slot for the light.
    #expect(abs(area - floor.area(of: room, .finished) - shape.edgeLength * 0.1) < 1e-6)
    var wood = all
    wood.lowered?.covering = Covering(.wood, 0x886644)
    #expect(Schedules.finishes(of: room, in: floor, wood).count == 2)
}

@Test func drawingsShowTheLoweredPart() throws {
    let (_, floor, room) = try makeProject(corner)
    let shape = try #require(floor.shape(of: LoweredCeiling(.border, width: 0.5), in: room))
    var options = FloorPlan.Options(scale: 60)
    options.lowered = [shape]
    #expect(FloorPlan.drawing(of: floor, options).items.count { $0.layer == .ceilings } == 6)
    var wall = WallElevation.Options(scale: 60, finished: true)
    wall.lowered = shape
    let drawing = try #require(WallElevation.drawing(of: room.boundary[0], in: floor, wall))
    #expect(drawing.items.count { $0.layer == .ceilings } == 1)
}

@Test func aLoweredCeilingIsSaved() throws {
    let surfaces = RoomSurfaces(id: UUID(), lowered: LoweredCeiling(.panel, strip: .neutral))
    #expect(!surfaces.isPlain)
    let data = try JSONEncoder().encode(surfaces)
    #expect(try JSONDecoder().decode(RoomSurfaces.self, from: data) == surfaces)
}

/// Set CEILINGS to a folder to look at lowered ceilings.
@Test(.enabled(if: ProcessInfo.processInfo.environment["CEILINGS"] != nil))
func saveCeilings() throws {
    let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["CEILINGS"]))
    var project = DemoHome.apartment.makeFurnishedProject()
    let floor = project.building.floors[0]
    for (room, ceiling) in zip(
        floor.rooms,
        [
            LoweredCeiling(.border, drop: 0.2, width: 0.6), LoweredCeiling(.panel, drop: 0.15, width: 0.4),
            LoweredCeiling(
                .border, drop: 0.25, width: 0.7, edges: [floor.rooms[2].boundary[2]],
                covering: Coverings.items(.slats, for: .ceiling).first?.covering),
            LoweredCeiling(.border, drop: 0.2, width: 0.3),
        ])
    {
        let old = project
        var surfaces = project.surfaces(of: room.id)
        surfaces.lowered = ceiling
        project.apply(.setSurfaces(room.id, surfaces), at: .now)
        if let follow = project.lampsFollowing(old) { project.apply(follow, at: .now) }
    }
    var selection = ExportModel.Selection()
    selection.includesCeilings = true
    try GLBWriter.data(ExportModel(project, selection)).write(to: folder.appending(path: "ceilings.glb"))
    let plan = ExportPlan(.builder)
    let imprint = DocumentLayout.Imprint(date: "1 May 2026", version: "1.0")
    for (index, page) in DocumentLayout.pages(of: project, plan, imprint).enumerated() {
        try Data(SVGWriter.svg(page.drawing, scale: 1, frame: (.zero, page.size)).utf8)
            .write(to: folder.appending(path: "page-\(index + 1).svg"))
    }
}
