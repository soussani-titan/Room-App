import SDCatalog
import SDCore
import Testing

@testable import SDDesign

/// Going back and forth while planning a kitchen.
struct KitchenDraftTests {
    private func makeRoom(_ width: Double = 3.6, _ depth: Double = 4) throws -> (Floor, Room) {
        let floor = try FloorBuilder().build(
            name: "Floor", rooms: [.init("Kitchen", .kitchen, x: 0...width, y: 0...depth)])
        return (floor, floor.rooms[0])
    }

    @Test func plansAgainOnlyWhenNeeded() throws {
        let (floor, room) = try makeRoom()
        var draft = KitchenDraft(floor, room)
        let first = draft.kitchen
        #expect(!draft.isEmpty && !draft.canUndo && draft.state.missing.isEmpty)
        #expect(draft.usedWalls == first.walls)

        let editor = KitchenEditor(floor, room)
        let index = try #require(
            first.runs[0].lower.indices.first { editor.splitting($0, run: 0, in: first) != nil })
        draft.edit(editor.splitting(index, run: 0, in: first))
        let edited = draft.kitchen
        #expect(edited.runs != first.runs && draft.state.isEdited)

        draft.change { $0.style.fronts = Finish(.wood, 0x75503A) }
        #expect(draft.kitchen.runs == edited.runs && draft.state.isEdited)
        draft.change { $0.style.fronts = Finish(.wood, 0x75503A) }
        draft.change { $0.style.depth = 0.5 }
        #expect(draft.kitchen.style.depth == 0.5 && !draft.state.isEdited)
        draft.change { $0.wishes.hasPantry = true }
        #expect(draft.kitchen.runs.flatMap(\.lower).contains { $0.kind == .pantry })

