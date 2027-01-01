import Foundation
import SDCore
import SDDesign
import Testing

@testable import SDParametric

private func close(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ by: Double = 1e-6) -> Bool {
    length(a - b) < by
}

@Test func rulerMeasuresEveryDirection() throws {
    var ruler = SpaceRuler()
    #expect(ruler.lengths == nil)
    ruler.add([1, 0, 1])
    #expect(try #require(ruler.lengths(to: [4, 0, 5])).direct == 5)
    ruler.add([4, 1, 5])
    let lengths = try #require(ruler.lengths)
    #expect(lengths.level == 5)
    #expect(lengths.upright == 1)
    #expect(lengths.isSloped)
    ruler.add([0, 0, 0])
    #expect(ruler.end == nil)
}

@Test func pointsSnapToWhereSurfacesMeet() {
    let floor = FlatSurface(point: [5, 0, 5], normal: [0, 1, 0])
    let wall = FlatSurface(point: [0, 1, 3], normal: [1, 0, 0])
    let slanted = FlatSurface(point: [2, 1, 0], normal: unit([0.05, 0, 1]))
    #expect(close(PointSnapper.snap([2, 0.02, 2], to: [floor, wall], reach: 0.05), [2, 0, 2]))
    #expect(close(PointSnapper.snap([0.03, 0.02, 2], to: [floor, wall], reach: 0.05), [0, 0, 2]))
    let corner = PointSnapper.snap([0.03, 0.02, 0.06], to: [floor, wall, slanted], reach: 0.05)
    for surface in [floor, wall, slanted] { #expect(abs(surface.distance(to: corner)) < 1e-4) }
    #expect(close(PointSnapper.snap([1, 1, 1], to: [floor, wall], reach: 0.05), [1, 1, 1]))
}

@Test func theModelIsMeasuredFromCornerToCorner() throws {
    let building = DemoHome.studio.makeProject().building
    let floor = building.floors[0]
    let parts = HomeScene.parts(for: building).filter { $0.role != .ceiling }
    let room = floor.rooms[0]
    let outline = floor.outline(of: room, .finished)
    let middle = PlanGeometry.labelPoint(in: outline)
    let eye = SIMD3<Double>(middle.x, 1.6, middle.y)
    func aim(_ target: SIMD3<Double>) -> SIMD3<Double>? {
        PointSnapper.hit(
            Ray(origin: eye, direction: unit(target - eye)), parts.map(\.mesh), reach: 0.02)
    }
    // A little beside a corner that is far from any door.
    let corner = try #require(outline.first { ($0 - middle).length > 2.5 })
    let found = try #require(
        aim([corner.x, 0.02, corner.y] + unit([middle.x - corner.x, 0, middle.y - corner.y]) * 0.03))
    #expect(close(found, [corner.x, 0, corner.y], 0.005))
    // In the middle of the floor there is nothing to snap to.
    let free = try #require(aim([middle.x + 0.4, 0, middle.y + 0.3]))
    #expect(close(free, [middle.x + 0.4, 0, middle.y + 0.3], 0.001))
    #expect(
        PointSnapper.hit(Ray(origin: [0, 50, 0], direction: [0, 1, 0]), parts.map(\.mesh), reach: 0.02) == nil
    )
}

@Test func edgesFollowTheBareRooms() throws {
    var floor = DemoHome.studio.makeProject().building.floors[0]
    for index in floor.rooms.indices { floor.rooms[index].floorBuildUp = 0.1 }
    let edges = HomeOverlay.edges(of: floor)
    let heights = edges.positions.map(\.y)
    #expect(abs(try #require(heights.min())) < 0.01)
    #expect(abs(try #require(heights.max()) - 2.7) < 0.01)
    let corner = floor.outline(of: floor.rooms[0])[0]
    let isThere = edges.positions.contains {
        (PlanPoint(x: Double($0.x), y: Double($0.z)) - corner).length < 0.01
    }
    #expect(isThere)
    #expect(HomeOverlay.bareWalls(of: floor).count == floor.walls.count { $0.kind == .solid })
}

@Test func anItemIsMeasuredByItsBox() throws {
    let building = DemoHome.studio.makeProject().building
    let item = PlacedItem(
        catalogID: "sofa-2", floor: building.floors[0].id, position: [2, 2], angle: .pi / 2,
        size: [2, 0.8, 1])
    let place = try #require(ItemScene.places(of: [item], in: building).first)
    let box = ItemScene.box(place)
    let low = box.positions.reduce(box.positions[0]) { pointwiseMin($0, $1) }
    let high = box.positions.reduce(box.positions[0]) { pointwiseMax($0, $1) }
    #expect(close(SIMD3<Double>(high - low), [1, 0.8, 2], 1e-5))
    let hit = PointSnapper.hit(Ray(origin: [2.49, 5, 2.99], direction: [0, -1, 0]), [box], reach: 0.02)
    #expect(close(try #require(hit), [2.5, 0.8, 3], 1e-5))
}
