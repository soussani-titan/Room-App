import Foundation
import SDCatalog
import SDCore
import Testing

@testable import SDDesign

/// Takes a while to furnish, so once is enough.
private let furnished = DemoHome.apartment.makeFurnishedProject()

extension Project {
    fileprivate mutating func make(_ edit: Edit?) throws { apply(try #require(edit), at: .now) }
}

@Test func aCopiedDesignChangesOnItsOwn() throws {
    var project = furnished
    let original = project.designs[0]
    try project.make(project.addingDesign(copying: original.id, named: project.nextDesignName))
    #expect(project.designs.map(\.name) == ["Design 1", "Design 2"])
    #expect(project.activeDesign == project.designs[1].id && project.items == original.items)
    #expect(project.nextDesignName == "Design 3")

    try project.make(.changeItems([], removed: [original.items[0].id]))
    #expect(project.designs[0] == original && project.items.count == original.items.count - 1)

    // Showing another one is a small edit, and undo can do it too.
    var target = project.content
    target.activeDesign = original.id
    #expect(project.edits(reaching: target) == [.showDesign(original.id)])
    try project.make(.showDesign(original.id))
    #expect(project.items == original.items)
    try project.make(.showDesign(UUID()))
    #expect(project.activeDesign == original.id)
}

@Test func designsAreRenamedAndDeletedButNeverTheLast() throws {
    var project = furnished
    let first = project.activeDesign
    #expect(project.deletingDesign(first) == nil)
    try project.make(project.addingDesign(copying: nil, named: "Empty"))
    let second = project.activeDesign
    #expect(project.items.isEmpty)
    #expect(project.renamingDesign(second, to: "Empty") == nil)
    try project.make(project.renamingDesign(second, to: "Design 3"))
    #expect(project.nextDesignName == "Design 4")
    try project.make(project.deletingDesign(second))
    #expect(project.activeDesign == first && project.designs.count == 1)
}

@Test func aDeletedRoomTakesItsFurnitureFromEveryDesign() throws {
    var project = furnished
    let gone = project.items[0].id
    #expect(project.deletingItems { $0.id == gone } == .changeItems([], removed: [gone]))
    #expect(project.deletingItems { _ in false } == nil)
    try project.make(project.addingDesign(copying: project.activeDesign, named: "B"))
    try project.make(project.deletingItems { $0.id == gone })
    #expect(project.designs.count == 2)
    #expect(!project.designs.contains { $0.items.contains { $0.id == gone } })
}

@Test func comparingTellsWhatIsDifferent() throws {
    var project = furnished
    let first = project.designs[0]
    try project.make(project.addingDesign(copying: first.id, named: "B"))
    var same = DesignComparison(project, first, project.designs[1])
    #expect(same.differences.isEmpty && same.first == same.second)
    #expect(same.first.freeFloor > 25 && same.first.freeFloor < project.building.area)

    let sofa = try #require(project.items.first { $0.catalogID.hasPrefix("sofa") })
    var moved = sofa
    moved.position.x += 0.3
    let bed = try #require(project.items.first { $0.catalogID.hasPrefix("bed") })
    var red = bed
    red.colors[.bedding] = Tint(0xFF0000)
    let chairs = project.items.filter { $0.catalogID.contains("chair") }.prefix(2)
    let lamp = try #require(Catalog.item("floor-lamp")).placed(on: sofa.floor, at: sofa.position)
    try project.make(.changeItems([moved, red, lamp], removed: chairs.map(\.id)))
    let room = try #require(project.building.floors[0].room(at: bed.position))
    var look = RoomSurfaces(id: room.id)
    look.floor = Coverings.items(.carpet, for: .floor).first?.covering
    try project.make(.setSurfaces(room.id, look))

    let found = DesignComparison(project, first, project.designs[1])
    #expect(found.differences.filter { $0.kind == .onlyFirst }.reduce(0) { $0 + $1.count } == 2)
    #expect(found.differences.filter { $0.kind == .onlySecond }.map(\.name) == [lamp.name])
    #expect(found.differences.filter { $0.kind == .moved }.map(\.name) == [sofa.name])
    #expect(found.differences.filter { $0.kind == .changed }.map(\.name) == [bed.name])
    #expect(found.differences.filter { $0.kind == .covered }.map(\.name) == [room.name])
    #expect(found.first.pieces == found.second.pieces + 1)
    #expect(found.first.marks[sofa.floor]?.count == 4 && found.second.marks[sofa.floor]?.count == 3)

    // In one room only.
    same = DesignComparison(project, first, project.designs[1], in: room.id)
    #expect(same.differences.map(\.kind) == [.changed, .covered])
    #expect(same.first.freeFloor < project.building.floors[0].area(of: room))
}

@Test func theSameThingInTwoDesignsIsRecognized() throws {
    var project = furnished
    let floor = project.building.floors[0].id
    let sofa = try #require(Catalog.item("sofa-3"))
    let (a, b) = (sofa.placed(on: floor, at: [1, 1]), sofa.placed(on: floor, at: [1, 1]))
    let far = sofa.placed(on: floor, at: [3, 2])
    project.designs = [Design(name: "A", items: [far, a]), Design(name: "B", items: [b])]
    let result = DesignComparison(project, project.designs[0], project.designs[1])
    #expect(result.differences.map(\.kind) == [.onlyFirst], "The one in the same place is the same")
}