        for _ in 0..<2 { draft.undo() }
        #expect(draft.kitchen.runs == edited.runs && draft.kitchen.style.fronts.material == .wood)
        for _ in 0..<2 { draft.undo() }
        #expect(draft.kitchen == first && !draft.canUndo)
        // Dragging through colours is one change.
        for hex: UInt32 in [0x111111, 0x222222, 0x333333] {
            draft.change(about: "fronts") { $0.style.fronts = Finish(.lacquer, hex) }
        }
        #expect(draft.kitchen.style.fronts.tint == Tint(0x333333))
        draft.undo()
        #expect(draft.kitchen == first && !draft.canUndo)
        draft.undo()
        #expect(draft.kitchen == first)
    }

    @Test func goesThroughLayoutsAndStartsOver() throws {
        let (floor, room) = try makeRoom()
        var draft = KitchenDraft(floor, room)
        var seen = [draft.kitchen.runs]
        for _ in 0..<20 {
            draft.showAnother()
            if draft.kitchen.runs == seen[0] { break }
            #expect(!seen.contains(draft.kitchen.runs))
            seen.append(draft.kitchen.runs)
        }
        #expect(seen.count > 2 && draft.kitchen.runs == seen[0])
        // A layout stays when only its looks or heights change.
        draft.showAnother()
        #expect(draft.kitchen.runs == seen[1])
        draft.change { $0.style.worktop = Finish(.stone, 0x333333) }
        draft.change { $0.style.wallHeight = 0.9 }
        #expect(draft.kitchen.runs.map(\.lower) == seen[1].map(\.lower))
        draft.showAnother()
        #expect(draft.kitchen.style.wallHeight == 0.9 && draft.kitchen.style.worktop.material == .stone)
        #expect(draft.kitchen.runs.map(\.lower) != seen[1].map(\.lower))
    }

    @Test func choosesWalls() throws {
        let (floor, room) = try makeRoom()
        var draft = KitchenDraft(floor, room)
        #expect(draft.possibleWalls.count == 4)
        draft.choose([draft.possibleWalls[0]])
        #expect(draft.kitchen.walls == [draft.possibleWalls[0]])
        draft.toggle(draft.possibleWalls[1])
        #expect(Set(draft.kitchen.walls) == Set(draft.possibleWalls[0...1]))
        draft.toggle(draft.possibleWalls[0])
        draft.toggle(draft.possibleWalls[1])
        // Without any wall the planner chooses again.
        #expect(draft.state.walls == nil && !draft.isEmpty)
    }

    @Test func keepsTrackOfTheSelectedUnit() throws {
        let (floor, room) = try makeRoom(4.2)
        var start = KitchenDraft(floor, room)
        start.change { $0.wishes.oven = .tower }
        var (moves, sizes, splits) = (0, 0, 0)
        for (run, row) in start.kitchen.runs.enumerated() {
            for index in row.lower.indices {
                let selection = KitchenDraft.Selection(
                    run: run, position: .init(isUpper: false, index: index))
                guard let choices = start.choices(for: selection) else { continue }
                #expect(choices.unit == row.lower[index])
                for (step, isPossible) in [(-1, choices.canMoveLeft), (1, choices.canMoveRight)] {
                    var draft = start
                    let now = draft.move(selection, by: step)
                    #expect((now != selection) == isPossible)
                    #expect((draft.kitchen != start.kitchen) == isPossible)
                    #expect(draft.choices(for: now)?.unit == choices.unit)
                    moves += isPossible ? 1 : 0
                }
                if choices.canSplit {
                    var draft = start
                    draft.split(selection)
                    #expect(draft.kitchen.runs[run].lower.count == row.lower.count + 1)
                    splits += 1
                    // Both halves can now take space from each other.
                    for part in [index, index + 1] {
                        let half = KitchenDraft.Selection(
                            run: run, position: .init(isUpper: false, index: part))
                        let before = try #require(draft.choices(for: half))
                        for width in before.widths where width != before.unit.width {
                            var changed = draft
                            let now = changed.resize(half, to: width)
                            #expect(changed.choices(for: now)?.unit == .init(before.unit.kind, width))
                            sizes += 1
                        }
                    }
                }
                for kind in choices.kinds {
                    var draft = start
                    draft.set(kind, at: selection)
                    #expect(draft.choices(for: selection)?.unit == .init(kind, choices.unit.width))
                }
            }
        }
        #expect(moves > 3 && sizes > 0 && splits > 0, "\(moves) \(sizes) \(splits)")
        let hanging = try #require(start.kitchen.runs[0].upper.firstIndex { $0.kind == .wallDoors })
        let upper = KitchenDraft.Selection(run: 0, position: .init(isUpper: true, index: hanging))
        #expect(start.choices(for: upper)?.widths.isEmpty == true)
        #expect(start.choices(for: .init(run: 9, position: upper.position)) == nil)
    }

    @Test func saysWhenNothingFits() throws {
        let (floor, room) = try makeRoom(0.8, 0.8)
        var draft = KitchenDraft(floor, room)
        #expect(draft.isEmpty && !draft.state.missing.isEmpty && draft.possibleWalls.isEmpty)
        draft.change { $0.style.fronts = Finish(.wood, 0x75503A) }
        draft.showAnother()
        #expect(draft.isEmpty && draft.kitchen.style.fronts.material == .wood)
    }

    @Test(arguments: DemoHome.allCases) func opensAnEarlierKitchen(_ home: DemoHome) throws {
        let project = home.makeFurnishedProject()
        let kitchen = try #require(project.kitchens.first)
        let floor = try #require(project.building.floors.first { $0.id == kitchen.floor })
        let room = try #require(floor.rooms.first { $0.id == kitchen.room })
        let draft = KitchenDraft(floor, room, changing: kitchen)
        #expect(draft.kitchen == kitchen && !draft.isOutdated && !draft.canUndo)

        for extra in Kitchen.Wishes.Extra.allCases {
            var changed = KitchenDraft(floor, room)
            changed.change { $0.wishes.extra = extra }
            #expect(!KitchenDraft(floor, room, changing: changed.kitchen).isOutdated)
        }
    }

    @Test func plansAgainInAChangedRoom() throws {
        let (floor, room) = try makeRoom(3.6)
        let kitchen = KitchenDraft(floor, room).kitchen
        var smaller = floor
        let wall = try #require(
            floor.walls.first { wall in
                kitchen.runs.contains {
                    if case .wall(let edge) = $0.place { edge.wall == wall.id } else { false }
                }
            })
        // A door in the middle of the row
        try smaller.addOpening(.door, at: (wall.start + wall.end) / 2, width: 0.9, height: 2.05)
        let draft = KitchenDraft(smaller, smaller.rooms[0], changing: kitchen)
        #expect(draft.isOutdated && draft.kitchen.runs != kitchen.runs)
        #expect(draft.kitchen.id == kitchen.id && draft.kitchen.style == kitchen.style)
    }

    @Test func findsFurnitureInTheWay() throws {
        let (floor, room) = try makeRoom()
        let kitchen = KitchenDraft(floor, room).kitchen
        let pieces = KitchenBuilder.pieces(of: kitchen, in: floor)
        let sink = try #require(pieces.first { $0.catalogID == "fitted-sink" })
        func item(_ id: String, at point: PlanPoint) throws -> PlacedItem {
            try #require(Catalog.item(id)).placed(on: floor.id, at: point)
        }
        let fridge = try item("fridge-60", at: sink.position)
        var locked = try item("fridge-60", at: sink.position)
        locked.isLocked = true
        let middle = PlanGeometry.labelPoint(in: floor.outline(of: room, .finished))
        let table = try item("dining-table-4", at: middle)
        #expect(
            Kitchen.inTheWay(of: pieces, among: pieces + [fridge, locked, table]).map(\.id) == [fridge.id])
    }
}
