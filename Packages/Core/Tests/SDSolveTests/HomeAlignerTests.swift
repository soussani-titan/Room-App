import Foundation
import SDCore
import Testing

@testable import SDSolve

/// What a phone sees of some rooms, from a session that started anywhere.
func seen(
    _ floor: Floor, rooms: [String], from frame: PlanFrame, noise: Double = 0.015, seed: UInt64 = 1
) -> [SeenWall] {
    var random = Generator(state: seed)
    return floor.rooms.filter { rooms.contains($0.name) }.flatMap { room in
        floor.sides(of: room, .raw).filter { $0.length > 0.6 }.compactMap { side in
            guard side.edges.contains(where: { floor.wall($0.wall)?.kind == .solid }) else { return nil }
            let normal = side.direction.perpendicular
            func point(_ along: Double) -> PlanPoint {
                frame.toWorld(
                    side.start + side.direction * along + normal
                        * Double.random(in: -noise...noise, using: &random))
            }
            return SeenWall(
                start: point(side.length * .random(in: 0...0.2, using: &random)),
                end: point(side.length * .random(in: 0.7...1, using: &random)),
                normal: PlanFrame.turn(normal, by: frame.angle))
        }
    }
}

struct Generator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}

private func distance(_ a: PlanFrame, _ b: PlanFrame, at point: PlanPoint) -> Double {
    (a.toWorld(point) - b.toWorld(point)).length
}

private let truth = PlanFrame(origin: [2.3, -1.7], angle: 0.8)

@Test func twoCornersPlaceTheHome() throws {
    let corners: [PlanPoint] = [[0, 0], [4, 3]]
    let fit = try #require(HomeAligner.fit(corners.map { ($0, truth.toWorld($0)) }))
    #expect(fit.worst < 1e-9)
    #expect(distance(fit.frame, truth, at: [9, 7]) < 1e-9)
}

@Test func aBadCornerShows() throws {
    let corners: [PlanPoint] = [[0, 0], [4, 0], [4, 3]]
    var pairs = corners.map { (plan: $0, world: truth.toWorld($0)) }
    pairs[2].world += [0.3, 0]
    let fit = try #require(HomeAligner.fit(pairs))
    #expect(fit.worst > 0.1)
    #expect(HomeAligner.fit([pairs[0]]) == nil)
    #expect(HomeAligner.fit([pairs[0], pairs[0]]) == nil)
}

@Test func placementGoesThereAndBack() {
    let placement = HomePlacement(frame: truth, ground: -1.4)
    let point = SIMD3<Double>(1, 2, 3)
    let back = placement.toPlan(placement.toWorld(point)) - point
    #expect(max(abs(back.x), abs(back.y), abs(back.z)) < 1e-9)
    #expect(abs(placement.toWorld([0, 1, 0]).y + 0.4) < 1e-9)
    let ahead = placement.directionToPlan(
        placement.toWorld([1, 0, 0]) - placement.toWorld([0, 0, 0]))
    #expect(abs(ahead.x - 1) < 1e-9)
}

@Test func wallsCorrectASmallError() throws {
    let floor = DemoHome.apartment.makeProject().building.floors[0]
    let walls = seen(floor, rooms: ["Living Room", "Hallway"], from: truth)
    let off = PlanFrame(origin: truth.origin + [0.09, -0.07], angle: truth.angle + 0.015)
    let result = try #require(HomeAligner(floor).correct(off, walls))
    #expect(result.before > 0.04)
    #expect(result.after < 0.02)
    for room in floor.rooms {
        let middle = PlanGeometry.labelPoint(in: floor.outline(of: room))
        #expect(distance(result.frame, truth, at: middle) < 0.04)
    }
}

/// One straight wall says how far away it is, but not where along it one stands.
@Test func oneWallDoesNotMoveTheHomeAlongItself() throws {
    let floor = DemoHome.apartment.makeProject().building.floors[0]
    let walls = Array(seen(floor, rooms: ["Living Room"], from: truth, noise: 0).prefix(1))
    let along = (walls[0].end - walls[0].start).normalized
    let off = PlanFrame(origin: truth.origin + along * 0.1 + along.perpendicular * 0.1, angle: truth.angle)
    let result = try #require(HomeAligner(floor).correct(off, walls))
    let left = result.frame.origin - truth.origin
    #expect(abs(left.dot(along) - 0.1) < 0.01)
    #expect(abs(left.dot(along.perpendicular)) < 0.005)
}

@Test func aMovedWallDoesNotPullTheHomeAway() throws {
    let floor = DemoHome.apartment.makeProject().building.floors[0]
    var walls = seen(floor, rooms: ["Living Room", "Hallway", "Kitchen"], from: truth, noise: 0.005)
    walls[0].start += walls[0].normal * 0.2
    walls[0].end += walls[0].normal * 0.2
    let result = try #require(HomeAligner(floor).correct(truth, walls))
    #expect(distance(result.frame, truth, at: [4, 4]) < 0.05)
}

@Test(arguments: [DemoHome.apartment, .house]) func twoRoomsAreEnoughToRecognizeAHome(_ demo: DemoHome) {
    let floor = demo.makeProject().building.floors[0]
    let aligner = HomeAligner(floor)
    var (pairs, clear) = (0, 0)
    for (index, room) in floor.rooms.enumerated() {
        for neighbour in floor.rooms.dropFirst(index + 1) {
            let walls = seen(floor, rooms: [room.name, neighbour.name], from: truth, seed: UInt64(index + 7))
            let here = truth.toWorld(PlanGeometry.labelPoint(in: floor.outline(of: room)))
            let best = aligner.find(walls, camera: here).first
            pairs += 1
            guard let best, best.isClear else { continue }
            clear += 1
            #expect(distance(best.frame, truth, at: [4, 4]) < 0.1, "\(room.name), \(neighbour.name)")
        }
    }
    #expect(Double(clear) > 0.85 * Double(pairs))
}

/// A plain room fits both ways around, so the app has to ask.
@Test func oneRoomIsNeverMistakenForSure() {
    for demo in [DemoHome.studio, .apartment, .house] {
        let floor = demo.makeProject().building.floors[0]
        for room in floor.rooms {
            let here = truth.toWorld(PlanGeometry.labelPoint(in: floor.outline(of: room)))
            let guesses = HomeAligner(floor).find(seen(floor, rooms: [room.name], from: truth), camera: here)
            if let best = guesses.first, best.isClear {
                #expect(distance(best.frame, truth, at: [4, 4]) < 0.1, "\(demo) \(room.name)")
            }
            #expect(guesses.dropFirst().allSatisfy { !$0.isClear })
        }
    }
}

@Test func anotherHomeIsNotRecognized() {
    let here = DemoHome.house.makeProject().building.floors[0]
    let other = DemoHome.apartment.makeProject().building.floors[0]
    let walls = seen(here, rooms: here.rooms.map(\.name), from: truth)
    let guesses = HomeAligner(other).find(walls, camera: truth.toWorld([3, 3]))
    #expect(guesses.allSatisfy { !$0.isClear })
}
