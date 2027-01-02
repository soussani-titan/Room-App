import Foundation
import SDCatalog
import SDCore
import SDExport
import SDParametric
import SDPlan2D
import Testing

@testable import SDDesign

private struct Home {
    var building = Building(floors: [floor("Ground Floor", 0), floor("Upper Floor", 3)])
    var items: [PlacedItem] = []

    private static func floor(_ name: String, _ elevation: Double) -> Floor {
        var floor = try! FloorBuilder().build(
            name: name, elevation: elevation,
            rooms: [
                .init("Hall", .hallway, x: 0...7, y: 5...9), .init("Room", .living, x: 0...7, y: 0...5),
            ])
        try! floor.addOpening(.door, at: [3, 5], width: 0.8, height: 2.05)
        if elevation == 0 { try! floor.addOpening(.door, at: [0, 7], width: 1, height: 2.1) }
        return floor
    }
    var hall: Room { building.floors[0].rooms.first { $0.type == .hallway }! }
    var planner: StairPlanner { StairPlanner(building, items, in: hall.id)! }

    func stairs(_ form: Stairs.Form) -> PlacedItem? {
        planner.place(for: Stairs(form, width: 0.8, rise: planner.rise))
    }
    var findings: [Finding] {
        let wells = StairWell.all(in: building, items)
        return building.floors.flatMap { DesignChecker.findings(on: $0, items, wells: wells) }
    }
}

@Test(arguments: Stairs.Form.allCases)
func stairsFindAPlaceThatWorksOnBothFloors(form: Stairs.Form) throws {
    var home = Home()
    let item = try #require(home.stairs(form))
    home.items = [item]
    #expect(home.findings.filter { $0.severity == .problem } == [])
    #expect(home.building.floors[0].room(at: item.position)?.id == home.hall.id)
}

@Test(arguments: Stairs.Form.allCases)
func oneWalksUpTheStairsAndDownAgain(form: Stairs.Form) throws {
    var home = Home()
    let item = try #require(home.stairs(form))
    home.items = [item]
    let stairs = try #require(item.stairs)
    let well = try #require(StairWell(item, in: home.building))
    let (ground, upper) = (home.building.floors[0], home.building.floors[1])
    var way = [item.place(stairs.flights[0].start) + item.front * 0.4]
    if stairs.landing != nil {
        let first = stairs.flights[0]
        let turn = stairs.width / 2
        let middle = first.start + first.direction * (Double(first.steps) * stairs.tread + turn)
        way.append(item.place(middle))
        if form == .half { way.append(item.place([-middle.x, middle.y])) }
    }
    way.append(well.exit + well.exitDirection * 0.4)

    var walker = Walker()
    walker.enter(ground, of: home.building, at: way[0], among: home.items)
    #expect(abs(walker.eye.y - 1.65) < 1e-9)
    func walk(to target: PlanPoint) {
        for _ in 0..<900 {
            let gap = target - walker.position
            guard gap.length > 0.05 else { return }
            // Also when it is right behind.
            let isBehind = walker.ahead.dot(gap) < 0
            walker.turn(right: isBehind ? 0.2 : walker.ahead.cross(gap.normalized), up: 0)
            let before = walker.eye.y
            walker.walk([0, 1], seconds: 1 / 60)
            // The eyes don't jump.
            #expect(abs(walker.eye.y - before) < 0.03)
        }
    }
    for point in way.dropFirst() { walk(to: point) }
    for _ in 0..<60 { walker.settle(seconds: 1 / 60) }
    #expect(walker.floor == upper.id)
    #expect(abs(walker.eye.y - 4.65) < 1e-6)
    // Changing something meanwhile doesn't move them.
    let here = walker.eye
    walker.enter(upper, of: home.building, among: home.items)
    #expect(walker.eye == here)
    for point in way.reversed().dropFirst() { walk(to: point) }
    for _ in 0..<60 { walker.settle(seconds: 1 / 60) }
    #expect(walker.floor == ground.id)
    #expect(abs(walker.eye.y - 1.65) < 1e-6)
}

@Test func nobodyWalksThroughStairsOrFallsDown() throws {
    var home = Home()
    let item = try #require(home.stairs(.half))
    home.items = [item]
    let well = try #require(StairWell(item, in: home.building))
    var random = SystemRandomNumberGenerator()
    for floor in home.building.floors {
        var walker = Walker()
        walker.enter(floor, of: home.building, among: home.items)
        #expect(!well.isOpen(at: walker.position) || floor.id == well.below)
        for step in 0..<4000 {
            if step % 40 == 0 { walker.turn(right: .random(in: -2...2, using: &random), up: 0) }
            let before = walker.eye.y
            walker.walk([0, 1], seconds: 1 / 20)
            #expect(abs(walker.eye.y - before) < 0.1)
            let feet = walker.eye.y - 1.65
            for step in well.steps where PlanGeometry.contains(step.corners, walker.position) {
                // The lowest steps have the floor above over them.
                if feet > 2.9, !well.isOpen(at: walker.position) { continue }
                // On it, or on the way from or to the next one.
                #expect(abs(feet - step.top) < 0.4)
            }
        }
    }
}

