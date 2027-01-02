import Foundation
import SDCatalog
import SDCore
import SDExport
import SDPlan2D
import Testing

@testable import SDDesign

/// A room of 5 × 4 m with a door in the lower wall, 90 cm wide, that opens into it.
private struct Scene {
    var floor: Floor
    var items: [PlacedItem] = []
    var room: Room { floor.rooms[0] }

    init(_ type: RoomType = .living, x: ClosedRange<Double> = 0...5, y: ClosedRange<Double> = 0...4) throws {
        var builder = FloorBuilder()
        builder.exteriorThickness = 0.1
        floor = try builder.build(name: "F", rooms: [.init("A", type, x: x, y: y)])
    }

    mutating func door(at center: Double, onWall index: Int, _ kind: Opening.Kind = .door) {
        floor.walls[index].openings.append(
            Opening(kind: kind, center: center, width: 0.9, height: 2.1))
    }

    @discardableResult mutating func put(
        _ id: String, _ x: Double, _ y: Double, turned: Double = 0, size: SIMD3<Double>? = nil
    ) throws -> PlacedItem {
        var item = try #require(Catalog.item(id)).placed(on: floor.id, at: [x, y])
        item.angle = turned * .pi / 180
        if let size { item.size = size }
        items.append(item)
        return item
    }

    var findings: [Finding] { DesignChecker.findings(on: floor, items) }
    func all(_ kind: Finding.Kind) -> [Finding] { findings.filter { $0.kind == kind } }
}

@Test func thingsInEachOtherAreFound() throws {
    var scene = try Scene()
    try scene.put("sofa-3", 2.5, 1)
    let armchair = try scene.put("sofa-2", 3.5, 1.2)
    let finding = try #require(scene.all(.overlap).first)
    #expect(scene.all(.overlap).count == 1 && finding.severity == .problem)
    #expect(finding.items.first == armchair.id, "The smaller one moves")
    #expect(DesignChecker.isInTheWay(armchair, among: scene.items, in: scene.floor))
    scene.items[1].position.y = 3
    #expect(scene.all(.overlap).isEmpty)
    #expect(!DesignChecker.isInTheWay(scene.items[1], among: scene.items, in: scene.floor))
}

@Test func thingsThatBelongInEachOtherAreNot() throws {
    var scene = try Scene()
    let table = try scene.put("dining-table-small", 2.5, 2)
    let chair = try scene.put("dining-chair-wood", 2.5, 2 + table.size.z / 2 + 0.1, turned: 180)
    #expect(scene.all(.overlap).isEmpty, "A chair goes under a table")
    scene.items[1].position.y = 2.1
    #expect(!scene.all(.overlap).isEmpty, "but not its back")
    #expect(chair.solids.count == 2)

    // A coffee table in the corner of a corner sofa.
    var corner = try Scene()
    let sofa = try corner.put("sofa-chaise-right", 2.5, 1.5)
    let small = SIMD3(0.5, 0.4, 0.4)
    try corner.put("coffee-table", 2.5 - 0.6, 1.5 + sofa.size.z / 2 - 0.22, size: small)
    #expect(corner.all(.overlap).isEmpty)
    corner.items[0].isMirrored = true
    #expect(corner.all(.overlap).count == 1)
}

@Test func thingsInWallsAreFound() throws {
    var scene = try Scene()
    // Its back is at the wall's finished face.
    let depth = try #require(Catalog.item("bookcase")).size.z
    try scene.put("bookcase", 2.5, 0.05 + depth / 2)
    #expect(scene.all(.wall).isEmpty)
    scene.items[0].position.y -= 0.1
    let value = try #require(scene.all(.wall).first?.value)
    #expect(abs(value - 0.1) < 0.001)
    scene.items[0].position.y = 9
    #expect(scene.all(.wall).count == 1)
    // Higher than the room.
    scene.items[0].position.y = 2
    scene.items[0].size.y = 3
    #expect(scene.all(.height).count == 1)
}

@Test func doorsThatHitSomethingAreFound() throws {
    var scene = try Scene()
    let wall = try #require(
        scene.floor.walls.firstIndex { abs($0.start.y) < 0.01 && abs($0.end.y) < 0.01 })
    scene.door(at: 2.5, onWall: wall)
    #expect(scene.all(.door).isEmpty)
    // Where the leaf ends up, or where it passes.
    for x in [2.1, 2.9] {
        scene.items = []
        try scene.put("nightstand", x, 0.8)
    }
    let finding = try #require(scene.all(.door).first)
    #expect(finding.severity == .problem)
    #expect(finding.detail(.metric).contains("Nightstand"))
    scene.items[0].position = [2.5, 2.5]
    #expect(scene.all(.door).isEmpty)
}

