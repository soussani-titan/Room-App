import Foundation
import SDCore
import Testing

@testable import SDSolve

/// A real room of 4 × 3 m with a floor, somewhere else and turned, as triangles.
private struct RealRoom {
    var triangles: [SIMD3<Double>] = []
    let turn = 0.4
    let origin = PlanPoint(x: 2, y: -1)
    let ground = -1.4

    func world(_ x: Double, _ y: Double) -> PlanPoint { origin + PlanFrame.turn([x, y], by: turn) }

    mutating func face(_ a: PlanPoint, _ b: PlanPoint, _ low: Double, _ high: Double) {
        let (a, b) = (world(a.x, a.y), world(b.x, b.y))
        let corners = [
            SIMD3(a.x, ground + low, a.y), [b.x, ground + low, b.y], [b.x, ground + high, b.y],
            [a.x, ground + high, a.y],
        ]
        for index in [0, 1, 2, 0, 2, 3] { triangles.append(corners[index]) }
    }

    mutating func level(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>, at height: Double) {
        let corners = [
            world(x.lowerBound, y.lowerBound), world(x.upperBound, y.lowerBound),
            world(x.upperBound, y.upperBound), world(x.lowerBound, y.upperBound),
        ].map { SIMD3($0.x, ground + height, $0.y) }
        for index in [0, 1, 2, 0, 2, 3] { triangles.append(corners[index]) }
    }

    mutating func box(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>, _ height: Double) {
        let corners: [PlanPoint] = [
            [x.lowerBound, y.lowerBound], [x.upperBound, y.lowerBound], [x.upperBound, y.upperBound],
            [x.lowerBound, y.upperBound],
        ]
        for index in 0..<4 { face(corners[index], corners[(index + 1) % 4], 0, height) }
        level(x, y, at: height)
    }

    init(hasFloor: Bool = true) {
        box(0...4, 0...3, 2.5)
        if hasFloor { level(0...4, 0...3, at: 0) }
    }

    var walls: [SeenWall] {
        [([0, 0], [4, 0], [0, 1]), ([4, 0], [4, 3], [-1, 0]), ([0, 0], [0, 3], [1, 0])].map {
            (ends: (PlanPoint, PlanPoint, PlanPoint)) in
            SeenWall(
                start: world(ends.0.x, ends.0.y), end: world(ends.1.x, ends.1.y),
                normal: PlanFrame.turn(ends.2, by: turn))
        }
    }

    func spot(_ x: Double, _ y: Double, _ size: SIMD3<Double>, turned: Double = 0) -> FitBox {
        FitBox(center: world(x, y), angle: turn + turned, size: size)
    }

    func check(_ box: FitBox) -> FitCheck.Result {
        FitCheck(triangles: triangles, ground: ground, around: box).check(box)
    }
}

private let sofa = SIMD3(2.0, 0.85, 0.9)

@Test func spaceAroundSomethingThatFits() throws {
    let room = RealRoom()
    let result = room.check(room.spot(1.5, 0.46, sofa))
    #expect(result.verdict == .fits)
    #expect(abs(try #require(result.behind) - 0.01) < 0.02)
    // Looking at its front, the near wall is on the left.
    #expect(abs(try #require(result.left) - 0.5) < 0.02)
    #expect(result.right == nil || result.right! > 1.4)
    #expect(result.inFront == nil || result.inFront! > 1.4)
    #expect(result.seen > 0.95)
}

@Test func whatIsInTheWayIsFound() throws {
    var room = RealRoom()
    room.box(2.3...2.8, 0...0.5, 0.6)
    // 20 cm too far to the side.
    let result = room.check(room.spot(1.5, 0.46, sofa))
    guard case .movesTo(let moved) = result.verdict else {
        Issue.record("\(result.verdict)")
        return
    }
    #expect(room.check(moved).fits)
    #expect((moved.center - room.world(1.5, 0.46)).length < 0.25)
}

@Test func niches() throws {
    var room = RealRoom()
    room.box(0...1, 0...0.8, 2.4)
    room.box(2.8...4, 0...0.8, 2.4)
    let size = SIMD3(1.95, 2.0, 0.6)
    guard case .tooWide(let width) = room.check(room.spot(1.9, 0.31, size)).verdict else {
        Issue.record("It doesn't fit in the niche")
        return
    }
    #expect(abs(width - 1.8) < 0.02)
    let narrower = room.check(room.spot(1.9, 0.31, [1.7, 2.0, 0.6]))
    #expect(narrower.fits)
    #expect(abs(try #require(narrower.left) - 0.05) < 0.02)
    #expect(abs(try #require(narrower.right) - 0.05) < 0.02)
}

@Test func lowCeilings() {
    var room = RealRoom()
    room.level(0...4, 0...3, at: 2.1)
    guard case .tooHigh(let height) = room.check(room.spot(2, 1.5, [1, 2.3, 0.6])).verdict else {
        Issue.record("It is higher than the ceiling")
        return
    }
    #expect(abs(height - 2.1) < 0.01)
    let result = room.check(room.spot(2, 1.5, [1, 2, 0.6]))
    #expect(result.fits)
    #expect(abs((result.above ?? 0) - 0.1) < 0.01)
}

@Test func placesNobodyHasSeenAreNotPromised() {
    let room = RealRoom(hasFloor: false)
    #expect(room.check(room.spot(2, 1.5, sofa)).verdict == .unseen)
}

@Test func boxesSnapToRealWalls() {
    let room = RealRoom()
    // Aimed at the wall itself, not quite straight.
    var box = room.spot(2, 0.05, sofa, turned: 0.3)
    box = box.snapped(to: room.walls)
    #expect((box.center - room.world(2, 0.46)).length < 0.001)
    #expect(room.check(box).fits)
    // In the corner.
    box = room.spot(0.7, 0.3, sofa).snapped(to: room.walls)
    #expect((box.center - room.world(1.01, 0.46)).length < 0.001)
    #expect(room.check(box).fits)
    // In the middle it only takes their direction.
    box = room.spot(2, 2, sofa, turned: 0.3).snapped(to: room.walls)
    #expect((box.center - room.world(2, 2)).length < 0.001)
    #expect(abs(sin(2 * (box.angle - room.turn))) < 0.001)
}

@Test func thingsOnAWallOnlyNeedTheirOwnHeight() {
    var room = RealRoom(hasFloor: false)
    // The camera can't see the floor below a cabinet.
    room.level(0...4, 0.5...3, at: 0)
    room.box(1...3, 0...0.5, 0.8)
    var screen = room.spot(2, 0.05, [1.4, 0.8, 0.08])
    #expect(!room.check(screen).fits)
    screen.elevation = 1
    #expect(room.check(screen).fits)
}

@Test func turnedBoxesTakeTheSameSpace() {
    let box = FitBox(center: [1, 2], angle: 0.3, size: sofa)
    #expect(box.turned(quarters: 0) == box)
    let turned = box.turned(quarters: 1)
    #expect(turned.size == [sofa.z, sofa.y, sofa.x])
    #expect(abs(turned.along.dot(box.front) - 1) < 1e-9)
}

@Test func widerThanTheRoomIsNotTooDeep() {
    let room = RealRoom()
    // The side walls run through it.
    for x in [1.0, 2.0, 3.0] {
        let result = room.check(room.spot(x, 0.49, SIMD3(6, 0.85, 0.95)))
        guard case .tooWide(let width) = result.verdict else {
            Issue.record("at \(x): \(result.verdict)")
            continue
        }
        #expect(abs(width - 4) < 0.06)
    }
}
