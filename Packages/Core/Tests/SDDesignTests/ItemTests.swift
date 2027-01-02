import Foundation
import SDCatalog
import SDCore
import SDDesign
import Testing

private let home = DemoHome.apartment.makeProject().building
private let floor = home.floors[0]
private let living = floor.rooms[0]

private func item(_ id: String, at position: PlanPoint = [2, 2], angle: Double = 0) -> PlacedItem {
    var item = Catalog.item(id)!.placed(on: floor.id, at: position)
    item.angle = angle
    return item
}

private func faces() -> (left: Double, right: Double, top: Double, bottom: Double) {
    let bounds = PlanGeometry.bounds(floor.outline(of: living, .finished))!
    return (bounds.min.x, bounds.max.x, bounds.min.y, bounds.max.y)
}

private func snapped(
    _ moving: PlacedItem, _ others: [PlacedItem] = [], hugging: Bool = false, gap: Double = 0
) -> ItemSnapper.Result {
    var snapper = ItemSnapper(Surroundings(floor, others + [moving], without: [moving.id]))
    snapper.gap = gap
    return snapper.snap(moving, hugsWalls: hugging, reach: 0.12)
}

@Test func anItemGoesIntoTheCorner() {
    let sofa = item("sofa-3", at: [1.2, 0.6])
    let result = snapped(sofa)
    #expect(result.isSnapped)
    #expect(abs(result.item.position.y - sofa.size.z / 2 - faces().top) < 1e-9)
    #expect(abs(result.item.position.x - sofa.size.x / 2 - faces().left) < 1e-9)
    let spaced = snapped(sofa, gap: 0.05)
    #expect(abs(spaced.item.position.y - sofa.size.z / 2 - faces().top - 0.05) < 1e-9)
}

@Test func itemsDontStandInWalls() {
    // The middle is still inside, but most of the sofa would be in the wall.
    let result = snapped(item("sofa-3", at: [0.2, 2.1]))
    #expect(abs(result.item.position.x - result.item.size.x / 2 - faces().left) < 1e-9)
}

@Test func anItemTurnsItsBackToTheWall() {
    let result = snapped(item("sofa-3", at: [0.7, 2.6]), hugging: true)
    #expect((result.item.front - [1, 0]).length < 1e-9)
    #expect(abs(result.item.position.x - result.item.size.z / 2 - faces().left) < 1e-9)
}

@Test func distancesToWallsAreRound() {
    let table = snapped(item("coffee-table", at: [1.613, 1.357])).item
    let gap = table.position.y - table.size.z / 2 - faces().top
    #expect(abs(gap / 0.05 - (gap / 0.05).rounded()) < 1e-6)
}

@Test func itemsLineUpWithEachOther() {
    let sofa = item("sofa-3", at: [2, 1])
    let table = item("coffee-table", at: [2.06, 2])
    let result = snapped(table, [sofa])
    #expect(abs(result.item.position.x - 2) < 1e-9 && !result.guides.isEmpty)
    // Side by side.
    let shelf = item("bookcase", at: [2 + sofa.size.x / 2 + 0.47, 1])
    let beside = snapped(shelf, [sofa]).item
    #expect(abs(beside.position.x - shelf.size.x / 2 - 2 - sofa.size.x / 2) < 0.06)
}

@Test func picturesHangOnWalls() {
    let picture = snapped(item("picture-wide", at: [2, 0.9]))
    #expect(abs(picture.item.position.y - picture.item.size.z / 2 - faces().top) < 1e-9)
    #expect((picture.item.front - [0, 1]).length < 1e-9 && picture.item.elevation > 1)
}