@Test func theFloorAboveIsOpenOverTheStairs() throws {
    var home = Home()
    let item = try #require(home.stairs(.quarter))
    home.items = [item]
    let wells = StairWell.all(in: home.building, home.items)
    func area(_ parts: [ScenePart], _ matches: (ScenePart) -> Bool) -> Double {
        parts.filter(matches).reduce(0) { sum, part in
            let (points, indices) = (part.mesh.positions, part.mesh.indices)
            return stride(from: 0, to: indices.count, by: 3).reduce(sum) { sum, start in
                let (a, b, c) = (
                    points[Int(indices[start])], points[Int(indices[start + 1])],
                    points[Int(indices[start + 2])]
                )
                return sum + Double(abs((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x))) / 2
            }
        }
    }
    let (ground, upper) = (home.building.floors[0], home.building.floors[1])
    let before = HomeScene.parts(for: home.building)
    let after = HomeScene.parts(for: home.building, wells: wells)
    func isFloor(_ part: ScenePart) -> Bool { if case .floor = part.role { true } else { false } }
    let hole = wells[0].holes.reduce(0) { $0 + abs(PlanGeometry.signedArea($1)) }
    #expect(hole > 2)
    for (floor, matches) in [(upper, isFloor), (ground, { $0.role == .ceiling })]
        as [(Floor, (ScenePart) -> Bool)]
    {
        let lost =
            area(before) { $0.floor == floor.id && matches($0) }
            - area(after) { $0.floor == floor.id && matches($0) }
        #expect(abs(lost - hole) < 0.01)
    }
    #expect(
        area(before) { $0.floor == ground.id && isFloor($0) }
            == area(after) { $0.floor == ground.id && isFloor($0) })
    #expect(after.count { $0.id.hasPrefix(WellMesher.prefix) } == 2)
}

@Test func stairsSayWhatIsWrongWithThem() throws {
    var home = Home()
    var item = try #require(home.stairs(.straight))
    func kinds(_ item: PlacedItem, _ others: [PlacedItem] = []) -> Set<Finding.Kind> {
        home.items = [item] + others
        return Set(home.findings.map(\.kind))
    }
    #expect(!kinds(item).contains(.height))
    // Another floor height than they were made for.
    item.joinery = .stairs(Stairs(width: 0.8, rise: 2.8))
    #expect(kinds(item).contains(.height))
    item.joinery = .stairs(Stairs(width: 0.8, rise: 3, risers: 14))
    #expect(kinds(item).contains(.steps))
    item = try #require(home.stairs(.half))
    // A wall of the floor above over them: there is one at y = 5.
    var moved = item
    moved.position = [3, 5]
    #expect(kinds(moved).contains(.wall))
    // A wardrobe over the opening.
    let well = try #require(StairWell(item, in: home.building))
    let wardrobe = Catalog.item("wardrobe-sliding") ?? Catalog.items.first { $0.category == .storage }!
    let over = wardrobe.placed(on: well.above, at: item.position)
    #expect(kinds(item, [over]).contains(.overlap))
    // New things stay away from it.
    let upper = try #require(home.building.floors.last)
    let landing = try #require(upper.rooms.first { $0.type == .hallway })
    for entry in Catalog.items where entry.rooms.contains(.hallway) && entry.mount == .floor && !entry.isRug {
        let spot = ItemSpots(upper, [], wells: [well]).place(entry, in: landing)
        guard entry.size.max() < 1.2 else { continue }
        let body = Surveyor.Body(item: spot, solids: spot.solids, room: landing.id)
        #expect(
            DesignChecker.overlap(body, Surveyor.opening(of: well, Surroundings(upper, []))) < 0.02,
            "\(entry.name)")
    }
}

@Test func theBestStairsAreComfortable() throws {
    var home = Home()
    for building in [home.building, DemoHome.house.makeProject().building] {
        home.building = building
        let item = try #require(home.planner.best())
        #expect(item.stairs?.concerns == [])
    }
    let item = try #require(home.planner.best())
    #expect(item.stairs?.concerns == [])
    #expect(StairPlanner(home.building, [], in: home.building.floors[1].rooms[0].id) == nil)
}

@Test func plansShowStairsOnBothFloors() throws {
    let folder = ProcessInfo.processInfo.environment["STAIRS"].map { URL(filePath: $0) }
    for form in Stairs.Form.allCases {
        var home = Home()
        home.items = [try #require(home.stairs(form))]
        for (index, floor) in home.building.floors.enumerated() {
            var options = FloorPlan.Options(scale: 90)
            let plain = FloorPlan.drawing(of: floor, options).items.count
            options.items = home.items
            options.wells = StairWell.all(in: home.building, home.items)
            let drawing = FloorPlan.drawing(of: floor, options)
            #expect(drawing.items.count > plain + 8)
            guard let folder else { continue }
            try SVGWriter.svg(drawing, scale: 90).write(
                to: folder.appending(path: "\(form)-\(index).svg"), atomically: true, encoding: .utf8)
        }
    }
}

@Test func exportsHaveTheStairsAndTheirOpening() throws {
    var project = DemoHome.house.makeProject()
    let hall = try #require(project.building.floors[0].rooms.first { $0.type == .hallway })
    project.items = [try #require(StairPlanner(project.building, [], in: hall.id)?.best())]
    let nodes = ExportModel(project).nodes
    #expect(nodes.count { $0.name == "Stairs" } == 1)
    let opening = try #require(nodes.first { $0.name.hasPrefix("Stair Opening") })
    #expect(opening.group == ["Upper Floor", "Floors"])
    #expect(opening.pieces.count == 2)
}
