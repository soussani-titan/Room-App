import Foundation
import SDCore
import SDDesign
import Testing

@testable import SDPlan2D

private func home(_ demo: DemoHome) -> Floor { demo.makeProject().building.floors[0] }

private func texts(_ drawing: Drawing) -> [Drawing.Text] {
    drawing.items.compactMap { if case .text(let text) = $0.shape { text } else { nil } }
}

private func area(_ polygons: [[PlanPoint]]) -> Double {
    polygons.reduce(0) { $0 + abs(PlanGeometry.signedArea($1)) }
}

/// Compares with a stored file. Run with UPDATE_SNAPSHOTS=1 to accept a new look.
private func expectSnapshot(_ text: String, _ name: String) throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Snapshots/\(name)")
    if ProcessInfo.processInfo.environment["UPDATE_SNAPSHOTS"] != nil {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
    let stored = try String(contentsOf: file, encoding: .utf8)
    #expect(text == stored, "\(name) looks different")
}

@Test(arguments: DemoHome.allCases)
func plansMatchTheirSnapshots(demo: DemoHome) throws {
    let drawing = FloorPlan.drawing(of: home(demo), .init(scale: 60))
    try expectSnapshot(SVGWriter.svg(drawing, scale: 60), "\(demo.rawValue).svg")
}

@Test func aBusyPlanMatchesItsSnapshot() throws {
    var floor = home(.apartment)
    for room in floor.rooms { floor.setWallBuildUp(room.id, room.type == .bathroom ? 0.04 : 0.02) }
    let side = floor.sides(of: floor.rooms[0])[0]
    floor.record(
        .init(target: .side(side.edges[0].wall, side.edges[0].side), distance: side.length))
    try expectSnapshot(
        SVGWriter.svg(FloorPlan.drawing(of: floor, .init(scale: 60, units: .imperial)), scale: 60),
        "apartment-measured.svg")
    try expectSnapshot(
        SVGWriter.svg(FloorPlan.drawing(of: floor, .init(scale: 60, finished: true)), scale: 60),
        "apartment-finished.svg")
}

@Test func aFurnishedPlanMatchesItsSnapshot() throws {
    let project = DemoHome.apartment.makeFurnishedProject()
    var options = FloorPlan.Options(scale: 60)
    options.items = project.items
    let drawing = FloorPlan.drawing(of: project.building.floors[0], options)
    try expectSnapshot(SVGWriter.svg(drawing, scale: 60), "apartment-furnished.svg")
}

@Test func wallsCoverTheirAreaMinusOpenings() {
    for demo in DemoHome.allCases {
        let floor = home(demo)
        let footprints = WallFootprint.all(in: floor)
        for wall in floor.walls where wall.kind == .solid {
            let footprint = footprints[wall.id]!
            let pieces = FloorPlan.solidPieces(of: wall, footprint)
            var plain = wall
            plain.openings = []
            let openings = wall.openings.reduce(0) { $0 + $1.width * wall.thickness }
            #expect(abs(area(pieces) + openings - area(FloorPlan.solidPieces(of: plain, footprint))) < 1e-6)
        }
    }
}

@Test func labelsOnlyAppearWhereTheyFit() {
    let floor = home(.apartment)
    #expect(texts(FloorPlan.drawing(of: floor, .init(scale: 60))).contains { $0.string == "Living Room" })
    let small = texts(FloorPlan.drawing(of: floor, .init(scale: 3)))
    #expect(small.isEmpty)
    #expect(texts(FloorPlan.drawing(of: floor, .init(scale: 60, showsDimensions: false))).count <= 14)
    for room in floor.rooms {
        let outline = floor.outline(of: room)
        #expect(PlanGeometry.contains(outline, PlanGeometry.labelPoint(in: outline)), "\(room.name)")
    }
}

