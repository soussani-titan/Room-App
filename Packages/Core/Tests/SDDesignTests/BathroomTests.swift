import Foundation
import SDCatalog
import SDCore
import SDPlan2D
import Testing

@testable import SDDesign

/// A bathroom of its own with a door and maybe a window.
private func bathroom(
    _ width: Double, _ depth: Double, door: Double, window: Double? = nil, type: RoomType = .bathroom
) throws -> (Floor, Room) {
    var floor = try FloorBuilder().build(
        name: "F", rooms: [.init("Bath", type, x: 0...width, y: 0...depth)])
    try floor.addOpening(.door, at: [door, depth], width: 0.8, height: 2.05)
    if let window { try floor.addOpening(.window, at: [window, 0], width: 0.8, height: 1, sill: 1.1) }
    return (floor, floor.rooms[0])
}

private func problems(_ plan: BathroomPlan, _ floor: Floor, _ others: [PlacedItem] = []) -> [Finding] {
    DesignChecker.findings(on: floor, plan.items + others).filter { $0.severity == .problem }
}

@Test(arguments: [(2.4, 1.9, 0.7), (1.8, 2.7, 1.1), (2.4, 3.2, 1.2), (3.2, 3, 0.8), (1.7, 2.3, 0.7)])
func usualBathroomsHaveSpaceForEverything(size: (Double, Double, Double)) throws {
    let (floor, room) = try bathroom(size.0, size.1, door: size.2, window: size.0 / 2)
    let plans = BathroomPlanner(floor, room, BathroomWishes(for: room, in: floor)).plans()
    let best = try #require(plans.first)
    #expect(best.missing.filter { $0 != .mirror && $0 != .radiator }.isEmpty)
    let wrong = problems(best, floor)
    #expect(wrong.isEmpty, "\(wrong.map { "\($0.title) \($0.value ?? 0)" })")
    for plan in plans {
        for (index, item) in plan.items.enumerated() {
            #expect(item.elevation >= 0 && item.heights.upperBound <= room.finishedHeight)
            #expect(item.footprint.allSatisfy { floor.room(at: $0 + (item.position - $0) * 0.01) != nil })
            for other in plan.items.dropFirst(index + 1) where item.heights.overlaps(other.heights) {
                #expect(!item.overlaps(other, tolerance: 0.005), "\(item.name) and \(other.name)")
            }
        }
    }
    // Every other plan is really another one.
    for (index, plan) in plans.enumerated() {
        for other in plans.dropFirst(index + 1) {
            let moved = other.items.filter { item in
                !plan.items.contains {
                    $0.catalogID == item.catalogID && ($0.position - item.position).length < 0.5
                }
            }
            #expect(!moved.isEmpty)
        }
    }
}

