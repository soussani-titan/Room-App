import SDCore
import SDDesign
import Testing

private let floor = DemoHome.apartment.makeProject().building.floors[0]

private func result<T>(_ value: T) -> T { value }

private func tapped(_ point: PlanPoint) -> PlanEditor {
    var editor = PlanEditor()
    editor.tap(at: point, in: floor, surface: .raw, reach: 0.25)
    return editor
}

@Test func draggingASelectedWallMovesIt() throws {
    var editor = tapped([4.6, 1])  // Between living room and kitchen.
    guard case .wall(let id) = editor.selection else {
        Issue.record("No wall selected")
        return
    }
    #expect(tapped([2, 2]).selection == .room(floor.rooms[0].id))
    let before = floor.area(of: floor.rooms[0])
    let started = editor.beginDrag(at: [4.65, 1.5], in: floor, reach: 0.25)
    #expect(started)
    editor.moveDrag(to: [4.9, 1.9], in: floor, surface: .raw, reach: 0.25)
    #expect(abs(abs(editor.dragDistance ?? 0) - 0.25) < 1e-9)
    // Way past the next wall: the wall stops instead of breaking the home.
    editor.moveDrag(to: [40, 1.9], in: floor, surface: .raw, reach: 0.25)
    let result = editor.endDrag(in: floor)
    let moved = try #require(result)
    #expect(abs(moved.area(of: moved.rooms[0]) - before - 0.25 * 4.19) < 0.05)
    #expect(moved.wall(id) != nil)
    #expect(editor.preview == nil && editor.selection == .wall(id))
}

@Test func aTouchBesideTheSelectionSlidesThePlan() {
    var editor = tapped([4.6, 1])
    let hit = editor.beginDrag(at: [2, 2], in: floor, reach: 0.25)
    #expect(!hit)
    var nothing = PlanEditor()
    let started = nothing.beginDrag(at: [4.6, 1], in: floor, reach: 0.25)
    #expect(!started, "Only a selected wall moves, so browsing can't change the home")
    let result = nothing.endDrag(in: floor)
    #expect(result == nil)
}

@Test func wallsLineUpWithOthers() throws {
    let floor = try FloorBuilder().build(
        name: "F",
        rooms: [
            .init("A", .living, x: 0...4, y: 0...3), .init("B", .living, x: 4...8, y: 0...3),
            .init("C", .living, x: 0...3, y: 3...6), .init("D", .living, x: 3...8, y: 3...6),
        ])
    var editor = PlanEditor()
    editor.tap(at: [3, 5], in: floor, surface: .raw, reach: 0.25)
    guard case .wall(let id) = editor.selection else {
        Issue.record("No wall selected")
        return
    }
    _ = editor.beginDrag(at: [3, 5], in: floor, reach: 0.25)
    editor.moveDrag(to: [3.5, 5], in: floor, surface: .raw, reach: 0.25)
    #expect(editor.snaps == 0)
    for x in [3.97, 3.98, 4.02] { editor.moveDrag(to: [x, 5], in: floor, surface: .raw, reach: 0.25) }
    #expect(editor.snaps == 1, "One tick per snap, not one per movement")
    #expect(abs((editor.preview?.wall(id)?.start.x ?? 0) - 4) < 1e-6)
}

@Test func openingsSlideAlongTheirWall() throws {
    var editor = tapped([2.3, 0])
    guard case .opening(let id) = editor.selection else {
        Issue.record("No window selected")
        return
    }
    _ = editor.beginDrag(at: [2.5, 0.05], in: floor, reach: 0.25)
    editor.moveDrag(to: [2.8, 1], in: floor, surface: .raw, reach: 0.25)
    let result = editor.endDrag(in: floor)
    let moved = try #require(result)
    #expect(abs(moved.opening(id)!.center - floor.opening(id)!.center - 0.3) < 0.011)
}

@Test func theRulerMeasuresBetweenSurfaces() {
    var editor = PlanEditor()
    editor.use(.measure)
    editor.tap(at: [0.1, 2.9], in: floor, surface: .raw, reach: 0.25)
    #expect(editor.ruler?.length == nil)
    editor.tap(at: [4.5, 2.8], in: floor, surface: .raw, reach: 0.25)
    #expect(abs((editor.ruler?.length ?? 0) - 4.39) < 1e-9, "Straight across, wall to wall")
    let started = editor.beginDrag(at: [0.2, 2.9], in: floor, reach: 0.25)
    #expect(started)
    editor.moveDrag(to: [0.1, 0.1], in: floor, surface: .raw, reach: 0.25)
    let result = editor.endDrag(in: floor)
    #expect(result == nil, "Measuring never changes the home")
    editor.tap(at: [2, 2], in: floor, surface: .raw, reach: 0.25)
    #expect(editor.ruler?.end == nil, "A third tap starts over")
    editor.use(.select)
    #expect(editor.ruler == nil)
}

