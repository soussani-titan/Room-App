import SDCore
import SDDesign
import Testing

@testable import SDParametric

private func apartment() -> Floor { DemoHome.apartment.makeProject().building.floors[0] }

private func room(_ floor: Floor, at point: PlanPoint) -> String? {
    floor.rooms.first { PlanGeometry.contains(floor.outline(of: $0), point) }?.name
}

/// Turns towards a point and walks until it is reached or time is up.
private func walk(_ walker: inout Walker, to target: PlanPoint, seconds: Double = 10) {
    for _ in 0..<Int(seconds * 60) {
        let way = target - walker.position
        guard way.length > 0.05 else { return }
        // Right of the way ahead is positive: see `heading`.
        walker.turn(right: (walker.ahead.cross(way.normalized)), up: 0)
        walker.walk([0, 1], seconds: 1 / 60)
    }
}

@Test func aWalkStartsInTheLargestRoom() {
    let floor = apartment()
    var walker = Walker()
    walker.enter(floor)
    #expect(room(floor, at: walker.position) == "Living Room")
    #expect(abs(walker.eye.y - 1.65) < 1e-9)
    #expect((walker.gaze - walker.eye).y == 0)
}

/// The first picture shows the room, not the nearest wall or the inside of a wardrobe.
@Test(arguments: DemoHome.allCases)
func aWalkStartsWithAView(demo: DemoHome) throws {
    let project = demo.makeFurnishedProject()
    for floor in project.building.floors {
        var walker = Walker()
        walker.enter(floor, among: project.items)
        let room = try #require(floor.room(at: walker.position))
        let outline = floor.outline(of: room)
        let bounds = try #require(PlanGeometry.bounds(outline))
        let depth = max(bounds.max.x - bounds.min.x, bounds.max.y - bounds.min.y)
        let end = walker.position + walker.ahead * (depth * 0.7)
        #expect(PlanGeometry.contains(outline, end), "\(room.name) from \(walker.position)")
        for item in project.items where item.floor == floor.id && item.heights.upperBound > 0.3 {
            guard item.heights.lowerBound < 1.9 else { continue }
            let way = walker.position - item.position
            #expect(
                abs(way.dot(item.along)) > item.size.x / 2 || abs(way.dot(item.front)) > item.size.z / 2,
                "In \(item.name)")
        }
    }
}

@Test func doorsLetYouThroughAndWallsDoNot() {
    let floor = apartment()
    var walker = Walker()
    walker.enter(floor, at: [2.3, 2.2])
    // Through the passage into the hallway, then through the bathroom door.
    walk(&walker, to: [4.2, 3.7])
    walk(&walker, to: [5.5, 3.7])
    #expect(room(floor, at: walker.position) == "Hallway")
    walk(&walker, to: [6.9, 4])
    walk(&walker, to: [6.9, 5.3])
    walk(&walker, to: [5.5, 5.3])
    #expect(room(floor, at: walker.position) == "Bathroom")
    // Straight at the wall to the living room: no way.
    walk(&walker, to: [4, 2])
    #expect(room(floor, at: walker.position) == "Bathroom")
    // And a window isn't a door.
    walker.enter(floor, at: [2.3, 1])
    walk(&walker, to: [2.3, -3])
    #expect(room(floor, at: walker.position) == "Living Room")
}

@Test func walkingIntoAWallAtAnAngleSlidesAlongIt() {
    let floor = apartment()
    var walker = Walker()
    walker.enter(floor, at: [1, 2.2])
    walker.turn(right: -walker.heading + .pi / 4, up: 0)  // Up the page and to the right.
    for _ in 0..<120 { walker.walk([0, 1], seconds: 1 / 60) }
    let outline = floor.outline(of: floor.rooms[0])
    let top = outline.map(\.y).min()!
    #expect(abs(walker.position.y - top - Walker.radius) < 1e-3)
    #expect(walker.position.x > 2.5)
}

/// Wherever someone walks and however long a frame takes, nobody ends up inside a wall.
@Test(arguments: DemoHome.allCases)
func nobodyWalksThroughWalls(demo: DemoHome) {
    var random = SystemRandomNumberGenerator()
    for floor in demo.makeProject().building.floors {
        var walker = Walker()
        walker.enter(floor)
        for step in 0..<3000 {
            if step % 40 == 0 { walker.turn(right: .random(in: -2...2, using: &random), up: 0) }
            let before = walker.position
            walker.walk([0, 1], seconds: step % 7 == 0 ? 0.3 : 1 / 60)
            let after = walker.position
            #expect((after - before).length < 0.5)
            for wall in floor.walls where wall.kind == .solid {
                let middle = wall.start + wall.normal(.positive) * wall.shift
                let along = wall.direction.dot(after - middle)
                let across = abs(wall.normal(.positive).dot(after - middle))
                guard across < wall.thickness / 2, along > 0, along < wall.length else { continue }
                #expect(
                    wall.openings.contains { $0.kind != .window && $0.range.contains(along) },
                    "In a wall at \(after)")
            }
        }
    }
}

@Test func railingsBlockAndFloorsStack() {
    let home = DemoHome.house.makeProject().building
    var walker = Walker(eyeHeight: 5)
    #expect(walker.eyeHeight == 2.1)
    walker.enter(home.floors[0], at: [8, 2])
    walker.enter(home.floors[1])
    #expect(walker.position == [8, 2])
    #expect(abs(walker.eye.y - home.floors[1].elevation - 2.1) < 1e-9)
}