@Test func slidingDoorsNeedFreeWall() throws {
    var scene = try Scene()
    let wall = try #require(
        scene.floor.walls.firstIndex { abs($0.start.y) < 0.01 && abs($0.end.y) < 0.01 })
    func slide(at center: Double, toStart: Bool? = nil) {
        scene.floor.walls[wall].openings = []
        scene.door(at: center, onWall: wall)
        var style = scene.floor.walls[wall].openings[0].standardStyle
        style.motion = .sliding
        scene.floor.walls[wall].openings[0].style = style
        if let toStart {
            scene.floor.walls[wall].openings[0].swing = .init(hingeAtStart: toStart, opensTo: .positive)
        }
    }
    slide(at: 1)
    try scene.put("nightstand", scene.floor.walls[wall].start.x < 1 ? 1 : 4, 0.8)
    #expect(scene.all(.door).isEmpty, "It needs no space in front, and picks the free side")
    slide(at: 1, toStart: true)
    #expect(try #require(scene.all(.door).first).detail(.metric).contains("corner"))
    slide(at: 2.5)
    let isFromLeft = scene.floor.walls[wall].start.x < 1
    let swing = scene.floor.swing(
        of: scene.floor.walls[wall].openings[0], in: scene.floor.walls[wall])
    scene.items = []
    let depth = try #require(Catalog.item("bookcase")).size.z
    try scene.put("bookcase", isFromLeft == swing.hingeAtStart ? 1.5 : 3.5, 0.05 + depth / 2)
    #expect(try #require(scene.all(.door).first).detail(.metric).contains("Bookcase"))
    scene.items[0].position.x = 5 - scene.items[0].position.x
    #expect(scene.all(.door).isEmpty)
    scene.items = []
    scene.door(at: swing.hingeAtStart ? 1.5 : 3.5, onWall: wall, .passage)
    #expect(try #require(scene.all(.door).first).detail(.metric).contains("another door"))
}

@Test func doubleDoorsNeedHalfTheSpace() throws {
    var scene = try Scene()
    let wall = try #require(
        scene.floor.walls.firstIndex { abs($0.start.y) < 0.01 && abs($0.end.y) < 0.01 })
    scene.door(at: 2.5, onWall: wall)
    try scene.put("nightstand", 2.9, 0.9)
    try scene.put("nightstand", 2.1, 0.9)
    #expect(!scene.all(.door).isEmpty)
    scene.floor.walls[wall].openings[0].style = scene.floor.walls[wall].openings[0].standardStyle
    scene.floor.walls[wall].openings[0].style?.motion = .double
    #expect(scene.all(.door).isEmpty)
    for index in scene.items.indices { scene.items[index].position.y = 0.4 }
    #expect(scene.all(.door).count == 1)
}

@Test func narrowGapsAreMeasured() throws {
    // The only way from the door to the sofa leads between two bookcases.
    var scene = try Scene()
    let wall = try #require(
        scene.floor.walls.firstIndex { abs($0.start.y) < 0.01 && abs($0.end.y) < 0.01 })
    scene.door(at: 2.5, onWall: wall)
    let left = try scene.put("bookcase", 1.1, 2, size: [2.1, 2, 0.3])
    let gap = 0.52
    let start = left.position.x + left.size.x / 2 + gap
    let width = 4.95 - start
    try scene.put("bookcase", start + width / 2, 2, size: [width, 2, 0.3])
    try scene.put("sofa-2", 2.5, 3.4, turned: 180)
    let finding = try #require(scene.all(.walkway).first)
    #expect(scene.all(.walkway).count == 1)
    #expect(abs(try #require(finding.value) - gap) < 0.02)
    #expect(finding.severity == .tight && Set(finding.items) == Set(scene.items.prefix(2).map(\.id)))
    #expect(finding.detail(.metric).hasPrefix("52 cm of space on the way to Two-Seat Sofa."))
    scene.items[1].position.x += 0.3
    #expect(scene.all(.walkway).isEmpty, "82 cm are enough")
    // Closed off.
    scene.items[1].position.x = start + (width - gap) / 2
    scene.items[1].size.x = width + gap
    #expect(scene.all(.walkway).contains { $0.detail(.metric) == "There is no way to get to it." })
}

@Test func aNarrowHallwayIsNobodysFault() throws {
    var scene = try Scene(.hallway, x: 0...5, y: 0...0.8)
    let wall = try #require(
        scene.floor.walls.firstIndex { abs($0.start.y) < 0.01 && abs($0.end.y) < 0.01 })
    scene.door(at: 1, onWall: wall, .passage)
    scene.door(at: 3.5, onWall: wall, .passage)
    try scene.put("vase", 0.2, 0.2)
    #expect(scene.all(.walkway).isEmpty)
    try scene.put("shoe-cabinet", 2.3, 0.2)
    #expect(scene.all(.walkway).count == 1)
}

@Test func spaceToUseThingsIsChecked() throws {
    var scene = try Scene(.bedroom)
    try scene.put("bed-160", 2.5, 1.1)
    let bed = scene.items[0]
    let edge = bed.position.x + bed.size.x / 2
    // A wardrobe facing the bed from the right.
    let wardrobe = try scene.put("wardrobe-2", edge + 0.45 + 0.3, 1.2, turned: 90)
    let front = try #require(scene.all(.front).first)
    #expect(front.severity == .problem)
    #expect(abs(try #require(front.value) - 0.45) < 0.01)
    #expect(front.items == [wardrobe.id, bed.id])
    #expect(scene.all(.bedside).first?.severity == .tight)
    scene.items[1].position.x += 0.35
    #expect(scene.all(.front).isEmpty && scene.all(.bedside).isEmpty)
}