@Test func theSelectionGoesWithItsObject() {
    var editor = tapped([4.6, 1])
    editor.refresh(for: floor)
    #expect(editor.selection != nil)
    editor.refresh(for: Floor(name: "Empty"))
    #expect(editor.selection == nil)
}

@Test func openingsCanBePlacedExactly() throws {
    var floor = floor
    let window = try #require(floor.walls.flatMap(\.openings).first { $0.width == 2.4 })
    let before = try #require(floor.cornerDistance(of: window.id))
    let placed = floor.setCornerDistance(of: window.id, 0.5, fromStart: before.isFromStart)
    #expect(placed)
    #expect(abs((floor.cornerDistance(of: window.id)?.distance ?? 0) - 0.5) < 1e-9)
    let tooFar = floor.setCornerDistance(of: window.id, 4, fromStart: true)
    #expect(!tooFar)
}

@Test func sidesAreNamedAsOnThePlan() {
    let sides = floor.sides(of: floor.rooms[1]).map(Floor.position)
    #expect(Set(sides) == [.top, .right, .bottom, .left])
    let top = floor.sides(of: floor.rooms[1]).first { Floor.position(of: $0) == .top }
    #expect((top?.start.y ?? 9) < 1)
}

@Test func everythingSelectedOrMeasuredIsDrawn() {
    for point: PlanPoint in [[2, 2], [4.6, 1], [2.3, 0]] {
        #expect(!tapped(point).marks(in: floor, units: .metric).items.isEmpty)
    }
    #expect(PlanEditor().marks(in: floor, units: .metric).items.isEmpty)
    var editor = PlanEditor()
    editor.use(.measure)
    editor.tap(at: [0.1, 2], in: floor, surface: .raw, reach: 0.25)
    editor.tap(at: [4.5, 2], in: floor, surface: .raw, reach: 0.25)
    let texts = editor.marks(in: floor, units: .metric).items.compactMap {
        if case .text(let text) = $0.shape { text.string } else { nil }
    }
    #expect(texts == ["4.39 m"])
}

@Test func aDragDrawsARectangle() throws {
    let floor = DemoHome.apartment.makeProject().building.floors[0]
    var editor = PlanEditor()
    editor.use(.drawRoom)
    // From near the outer corner of the living room, upwards and to the right.
    let corner: PlanPoint = [-0.15, -0.15]
    #expect(result(editor.beginDrag(at: corner + [0.1, 0.05], in: floor, reach: 0.3)))
    editor.moveDrag(to: [1.02, -1.61], in: floor, surface: .raw, reach: 0.3)
    #expect(result(editor.endDrag(in: floor)) == nil)
    #expect(editor.sketch.isClosed)
    #expect((editor.sketch.corners[0] - corner).length < 1e-9)
    #expect((editor.sketch.corners[2] - [1, -1.6]).length < 1e-9, "In steps of 5 cm from the corner")
    #expect(editor.marks(in: floor, units: .metric).items.count == 1 + 4 + 4)
    // A tiny one is an accident.
    #expect(result(editor.beginDrag(at: [-3, -3], in: floor, reach: 0.3)))
    editor.moveDrag(to: [-3.1, -3.1], in: floor, surface: .raw, reach: 0.02)
    _ = editor.endDrag(in: floor)
    #expect(editor.sketch.corners.isEmpty)
}

@Test func tapsDrawAnyShape() {
    let floor = Floor(name: "Ground Floor")
    var editor = PlanEditor()
    editor.use(.drawRoom)
    for point: PlanPoint in [[0, 0], [4.02, 0.1], [3.9, 2.01], [2, 2.1], [2.1, 3.98], [0.1, 4.1]] {
        editor.tap(at: point, in: floor, surface: .raw, reach: 0.2)
    }
    #expect(!editor.sketch.isClosed)
    editor.tap(at: [0.1, -0.1], in: floor, surface: .raw, reach: 0.2)
    #expect(editor.sketch.isClosed)
    let expected: [PlanPoint] = [[0, 0], [4, 0], [4, 2], [2, 2], [2, 4], [0, 4]]
    for (corner, place) in zip(editor.sketch.corners, expected) { #expect((corner - place).length < 1e-9) }
    editor.removeLastCorner()
    #expect(editor.sketch.corners.count == 5 && !editor.sketch.isClosed)
}

@Test func aMovedFloorSnapsToTheOneBelow() throws {
    let home = DemoHome.house.makeProject().building
    let shifted = home.floors[1].moved(by: [1.07, -0.4])
    var editor = PlanEditor()
    editor.use(.moveFloor, below: home.floors[0])
    #expect(result(editor.beginDrag(at: [5, 5], in: shifted, reach: 0.2)))
    editor.moveDrag(to: [3.97, 5.33], in: shifted, surface: .raw, reach: 0.2)
    #expect(editor.snaps == 1)
    let back = try #require(result(editor.endDrag(in: shifted)))
    for (a, b) in zip(back.walls, home.floors[1].walls) { #expect((a.start - b.start).length < 1e-9) }
}