@Test func smallThingsStandOnFurnitureAndMoveWithIt() {
    let board = item("sideboard", at: [2, 2])
    let lamp = snapped(item("table-lamp", at: [2.2, 2]), [board]).item
    #expect(abs(lamp.elevation - board.size.y) < 1e-9)
    #expect(snapped(item("table-lamp", at: [1, 3.5]), [board]).item.elevation == 0)

    var editor = ItemEditor()
    let items = [board, lamp]
    editor.tap(board.id, in: items)
    let started = editor.beginMove(board.id, at: [2, 2], in: floor, items)
    #expect(started)
    editor.move(to: [2.5, 2.5], reach: 0.05)
    let moved = editor.end()
    #expect(moved.count == 2)
    let (a, b) = (moved.first { $0.id == board.id }!, moved.first { $0.id == lamp.id }!)
    #expect(((b.position - a.position) - (lamp.position - board.position)).length < 1e-9)
}

@Test func groupsAreSelectedTogetherAndLockedItemsStay() {
    var (a, b, c) = (item("sofa-3"), item("coffee-table", at: [2, 3]), item("bookcase", at: [4, 3]))
    a.group = UUID()
    b.group = a.group
    c.isLocked = true
    var editor = ItemEditor()
    editor.tap(a.id, in: [a, b, c])
    #expect(editor.selection == [a.id, b.id])
    editor.selectsMore = true
    editor.tap(c.id, in: [a, b, c])
    #expect(editor.selection.count == 3)
    let locked = editor.beginMove(c.id, at: c.position, in: floor, [a, b, c])
    #expect(!locked)
    let started = editor.beginMove(a.id, at: a.position, in: floor, [a, b, c])
    #expect(started)
    editor.move(to: a.position + [0.3, 0], reach: 0)
    #expect(editor.end().count == 2)
}

@Test func turningGoesInSteps() {
    let table = item("dining-table-6", at: [2.3, 2.2])
    var editor = ItemEditor()
    editor.select([table.id])
    let started = editor.beginTurn(towards: 0, in: floor, [table])
    #expect(started)
    editor.turn(towards: 0.5)
    #expect(abs(editor.changed[0].angle - .pi / 6) < 1e-9)
    editor.turn(towards: 0.5, isFree: true)
    #expect(abs(editor.changed[0].angle - 0.5) < 1e-9)
}

@Test func furnitureFollowsItsWall() throws {
    // Back against the wall between living room and kitchen, with a picture above.
    let wall = try #require(floor.walls.first { abs($0.start.x - 4.6) < 1e-6 && abs($0.end.x - 4.6) < 1e-6 })
    let sofa = snapped(item("sofa-3", at: [4, 1.8]), hugging: true).item
    let picture = snapped(item("picture-wide", at: [4.4, 1.8])).item
    let table = item("coffee-table", at: [2, 2])
    var changed = home
    let moved = changed.floors[0].moveWall(wall.id, by: 0.3)
    #expect(moved)
    let result = ItemFollower.follow([sofa, picture, table], from: home, to: changed)
    #expect(result.count == 2)
    for item in result {
        let before = item.id == sofa.id ? sofa : picture
        #expect(abs(abs(item.position.x - before.position.x) - 0.3) < 1e-6)
        #expect(item.position.y == before.position.y)
    }
    changed = home
    changed.floors[0] = floor.moved(by: [1, 2], turnedBy: .pi / 2)
    let all = ItemFollower.follow([sofa, picture, table], from: home, to: changed)
    #expect(all.count == 3 && abs(all[0].angle - sofa.angle - .pi / 2) < 1e-9)
}

@Test func resizingKeepsTheBackAtTheWall() {
    let sofa = snapped(item("sofa-3", at: [2.2, 0.6]), hugging: true).item
    let result = ItemArranging.resize(sofa, to: sofa.size * 1.1, in: floor)
    #expect(abs(result.position.y - result.size.z / 2 - faces().top) < 1e-9)
    #expect(result.size.z > sofa.size.z)
    let huge = ItemArranging.resize(sofa, to: [50, 50, 50], in: floor)
    #expect(huge.size == Catalog.item("sofa-3")!.largest)
}