@Test func toiletsNeedSpaceOnBothSides() throws {
    var scene = try Scene(.bathroom)
    let toilet = try #require(Catalog.item("toilet"))
    try scene.put("toilet", 0.05 + toilet.size.x / 2, 0.05 + toilet.size.z / 2)
    let finding = try #require(scene.all(.toiletSide).first)
    #expect(abs(try #require(finding.value) - toilet.size.x / 2) < 0.001)
    scene.items[0].position.x = 0.55
    #expect(scene.all(.toiletSide).isEmpty && scene.all(.front).isEmpty)
}

@Test func screensHaveADistance() throws {
    var scene = try Scene(x: 0...9, y: 0...4)
    try scene.put("sofa-3", 8, 2, turned: 90)
    let screen = try #require(Catalog.items.first { if case .television = $0.shape { true } else { false } })
    var television = screen.placed(on: scene.floor.id, at: [0.3, 2])
    television.angle = -.pi / 2
    television.size.x = 0.97
    scene.items.append(television)
    #expect(scene.all(.screen).first?.severity == .hint)
    scene.items[0].position.x = 3
    #expect(scene.all(.screen).isEmpty)
}

@Test(arguments: [(4.0, 3.5), (5.0, 4.0)])
func plannedKitchensHaveSpaceInFront(size: (Double, Double)) throws {
    let scene = try Scene(.kitchen, x: 0...size.0, y: 0...size.1)
    var plans = 0
    for seed in 0..<4 {
        guard let plan = KitchenPlanner(scene.floor, scene.room).plan(variant: seed) else { continue }
        plans += 1
        let pieces = KitchenBuilder.pieces(of: plan.kitchen, in: scene.floor)
        let findings = DesignChecker.findings(on: scene.floor, pieces)
        #expect(findings.filter { $0.kind != .triangle }.isEmpty, "\(findings.map(\.title))")
    }
    #expect(plans > 0)
}

@Test func newFurnitureLeavesAWay() throws {
    // A cabinet across this hallway would close it.
    var scene = try Scene(.hallway, x: 0...4, y: 0...1.4)
    let ends = scene.floor.walls.indices.filter {
        abs(scene.floor.walls[$0].start.x - scene.floor.walls[$0].end.x) < 0.01
    }
    for index in ends { scene.door(at: 0.7, onWall: index, .passage) }
    let item = ItemSpots(scene.floor, []).place(try #require(Catalog.item("hall-cabinet")), in: scene.room)
    scene.items = [item]
    #expect(scene.findings.isEmpty, "\(scene.findings.map { $0.title + $0.detail(.metric) })")
}

@Test func theReportHasAChapterAboutSpace() throws {
    let project = DemoHome.apartment.makeFurnishedProject()
    var plan = ExportPlan(.custom)
    let index = try #require(plan.entries.firstIndex { $0.part == .check })
    plan.entries[index].isIncluded = true
    let imprint = DocumentLayout.Imprint(date: "today", version: "1")
    let pages = DocumentLayout.pages(of: project, plan, imprint)
    #expect(pages.count == 2)
    #expect(
        pages[0].drawing.items.contains { item in
            if case .polygon(_, .warning?, _) = item.shape { true } else { false }
        })
    if let folder = ProcessInfo.processInfo.environment["CHECKS"] {
        for (index, page) in pages.enumerated() {
            let svg = SVGWriter.svg(page.drawing, scale: 1, frame: ([0, 0], page.size))
            try svg.write(toFile: "\(folder)/report-\(index).svg", atomically: true, encoding: .utf8)
        }
    }
    var empty = project
    empty.items = Array(project.items.prefix(1))
    #expect(DocumentLayout.pages(of: empty, plan, imprint).count == 1)
}

/// Run with CHECKS set to a folder to draw what is found in the demo homes.
@Test(arguments: DemoHome.allCases)
func demoHomesHaveFewProblems(home: DemoHome) throws {
    let project = home.makeFurnishedProject()
    let findings = DesignChecker.findings(in: project)
    #expect(findings.count { $0.severity == .problem } <= 2)
    #expect(!findings.contains { [.overlap, .wall, .height, .door, .doorway].contains($0.kind) })
    #expect(Set(findings.map(\.id)).count == findings.count)
    guard let folder = ProcessInfo.processInfo.environment["CHECKS"] else { return }
    for finding in findings {
        print("==", finding.severity, finding.kind, "|", finding.title, "|", finding.detail(.metric))
    }
    for floor in project.building.floors {
        var options = FloorPlan.Options(scale: 110, finished: true)
        options.items = project.items
        var drawing = FloorPlan.drawing(of: floor, options)
        drawing.items += findings.drawing(on: floor.id).items
        try SVGWriter.svg(drawing, scale: 110).write(
            toFile: "\(folder)/\(home)-\(floor.name).svg", atomically: true, encoding: .utf8)
    }
}
