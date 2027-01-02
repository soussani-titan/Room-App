import Foundation
import SDCore
import SDExport
import SDParametric
import SDPlan2D
import SDSolve
import Testing

@testable import SDDesign

struct KitchenTests {
    private func kitchenRoom(_ home: DemoHome) throws -> (Floor, Room) {
        let floor = try #require(
            home.makeProject().building.floors.first { floor in
                floor.rooms.contains { $0.type == .kitchen }
            })
        return (floor, try #require(floor.rooms.first { $0.type == .kitchen }))
    }

    static func text(_ plan: KitchenPlanner.Plan) -> String {
        func row(_ units: [Kitchen.Unit]) -> String {
            units.map { "\($0.kind) \(Int(($0.width * 1000).rounded()))" }.joined(separator: " | ")
        }
        return plan.kitchen.runs.map { run in
            "\(run.place) from \(run.start)\n   low \(row(run.lower))\n   high from \(run.upperStart) \(row(run.upper))"
        }.joined(separator: "\n") + "\n   missing \(plan.missing) cost \(plan.cost)"
    }

    /// Set KITCHENS to a folder to look at the kitchens in 3D.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KITCHENS"] != nil), arguments: DemoHome.allCases)
    func saveModels(_ home: DemoHome) throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["KITCHENS"]!)
        let (floor, room) = try kitchenRoom(home)
        for variant in 0..<2 {
            var wishes = Kitchen.Wishes()
            if variant == 1 {
                wishes.oven = .tower
                wishes.extra = home == .house ? .island : .peninsula
            }
            let kitchen = Kitchen(floor: floor.id, room: room.id, wishes: wishes)
            let plan = try #require(
                KitchenPlanner(floor, room).plan(kitchen, variant: 0))
            var project = home.makeProject()
            project.building.floors = [floor]
            project.items = KitchenBuilder.pieces(of: plan.kitchen, in: floor)
            let name = "\(home)\(variant)"
            try GLBWriter.data(ExportModel(project)).write(to: folder.appending(path: name + ".glb"))
            let view = try #require(plan.kitchen.view(in: floor))
            let picture = Portrait(
                camera: .init(turn: view.isFromLeft ? -0.5 : 0.5, lift: 0.42), side: 700, hasShadow: false
            ).draw(project.items, facing: view.angle).trimmed
            try PNGWriter.write(width: picture.width, height: picture.height, pixels: picture.pixels)
                .write(to: folder.appending(path: name + ".png"))
            for (index, run) in plan.kitchen.runs.enumerated() {
                // As wide as on an iPhone.
                let size = KitchenElevation.size(run, kitchen.style)
                let scale = min(300 / size.x, 210 / size.y)
                let (leading, trailing) = KitchenElevation.margins
                let drawing = KitchenElevation.drawing(run, kitchen.style, .init(scale: scale))
                try SVGWriter.svg(
                    drawing, scale: scale,
                    frame: (
                        [-leading.x / scale, -size.y - leading.y / scale],
                        [size.x + trailing.x / scale, trailing.y / scale]
                    )
                ).write(
                    to: folder.appending(path: "\(name)-row\(index).svg"), atomically: true, encoding: .utf8)
            }
            let middle = PlanGeometry.labelPoint(in: floor.outline(of: room, .finished))
            let bounds = try #require(PlanGeometry.bounds(floor.walls.flatMap { [$0.start, $0.end] }))
            let center = (bounds.min + bounds.max) / 2
            try "\(middle.x) \(middle.y) \(center.x) \(center.y)".write(
                to: folder.appending(path: name + ".txt"), atomically: true, encoding: .utf8)
        }
    }

    // MARK: Plans

    /// A plain rectangular room, and its walls from the longest to the shortest.
    private func makeRoom(_ width: Double, _ depth: Double, change: (inout Floor) throws -> Void = { _ in })
        throws -> (Floor, Room)
    {
        var floor = try FloorBuilder().build(
            name: "Floor", rooms: [.init("Kitchen", .kitchen, x: 0...width, y: 0...depth)])
        try change(&floor)
        return (floor, floor.rooms[0])
    }

    private func mm(_ metres: Double) -> Int { Int((metres * 1000).rounded()) }

    private func check(_ plan: KitchenPlanner.Plan, _ floor: Floor, _ room: Room) throws {
        let standard = Set(KitchenPlanner.widths.map(mm))
        let site = KitchenSite(floor, room, plan.kitchen.style)
        for run in plan.kitchen.runs {
            #expect(run.lower.allSatisfy { $0.width > 0 } && run.upper.allSatisfy { $0.width > 0 })
            for unit in run.lower + run.upper {
                switch unit.kind {
                case .corner(let hidden, _):
                    #expect((400...600).contains(mm(unit.width - hidden)))
                    #expect(standard.contains(mm(unit.width - hidden)))
                case .filler: #expect((5...160).contains(mm(unit.width)), "filler \(unit.width)")
                case .gap: break
                case .fridge(isBuiltIn: false): #expect(mm(unit.width) == 650)
                default: #expect(standard.contains(mm(unit.width)), "\(unit)")
                }
            }
            guard !run.isFree, let line = site.line(run.place) else { continue }
            // Nothing stands in front of a door, a low window or a pillar.
            var place = run.start
            for unit in run.lower {
                let range = place + 0.002...place + unit.width - 0.002
                if unit.kind != .gap {
                    #expect(
                        line.stretches.contains {
                            $0.contains(range.lowerBound) && $0.contains(range.upperBound)
                        },
                        "\(unit) at \(range)")
                }
                place += unit.width
            }
        }
        try checkPieces(KitchenBuilder.pieces(of: plan.kitchen, in: floor), floor, room)
    }

    /// Pieces stay in the room, and only those that belong inside of each other overlap.
    private func checkPieces(_ pieces: [PlacedItem], _ floor: Floor, _ room: Room) throws {
        #expect(Set(pieces.map(\.id)).count == pieces.count)
        #expect(pieces.allSatisfy { $0.catalogItem != nil })
        let outline = floor.outline(of: room, .finished)
        let middle = PlanGeometry.labelPoint(in: outline)
        for piece in pieces {
            for corner in piece.footprint {
                let inside = corner + (middle - corner).normalized * 0.02
                #expect(PlanGeometry.contains(outline, inside), "\(piece.name) at \(corner)")
            }
            #expect(piece.heights.upperBound <= room.finishedHeight + 1e-6)
        }
        let cases = pieces.filter { item in
            guard case .cabinet = item.joinery else { return false }
            return true
        }
        for (index, a) in cases.enumerated() {
            for b in cases[(index + 1)...] where a.heights.overlaps(b.heights) {
                // Handles may reach past the next row's sides.
                var (a, b) = (a, b)
                for shrink in [0.03] {
                    a.size -= [shrink, 0.01, shrink * 2]
                    b.size -= [shrink, 0.01, shrink * 2]
                }
                #expect(!a.overlaps(b), "\(a.name) and \(b.name) at \(a.position) \(b.position)")
            }
        }
    }

    @Test(arguments: DemoHome.allCases) func plansDemoHomes(_ home: DemoHome) throws {
        let (floor, room) = try kitchenRoom(home)
        for extra in Kitchen.Wishes.Extra.allCases {
            var wishes = Kitchen.Wishes()
            wishes.extra = extra
            let plan = try #require(
                KitchenPlanner(floor, room).plan(Kitchen(floor: floor.id, room: room.id, wishes: wishes)))
            #expect(plan.missing.isEmpty)
            try check(plan, floor, room)
            #expect(KitchenPlanner(floor, room).plan(plan.kitchen)?.kitchen.runs == plan.kitchen.runs)
        }
    }

    /// Every length from a tiny to a long wall, in steps that aren't multiples of anything.
    @Test(arguments: Array(stride(from: 1.313, to: 5.2, by: 0.317)))
    func addsUpToTheWall(_ length: Double) throws {
        let (floor, room) = try makeRoom(length, 6)
        let planner = KitchenPlanner(floor, room)
        let site = KitchenSite(floor, room, .init())
        let wall = try #require(
            planner.walls().first { edge in
                site.line(.wall(edge)).map { $0.range.upperBound < length + 0.01 } ?? false
            })
        let plan = try #require(planner.plan(walls: [wall]))
        try check(plan, floor, room)
        let run = try #require(plan.kitchen.runs.first)
        let line = try #require(site.line(run.place))
        let free = line.range.upperBound - line.range.lowerBound
        // Up to 5 mm are left for sealing.
        #expect((0..<5).contains(mm(free) - mm(run.length)), "\(mm(free)) and \(mm(run.length))")
        #expect(
            run.lower.contains { $0.kind == .sink }
                && run.lower.contains { if case .hob = $0.kind { true } else { false } } || length < 1.5)
        if length > 2.5 { #expect(plan.missing.isEmpty) }
    }

    @Test func keepsSinkAndHobApartAndTheFridgeAtTheEnd() throws {
        let (floor, room) = try makeRoom(4, 6)
        let plan = try #require(KitchenPlanner(floor, room).plan())
        for run in plan.kitchen.runs {
            let kinds = run.lower.map(\.kind).filter { $0 != .filler }
            if let fridge = kinds.firstIndex(of: .fridge(isBuiltIn: true)) {
                #expect(fridge == 0 || fridge == kinds.count - 1)
            }
            guard let sink = run.lower.firstIndex(where: { $0.kind == .sink }),
                let hob = run.lower.firstIndex(where: { $0.kind == .hob(hasOven: true) })
            else { continue }
            let between = run.lower[(min(sink, hob) + 1)..<max(sink, hob)]
            #expect(between.reduce(0) { $0 + $1.width } >= 0.4)
            #expect(run.lower.indices.contains(hob - 1) && run.lower.indices.contains(hob + 1))
            let dishwasher = try #require(
                run.lower.firstIndex(where: { $0.kind == .dishwasher(isBuiltIn: true) }))
            #expect(abs(dishwasher - sink) == 1)
        }
    }

    @Test func putsTheSinkAtTheWindow() throws {
        let (floor, room) = try makeRoom(4, 6) {
            try $0.addOpening(.window, at: [2.6, 0], width: 1.2, height: 1.1, sill: 1)
        }
        let planner = KitchenPlanner(floor, room)
        let site = KitchenSite(floor, room, .init())
        let wall = try #require(
            planner.walls().first { site.line(.wall($0))?.windows.isEmpty == false })
        let plan = try #require(planner.plan(walls: [wall]))
        try check(plan, floor, room)
        let pieces = KitchenBuilder.pieces(of: plan.kitchen, in: floor)
        let sink = try #require(pieces.first { $0.catalogID == "fitted-sink" })
        #expect(abs(sink.position.x - 2.6) < 0.35)
        // Nothing hangs or stands in front of the glass.
        for piece in pieces where piece.heights.upperBound > 1.05 && piece.catalogID != "fitted-sink-bowl" {
            #expect(abs(piece.position.x - 2.6) >= 0.6 + piece.size.x / 2 - 0.001, "\(piece.name)")
        }
    }

    @Test func keepsDoorsFree() throws {
        let (floor, room) = try makeRoom(3.5, 3) {
            try $0.addOpening(.door, at: [0, 0.7], width: 0.8, height: 2.05)
            try $0.addOpening(.window, at: [1.8, 3], width: 1, height: 2.1, sill: 0.1)
        }
        let plan = try #require(KitchenPlanner(floor, room).plan(walls: room.boundary))
        try check(plan, floor, room)
        let pieces = KitchenBuilder.pieces(of: plan.kitchen, in: floor)
        for piece in pieces where piece.elevation < 2 {
            #expect(!piece.contains([0.4, 0.7]) && !piece.contains([0.5, 1]), "\(piece.name)")
            #expect(!piece.contains([1.8, 2.8]), "\(piece.name)")
        }
    }

    @Test func goesAroundCornersWithoutOverlaps() throws {
        for size in [(2.4, 2.7), (3.13, 3.46), (4.2, 3)] {
            let (floor, room) = try makeRoom(size.0, size.1)
            let walls = room.boundary
            for count in 2...3 {
                var kitchen = Kitchen(floor: floor.id, room: room.id)
                kitchen.wishes.oven = count == 2 ? .tower : .underHob
                let plan = try #require(
                    KitchenPlanner(floor, room).plan(kitchen, walls: Array(walls.prefix(count))))
                #expect(plan.missing.isEmpty)
                try check(plan, floor, room)
            }
        }
    }

    @Test func saysWhatDidNotFit() throws {
        let (floor, room) = try makeRoom(1.4, 1.5)
        var kitchen = Kitchen(floor: floor.id, room: room.id)
        kitchen.wishes.hasWasher = true
        let walls = try #require(room.boundary.first)
        let plan = try #require(KitchenPlanner(floor, room).plan(kitchen, walls: [walls]))
        #expect(!plan.missing.isEmpty && !plan.missing.contains(.sink))
        #expect(KitchenPlanner(floor, room).plan(walls: []) == nil)
    }

    @Test func offersOtherPlans() throws {
        let (floor, room) = try makeRoom(3.6, 5)
        let planner = KitchenPlanner(floor, room)
        var shown = [try #require(planner.plan())]
        for _ in 0..<3 {
            let next = try #require(planner.another(than: shown))
            #expect(!shown.contains { $0.kitchen.runs == next.kitchen.runs })
            try check(next, floor, room)
            shown.append(next)
        }
    }

    @Test func changesSingleUnits() throws {
        let (floor, room) = try makeRoom(4, 6) {
            try $0.addOpening(.window, at: [3, 0], width: 1, height: 1.1, sill: 1)
        }
        let site = KitchenSite(floor, room, .init())
        let planner = KitchenPlanner(floor, room)
        let wall = try #require(planner.walls().first { site.line(.wall($0))?.windows.isEmpty == false })
        let plan = try #require(planner.plan(walls: [wall]))
        let editor = KitchenEditor(floor, room)
        let row = plan.kitchen.runs[0].lower
        var moved = 0
        for index in row.indices {
            var changes = [
                editor.moving(index, by: 1, run: 0, in: plan.kitchen),
                editor.splitting(index, run: 0, in: plan.kitchen),
            ]
            moved += changes[0] == nil ? 0 : 1
            changes += editor.widths(for: index, run: 0, in: plan.kitchen).map {
                $0 == row[index].width ? nil : editor.resizing(index, to: $0, run: 0, in: plan.kitchen)
            }
            changes += editor.kinds(for: (false, index), run: 0, in: plan.kitchen).map {
                editor.setting($0, at: (false, index), run: 0, in: plan.kitchen)
            }
            for changed in changes.compactMap({ $0 }) {
                #expect(mm(changed.runs[0].length) == mm(plan.kitchen.runs[0].length))
                try check(.init(kitchen: changed, missing: [], cost: 0), floor, room)
            }
        }
        #expect(moved >= 3)
        // A fridge can't go in front of the window.
        let fridge = try #require(row.firstIndex { $0.kind == .fridge(isBuiltIn: true) })
        var kitchen = plan.kitchen
        var (at, steps) = (fridge, 0)
        let way = fridge == 0 || row[0].kind == .filler && fridge == 1 ? 1 : -1
        while let next = editor.moving(at, by: way, run: 0, in: kitchen) {
            (kitchen, at, steps) = (next, at + way, steps + 1)
        }
        let edge = kitchen.runs[0].start + kitchen.runs[0].lower[..<at].reduce(0) { $0 + $1.width }
        #expect(steps < row.count - 2 && (edge + 0.6 <= 2.51 || edge >= 3.49 || edge + 0.6 <= 0.51))
        let wallUnit = try #require(plan.kitchen.runs[0].upper.firstIndex { $0.kind == .wallDoors })
        let glass = try #require(editor.setting(.wallGlass, at: (true, wallUnit), run: 0, in: plan.kitchen))
        #expect(glass.runs[0].upper[wallUnit].kind == .wallGlass)
    }

    @Test func isOneEditAndOneUndo() throws {
        var project = DemoHome.apartment.makeProject()
        let floor = project.building.floors[0]
        let room = try #require(floor.rooms.first { $0.type == .kitchen })
        let empty = project.content
        var kitchen = try #require(KitchenPlanner(floor, room).plan()).kitchen
        project.apply(
            .setKitchen(kitchen.id, kitchen, KitchenBuilder.pieces(of: kitchen, in: floor)), at: .now)
        let built = project.content
        #expect(project.designs[0].kitchens == [kitchen])
        #expect(project.items.allSatisfy { $0.group == kitchen.id } && project.items.count > 10)
        // Another colour changes the pieces and keeps their identities.
        kitchen.style.fronts = Finish(.wood, 0x75503A)
        let before = project.items.map(\.id)
        project.apply(
            .setKitchen(kitchen.id, kitchen, KitchenBuilder.pieces(of: kitchen, in: floor)), at: .now)
        #expect(project.items.map(\.id) == before && project.content != built)
        for target in [built, empty] {
            for edit in project.edits(reaching: target) { project.apply(edit, at: .now) }
            #expect(project.content == target)
        }
        let edit = Edit.setKitchen(kitchen.id, kitchen, [])
        #expect(try JSONDecoder().decode(Edit.self, from: JSONEncoder().encode(edit)) == edit)
    }
}