@Test func theToiletStaysAtItsDrain() throws {
    let (floor, room) = try bathroom(2.4, 3.2, door: 1.2)
    for edge in room.boundary {
        var wishes = BathroomWishes(for: room, in: floor)
        wishes.toiletWall = edge
        let plan = try #require(BathroomPlanner(floor, room, wishes).plans().first)
        #expect(plan.places[.toilet]?.wall == edge || plan.missing.contains(.toilet))
        let toilet = plan.items.first { $0.catalogID == "toilet-wall" }
        let side = try #require(floor.side(edge.wall, edge.side, .finished))
        if let toilet { #expect(toilet.front.dot(side.inward) > 0.99) }
    }
}

@Test func anOldToiletShowsWhereTheDrainIs() throws {
    let (floor, room) = try bathroom(2.4, 3.2, door: 1.2)
    #expect(BathroomWishes(for: room, in: floor).toiletWall == nil)
    for side in floor.sides(of: room, .finished) {
        var toilet = try #require(Catalog.item("toilet")).placed(on: floor.id, at: .zero)
        toilet.position = (side.start + side.end) / 2 + side.inward * (toilet.size.z / 2)
        toilet.angle = atan2(-side.inward.x, side.inward.y)
        let wishes = BathroomWishes(for: room, in: floor, among: [toilet])
        #expect(wishes.toiletWall.map(side.edges.contains) == true)
    }
}

@Test func lockedPiecesAndOtherThingsStay() throws {
    let (floor, room) = try bathroom(3.2, 3, door: 0.8)
    let washer = try #require(Catalog.item("washing-machine"))
    var machine = washer.placed(on: floor.id, at: [2.7, 0.45])
    machine.position = [2.75, 0.45]
    var toilet = try #require(Catalog.item("toilet-wall")).placed(on: floor.id, at: [0.43, 1.5])
    toilet.angle = -.pi / 2
    toilet.isLocked = true
    let mirror = try #require(Catalog.item("mirror-round")).placed(on: floor.id, at: [1.5, 0.2])
    let items = [machine, toilet, mirror]
    let wishes = BathroomWishes(for: room, in: floor)
    #expect(BathroomPlanner.replaced(by: wishes, in: room, of: floor, items) == [mirror])
    let plan = try #require(BathroomPlanner(floor, room, wishes, among: items).plans().first)
    #expect(!plan.items.contains { $0.catalogID.hasPrefix("toilet") })
    #expect(problems(plan, floor, [machine, toilet]).isEmpty)
}

@Test func showersFitTheirCorner() throws {
    // Exactly as wide as the shower.
    let (floor, room) = try bathroom(1.3, 3.6, door: 0.65)
    let inside = try #require(floor.sides(of: room, .finished).map(\.length).min())
    var wishes = BathroomWishes()
    wishes.basin = .washbasin
    wishes.basinWidth = 0.4
    wishes.shower = .init(inside, 0.9)
    let plan = try #require(BathroomPlanner(floor, room, wishes).plans().first)
    #expect(plan.items.contains { $0.catalogID == "shower-niche" })

    let (wide, other) = try bathroom(3, 3, door: 1.5)
    wishes.shower = .init(0.9, 0.9)
    for plan in BathroomPlanner(wide, other, wishes).plans() {
        let shower = try #require(plan.items.first { $0.catalogID == "shower-90" })
        // Glass on the free side, not on the wall.
        let glass = shower.along * (shower.isMirrored ? -1 : 1)
        #expect(wide.room(at: shower.position + glass * 0.7)?.id == other.id)
        #expect(PlanGeometry.contains(wide.outline(of: other, .finished), shower.position + glass * 0.7))
    }
}

@Test func aGuestToiletStaysSimple() throws {
    let (floor, room) = try bathroom(1, 1.8, door: 0.5, type: .toilet)
    let plan = try #require(BathroomPlanner(floor, room, BathroomWishes(for: room, in: floor)).plans().first)
    #expect(plan.items.contains { $0.catalogID == "toilet-wall" })
    #expect(!plan.items.contains { $0.shape == .shower(.corner) })
}

/// Set BATHROOMS to a folder to look at the plans.
@Test(.enabled(if: ProcessInfo.processInfo.environment["BATHROOMS"] != nil))
func saveBathrooms() throws {
    let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["BATHROOMS"]))
    var homes = [(String, Floor, Room)]()
    for home in DemoHome.allCases {
        for floor in home.makeProject().building.floors {
            for room in floor.rooms where room.type == .bathroom || room.type == .toilet {
                homes.append(("\(home)-\(room.name)", try #require(floor.keeping([room.id])), room))
            }
        }
    }
    for (index, size) in [(2.4, 1.9, 0.7), (1.8, 2.7, 1.1), (3.2, 3, 0.8), (1.7, 2.3, 0.7)].enumerated() {
        let (floor, room) = try bathroom(size.0, size.1, door: size.2, window: size.0 / 2)
        homes.append(("own-\(index)", floor, room))
    }
    for (name, floor, room) in homes {
        let clock = ContinuousClock()
        var plans: [BathroomPlan] = []
        let time = clock.measure {
            plans = BathroomPlanner(floor, room, BathroomWishes(for: room, in: floor)).plans()
        }
        print(name, time, plans.map { ($0.cost * 100).rounded() / 100 }, plans.map(\.missing))
        for (index, plan) in plans.enumerated() {
            var options = FloorPlan.Options(scale: 90, showsDimensions: index == 0)
            options.items = plan.items
            let bounds = try #require(PlanGeometry.bounds(floor.walls.flatMap { [$0.start, $0.end] }))
            let svg = SVGWriter.svg(
                FloorPlan.drawing(of: floor, options), scale: 90,
                frame: (bounds.min - [0.4, 0.4], bounds.max + [0.4, 0.4]))
            try Data(svg.utf8).write(to: folder.appending(path: "\(name)-\(index).svg"))
        }
    }
}
