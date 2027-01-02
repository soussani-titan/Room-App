import Foundation
import SDCatalog
import SDCore
import SDExport
import SDParametric
import Testing

@testable import SDDesign

/// Furniture that is built to measure.
struct BuiltInTests {
    private func makeRoom(
        _ width: Double = 3.4, _ depth: Double = 4.2, change: (inout Floor) throws -> Void = { _ in }
    ) throws -> (Floor, Room) {
        var floor = try FloorBuilder().build(
            name: "Floor", rooms: [.init("Bedroom", .bedroom, x: 0...width, y: 0...depth)])
        try change(&floor)
        return (floor, floor.rooms[0])
    }

    /// Set `BUILTINS` to a folder to look at every kind.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BUILTINS"] != nil), arguments: BuiltIn.allCases)
    func savePictures(_ kind: BuiltIn) throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["BUILTINS"]))
        let (floor, room) = try makeRoom(3.9)
        var draft = try #require(BuiltInDraft(kind, floor, room))
        for (name, isOpen) in [("closed", false), ("open", true)] {
            draft.edit { $0.change { $0.isShownOpen = isOpen } }
            let picture = Portrait(camera: .init(turn: 0.45, lift: 0.25), side: 500, hasShadow: false)
                .draw([draft.item], facing: draft.item.angle).trimmed
            try PNGWriter.write(width: picture.width, height: picture.height, pixels: picture.pixels)
                .write(to: folder.appending(path: "\(kind)-\(name).png"))
        }
    }

    // MARK: Editing

    private func check(_ editor: CabinetEditor, _ place: SourceLocation = #_sourceLocation) {
        let columns = editor.cabinet.columns
        #expect(abs(columns.reduce(0) { $0 + $1.width } - editor.size.x) < 1e-9, sourceLocation: place)
        #expect(
            columns.allSatisfy { $0.width >= CabinetEditor.narrowest - 1e-6 || columns.count == 1 },
            sourceLocation: place)
        for column in columns {
            #expect(
                abs(column.rows.reduce(0) { $0 + $1.height } - editor.innerHeight) < 1e-9,
                sourceLocation: place)
            #expect(column.rows.allSatisfy { $0.height > 0.02 }, sourceLocation: place)
            #expect(column.rows.dropLast().allSatisfy { $0.fill != .space }, sourceLocation: place)
        }
    }

    /// Long chains of random changes never break the sums.
    @Test(arguments: BuiltIn.allCases) func alwaysAddsUp(_ kind: BuiltIn) throws {
        var random = SeededGenerator(seed: UInt64(kind.rawValue.count) * 977)
        let size = SIMD3(2.713, 2.457, 0.6)
        var editor = CabinetEditor(kind.cabinet(size), size: size)
        check(editor)
        for _ in 0..<400 {
            let column = Int.random(in: 0..<editor.cabinet.columns.count, using: &random)
            let row = Int.random(in: 0..<editor.cabinet.columns[column].rows.count, using: &random)
            let cell = CabinetEditor.Cell(column: column, row: row)
            switch Int.random(in: 0..<9, using: &random) {
            case 0: editor.setColumns(Int.random(in: 0...8, using: &random))
            case 1: editor.setWidth(Double.random(in: 0.05...2, using: &random), of: column)
            case 2: editor.divide(cell)
            case 3: editor.remove(cell)
            case 4: editor.setHeight(Double.random(in: 0.01...2, using: &random), of: cell)
            case 5:
                if let fill = editor.fills(for: cell).randomElement(using: &random) {
                    editor.setFill(fill, at: cell)
                }
            case 6:
                let inside = BuiltIn.Inside.allCases.randomElement(using: &random)!
                editor.setRows(inside.rows(editor.innerHeight), of: column)
            case 7:
                editor.resize(to: [
                    Double.random(in: 1.5...3.5, using: &random),
                    Double.random(in: 1.9...2.7, using: &random),
                    0.5,
                ])
            default: editor.change { $0.doors = [nil, .hinged, .sliding].randomElement(using: &random)! }
            }
            check(editor)
        }
    }

    @Test func givesExactlyWhatIsAskedFor() {
        var editor = CabinetEditor(
            .grid(3, [.init(.open), .init(.open), .init(.drawer, 0.5)], base: .none), size: [2.4, 2, 0.4])
        editor.setWidth(1, of: 0)
        #expect(editor.cabinet.columns.map(\.width) == [1, 0.7, 0.7])
        editor.setWidth(0.5, of: 2)
        #expect(abs(editor.cabinet.columns[2].width - 0.5) < 1e-9)
        #expect(abs(editor.cabinet.columns[0].width - 1.1) < 1e-9)
        let drawer = CabinetEditor.Cell(column: 0, row: 2)
        editor.setHeight(0.25, of: drawer)
        #expect(abs(editor.row(at: drawer)!.height - 0.25) < 1e-9)
        // A lower cabinet keeps its drawers.
        editor.resize(to: [2.4, 1.6, 0.4])
        #expect(abs(editor.row(at: drawer)!.height - 0.25) < 1e-9)
        #expect(editor.canRemove(drawer) && !editor.fills(for: .init(column: 0, row: 0)).contains(.space))
        editor.divide(.init(column: 0, row: 0))
        #expect(editor.cabinet.columns[0].rows.count == 4)
        editor.remove(.init(column: 0, row: 3))
        #expect(editor.cabinet.columns[0].rows.map(\.fill) == [.open, .open, .open])
    }

    // MARK: Placing

    @Test(arguments: BuiltIn.allCases) func standsAtAWall(_ kind: BuiltIn) throws {
        let (floor, room) = try makeRoom {
            try $0.addOpening(.door, at: [0, 0.7], width: 0.8, height: 2.05)
            try $0.addOpening(.window, at: [1.7, 4.2], width: 1.4, height: 1.2, sill: 0.9)
        }
        let draft = try #require(BuiltInDraft(kind, floor, room))
        let item = draft.item
        #expect(draft.space != nil && !draft.canUndo)
        #expect(item.size.y <= room.finishedHeight - 0.009)
        let outline = floor.outline(of: room, .finished)
        for corner in item.footprint {
            #expect(PlanGeometry.contains(outline, corner + (item.position - corner).normalized * 0.01))
        }
        #expect(!item.contains([0.4, 0.7]))
        if item.size.y > 1 { #expect(!item.contains([1.7, 4]), "in front of the window") }
        // The way it is meant to be used: what the catalog says is what one gets.
        #expect(item.catalogItem?.name.isEmpty == false && item.elevation == 0)
    }

    @Test func fillsAnAlcove() throws {
        // 1.83 m wide between a pillar and the wall
        let floor = try FloorBuilder().build(
            name: "Floor", rooms: [.init("Closet", .bedroom, x: 0...1.83, y: 0...4)])
        let room = floor.rooms[0]
        let draft = try #require(BuiltInDraft(.wardrobe, floor, room))
        let space = try #require(draft.space)
        #expect(space.isAlcove && draft.fillsSpace)
        #expect(abs(space.length - draft.item.size.x - 2 * BuiltInDraft.tolerance) < 0.002)
    }

    @Test func avoidsOtherFurniture() throws {
        let (floor, room) = try makeRoom(6, 2)
        let first = try #require(BuiltInDraft(.sideboard, floor, room)).item
        let second = try #require(BuiltInDraft(.sideboard, floor, room, among: [first])).item
        #expect(!first.overlaps(second))
    }

    @Test func keepsItsEndAndItsBackWhenResized() throws {
        let (floor, room) = try makeRoom(5, 4)
        var draft = try #require(BuiltInDraft(.shelves, floor, room))
        let wall = try #require(draft.spaces.max { $0.length < $1.length })
        draft.move(to: wall)
        func ends() -> (left: Double, right: Double, back: Double) {
            let middle = draft.item.along.dot(draft.item.position)
            let half = draft.item.size.x / 2
            return (
                middle - half, middle + half,
                draft.item.front.dot(draft.item.position) - draft.item.size.z / 2
            )
        }
        let start = ends()
        draft.setWidth(1.5)
        #expect(abs(ends().left - start.left) < 1e-6 && abs(draft.item.size.x - 1.5) < 1e-9)
        draft.setDepth(0.5)
        draft.edit {
            $0.change {
                $0.doors = .hinged
                $0.handle = .bar
            }
        }
        #expect(abs(ends().back - start.back) < 1e-6)
        #expect(abs(draft.item.size.z - 0.5 - Cabinet.handleDepth) < 1e-9 && draft.editor.size.z == 0.5)
        draft.setWidth(99)
        #expect(draft.fillsSpace)
        draft.setHeight(99)
        #expect(abs(draft.item.size.y - room.finishedHeight + 0.01) < 0.002)
        var steps = 0
        while draft.canUndo {
            draft.undo()
            steps += 1
        }
        #expect(steps == 5 && abs(ends().right - start.right) < 1e-6)
    }

    @Test func changesCabinetsOfTheCatalog() throws {
        let (floor, _) = try makeRoom(6, 5)
        var count = 0
        for entry in Catalog.items {
            let item = entry.placed(on: floor.id, at: [3, 2.5])
            guard let draft = BuiltInDraft(changing: item, in: floor) else { continue }
            count += 1
            check(draft.editor)
            #expect(draft.item.size == item.size && draft.item.position == item.position, "\(entry.name)")
        }
        #expect(count > 25)
        let sofa = try #require(Catalog.items.first { $0.category == .seating })
        #expect(BuiltInDraft(changing: sofa.placed(on: floor.id, at: [3, 2.5]), in: floor) == nil)
    }

    @Test func doorsLeaveNoFrontsBehindThem() throws {
        let size = SIMD3(2.4, 2.4, 0.4)
        var editor = CabinetEditor(BuiltIn.mediaWall.cabinet(size), size: size)
        editor.setDoors(.sliding)
        let fills = Set(editor.cabinet.columns.flatMap { $0.rows.map(\.fill) })
        #expect(fills == [.open, .drawer])
        check(editor)
    }

    /// Parts that are added get a colour that suits the rest, and every part can be painted.
    @Test func newPartsHaveColors() throws {
        let (floor, room) = try makeRoom()
        var draft = try #require(BuiltInDraft(.shelves, floor, room))
        #expect(!draft.slots.contains(.handles))
        draft.edit {
            $0.setDoors(.hinged)
            $0.change { $0.handle = .bar }
        }
        #expect(draft.slots.contains(.handles) && draft.slots.contains(.front))
        let bookcase = try #require(Catalog.item("bookcase")).placed(on: floor.id, at: [1.5, 2])
        var other = try #require(BuiltInDraft(changing: bookcase, in: floor))
        other.edit { $0.setDoors(.hinged) }
        let gray = Finish(.lacquer, 0xC8C8C8)
        for slot in other.slots { #expect(other.item.finish(slot) != gray, "\(slot)") }
        #expect(other.item.finish(.front) == other.item.finish(.body))
        other.paint(.front, Finish(.lacquer, 0x2D4763), about: "front")
        other.paint(.front, Finish(.lacquer, 0x2D4764), about: "front")
        other.undo()
        #expect(other.item.finish(.front) == other.item.finish(.body))
    }

    @Test func findsTheRightRoom() {
        let floor = DemoHome.apartment.makeProject().building.floors[0]
        #expect(BuiltIn.wardrobe.room(in: floor)?.type == .bedroom)
        #expect(BuiltIn.mediaWall.room(in: floor)?.type == .living)
    }

    @Test func findsNoPlaceInATinyRoom() throws {
        let (floor, room) = try makeRoom(0.5, 0.5)
        #expect(BuiltInDraft(.wardrobe, floor, room) == nil)
    }
}