/// At phone size small rooms have no space for everything. Lengths give way to names.
@Test(arguments: DemoHome.allCases, [30.0, 38, 50, 80])
func textNeverCoversText(demo: DemoHome, scale: Double) {
    for floor in demo.makeProject().building.floors {
        let boxes = FloorPlan.drawing(of: floor, .init(scale: scale)).items.compactMap {
            item -> (String, PlanPoint, PlanPoint)? in
            guard case .text(let text) = item.shape else { return nil }
            var half = PlanPoint(
                x: FloorPlan.width(of: text.string, size: text.size) / 2, y: text.size * 0.45)
            if abs(text.angle) > 1 { half = [half.y, half.x] }
            let middle = text.position * scale + text.offset
            return (text.string, middle - half, middle + half)
        }
        for (index, a) in boxes.enumerated() {
            for b in boxes[(index + 1)...] {
                let isApart = a.1.x >= b.2.x || b.1.x >= a.2.x || a.1.y >= b.2.y || b.1.y >= a.2.y
                #expect(isApart, "\(a.0) and \(b.0)")
            }
        }
    }
}

@Test func finishedSizesAreSmaller() {
    var floor = home(.studio)
    let room = floor.rooms[0]
    floor.setWallBuildUp(room.id, 0.02)
    #expect(floor.wallBuildUp(of: room) == 0.02)
    let raw = floor.sides(of: room).map(\.length)
    let finished = floor.sides(of: room, .finished).map(\.length)
    for (a, b) in zip(raw, finished) { #expect(a - b > 0.019 && a - b < 0.041) }
}

@Test func doorsOpenAwayFromTheHallway() throws {
    let floor = home(.apartment)
    let hallway = try #require(floor.rooms.first { $0.name == "Hallway" })
    var doors = 0
    for edge in hallway.boundary {
        let wall = try #require(floor.wall(edge.wall))
        for door in wall.openings where door.kind == .door {
            doors += 1
            #expect(floor.swing(of: door, in: wall).opensTo != edge.side)
        }
    }
    #expect(doors == 4)
}

@Test func tapsFindTheRightThing() throws {
    let floor = home(.studio)
    let kitchen = try #require(floor.rooms.first { $0.type == .kitchen })
    #expect(PlanHit.find(at: [6.2, 1.5], in: floor, reach: 0.2) == .room(kitchen.id))
    guard case .opening = PlanHit.find(at: [2.5, 0.1], in: floor, reach: 0.2) else {
        Issue.record("The window wasn't hit")
        return
    }
    guard case .wall = PlanHit.find(at: [0.3, 3], in: floor, reach: 0.2) else {
        Issue.record("The wall wasn't hit")
        return
    }
    #expect(PlanHit.find(at: [-5, -5], in: floor, reach: 0.2) == nil)
}

@Test func measuringSnapsToCornersAndStraightAcross() {
    let floor = home(.studio)
    let snapper = PlanSnapper(floor, .raw)
    let corner = snapper.snap([0.22, 0.25], reach: 0.3)
    #expect(corner.kind == .corner && (corner.point - [0.15, 0.15]).length < 1e-9)
    let wall = snapper.snap([0.2, 3], reach: 0.3)
    #expect(wall.kind == .surface && (wall.point - [0.15, 3]).length < 1e-9)
    let across = snapper.snap([4.8, 4.55], from: [0.15, 4.65], reach: 0.3)
    #expect(abs(across.point.y - 4.65) < 1e-9, "The line should be square to the wall")
    #expect(snapper.snap([2.5, 3], reach: 0.3).kind == .free)
}

@Test func theViewportKeepsFingersOnTheirSpot() {
    let floor = home(.apartment)
    var view = PlanViewport()
    view.fit(floor, in: [400, 800], margins: ([20, 100], [20, 200]))
    for wall in floor.walls {
        for point in [wall.start, wall.end] {
            let screen = view.toScreen(point)
            #expect(screen.x > 20 && screen.x < 380 && screen.y > 100 && screen.y < 600)
            #expect((view.toPlan(screen) - point).length < 1e-9)
        }
    }
    let finger: PlanPoint = [150, 300]
    let under = view.toPlan(finger)
    view.zoom(by: 1.7, around: finger)
    #expect((view.toPlan(finger) - under).length < 1e-9)
    view.pan(by: [10, -20])
    #expect((view.toPlan(finger + [10, -20]) - under).length < 1e-9)
    for _ in 0..<50 { view.pan(by: [500, 500]) }
    #expect(view.center.x >= -4.2 && view.center.y >= -4.2, "The plan can't be lost")
    view.zoom(by: .nan, around: finger)
    #expect(view.scale.isFinite)
}

@Test func selectedThingsComeOutFromUnderTheControls() {
    var view = PlanViewport()
    view.fit(home(.apartment), in: [400, 800], margins: ([20, 100], [20, 200]))
    let before = view
    view.reveal([5, 3], margins: ([20, 100], [20, 200]))
    #expect(view == before, "Already visible")
    view.reveal([5, 7.6], margins: ([20, 100], [20, 400]))
    #expect(abs(view.toScreen([5, 7.6]).y - 400) < 1e-9)
}

@Test func roomNamesCannotBreakTheFile() {
    #expect(SVGWriter.escape("A & B <\"x\">\u{1}") == "A &amp; B &lt;&quot;x&quot;&gt;")
}

@Test func wallsFromInsideMatchTheirSnapshots() throws {
    var floor = home(.apartment)
    let living = floor.rooms[0]
    // Left to right as seen from inside: the window wall is at the top of the plan.
    for (index, side) in floor.sides(of: living).enumerated() {
        let drawing = try #require(WallElevation.drawing(of: side.edges[0], in: floor, .init(scale: 70)))
        try expectSnapshot(SVGWriter.svg(drawing, scale: 70), "wall-living-\(index).svg")
    }
    let hallway = try #require(floor.rooms.first { $0.name == "Hallway" })
    let doors = try #require(
        floor.sides(of: hallway).max { a, b in
            func doors(_ side: RoomSide) -> Int {
                side.edges.reduce(0) { $0 + (floor.wall($1.wall)?.openings.count ?? 0) }
            }
            return doors(a) < doors(b)
        })
    floor.rooms[floor.rooms.firstIndex { $0.id == hallway.id }!].floorBuildUp = 0.12
    floor.rooms[floor.rooms.firstIndex { $0.id == hallway.id }!].ceilingBuildUp = 0.2
    floor.setWallBuildUp(hallway.id, 0.02)
    let drawing = try #require(
        WallElevation.drawing(
            of: doors.edges[0], in: floor, .init(scale: 70, units: .imperial, finished: true)))
    try expectSnapshot(SVGWriter.svg(drawing, scale: 70), "wall-hallway-finished.svg")
}