@Test func arrangingAndCopying() {
    let items = [item("bookcase", at: [1, 1]), item("sofa-3", at: [2.5, 2]), item("bookcase", at: [6, 3])]
    let backs = ItemArranging.lineUp(items, .backs).map { $0.position.y - $0.size.z / 2 }
    #expect(backs.allSatisfy { abs($0 - backs[0]) < 1e-9 })
    let spaced = ItemArranging.spaceEvenly(items)
    let gaps = [(0, 1), (1, 2)].map { a, b in
        spaced[b].position.x - spaced[b].size.x / 2 - spaced[a].position.x - spaced[a].size.x / 2
    }
    #expect(abs(gaps[0] - gaps[1]) < 1e-9 && spaced[0] == items[0])
    let chair = item("dining-chair-wood", at: [2, 2])
    let copy = ItemArranging.duplicate([chair], in: floor, all: [chair])
    #expect(copy.count == 1 && copy[0].id != chair.id && !copy[0].overlaps(chair))
}

/// Everything in the catalog finds a free place in an empty home.
@Test func everyItemFindsAPlace() {
    let spots = ItemSpots(floor, [])
    for entry in Catalog.items where entry.size.max() < 2.6 && !entry.rooms.isSubset(of: [.balcony]) {
        guard let room = spots.room(for: entry) else { continue }
        let placed = spots.place(entry, in: room)
        let outline = floor.outline(of: room, .finished)
        let corners = placed.footprint.map { $0 + (placed.position - $0) * 0.02 }
        #expect(corners.allSatisfy { PlanGeometry.contains(outline, $0) }, "\(entry.id) in \(room.name)")
        #expect(placed.heights.upperBound <= room.finishedHeight + 1e-6, "\(entry.id)")
    }
}

@Test func editsReachAnyContent() {
    var project = DemoHome.apartment.makeProject()
    let start = project.content
    let (a, b) = (item("sofa-3"), item("coffee-table"))
    func go(to target: Project.Content) -> [Edit] {
        let edits = project.edits(reaching: target)
        for edit in edits { project.apply(edit, at: .now) }
        #expect(project.content == target)
        return edits
    }
    project.apply(.changeItems([a, b], removed: []), at: .now)
    let both = project.content
    project.apply(.changeItems([], removed: [a.id]), at: .now)
    // Bringing the first of two back must also bring back their order.
    _ = go(to: both)
    let back = go(to: start)
    #expect(back == [.changeItems([], removed: [a.id, b.id])])
    var other = both
    other.building.floors[0].name = "Changed"
    other.designs.append(Design(name: "Second"))
    other.activeDesign = other.designs[1].id
    _ = go(to: other)
    #expect(project.items.isEmpty)
    _ = go(to: start)
}

@Test func itemsGoToWhatTheyBelongWith() throws {
    var items: [PlacedItem] = []
    func add(_ id: String) -> PlacedItem {
        let placed = ItemSpots(floor, items).place(Catalog.item(id)!, in: living)
        items.append(placed)
        return placed
    }
    let table = add("dining-table-6")
    let chairs = (0..<6).map { _ in add("dining-chair-wood") }
    for chair in chairs {
        #expect(chair.front.dot(table.position - chair.position) > 0, "Every chair faces the table")
        #expect(chair.overlaps(table))
    }
    for (index, chair) in chairs.enumerated() {
        #expect(!chairs[..<index].contains { $0.overlaps(chair) })
    }
}

@Test func demoHomesAreFurnished() {
    for demo in DemoHome.allCases {
        let project = demo.makeFurnishedProject()
        #expect(project.items.count > 20 && Set(project.items.map(\.id)).count == project.items.count)
        // Nothing stands in anything else, apart from chairs under tables and what is built in.
        let standing = project.items.filter {
            $0.mount == .floor && $0.catalogItem?.isRug == false && $0.catalogItem?.category != .seating
        }
        for (index, item) in standing.enumerated() {
            let hit = standing[..<index].first { $0.floor == item.floor && $0.overlaps(item) }
            #expect(hit == nil, "\(demo): \(item.name) in \(hit?.name ?? "")")
        }
    }
}