@Test func wallSizesAddUp() throws {
    for demo in DemoHome.allCases {
        for floor in demo.makeProject().building.floors {
            for room in floor.rooms {
                for side in floor.sides(of: room) {
                    let size = try #require(WallElevation.size(of: side.edges[0], in: floor))
                    #expect(size == [side.length, room.ceilingHeight])
                    let drawing = try #require(
                        WallElevation.drawing(of: side.edges[0], in: floor, .init(scale: 70)))
                    // Everything drawn is within the wall and the space for its sizes.
                    for item in drawing.items where item.layer == .openings || item.layer == .walls {
                        guard case .polygon(let corners, _, _) = item.shape else { continue }
                        for corner in corners {
                            #expect(corner.x >= -1e-9 && corner.x <= size.x + 1e-9)
                            #expect(corner.y <= 1e-9 && corner.y >= -size.y - 1e-9)
                        }
                    }
                }
            }
        }
    }
}

@Test func theNorthArrowPointsNorth() throws {
    for north in [-Double.pi / 2, 0, 1] {
        let drawing = Drawing.northArrow(north, radius: 10)
        let letter = try #require(
            drawing.items.lazy.compactMap { item -> PlanPoint? in
                if case .text(let text) = item.shape { text.position } else { nil }
            }.first)
        #expect((letter.normalized - [cos(north), sin(north)]).length < 1e-9)
    }
}
