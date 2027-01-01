import Foundation
import SDCore
import Testing

@testable import SDSolve

private func home(_ demo: DemoHome) -> Floor { demo.makeProject().building.floors[0] }

private func scanned(_ demo: DemoHome, seed: Int, noise: Double = 0.01) -> Floor {
    var scan = SimulatedScan()
    scan.drift = 0.02
    scan.turn = 0.003
    scan.noise = noise
    scan.seed = UInt64(seed)
    return HomeAssembler().assemble(scan.rooms(of: home(demo))).building.floors[0]
}

/// Measures a side of the real home that matches a side of the scan.
private func tape(_ floor: Floor, room: Int, side: Int, by extra: Double) -> TapeMeasure {
    let side = floor.sides(of: floor.rooms[room])[side]
    return TapeMeasure(
        target: .side(side.edges[0].wall, side.edges[0].side), distance: side.length + extra)
}

@Test func sidesCoverTheOutline() {
    for demo in DemoHome.allCases {
        let floor = home(demo)
        for room in floor.rooms {
            let sides = floor.sides(of: room)
            #expect(sides.flatMap(\.edges).count == room.boundary.count)
            #expect(sides.count <= floor.outline(of: room).count, "Small steps belong to one side")
            for (side, next) in zip(sides, sides.dropFirst() + sides.prefix(1)) {
                #expect((side.end - next.start).length < 1e-9)
                #expect(side.length > 0)
            }
        }
    }
}

@Test(arguments: DemoHome.allCases, 1...20)
func measuredSidesAreMetAndNeighboursKeepTheirSize(demo: DemoHome, seed: Int) throws {
    var floor = scanned(demo, seed: seed)
    let before = floor
    floor.record(tape(floor, room: 0, side: 0, by: 0.05))
    let result = Calibrator().fit(floor)
    #expect(result.largestMisfit < 0.002)
    #expect(result.scale == 1)
    #expect(abs(result.typicalScanError - 0.05) < 1e-9)
    // Rooms that don't touch the corrected one keep their sizes.
    let own = Set(floor.rooms[0].boundary.map(\.wall))
    for room in before.rooms.dropFirst() where own.isDisjoint(with: room.boundary.map(\.wall)) {
        for (old, new) in zip(before.sides(of: room), result.floor.sides(of: room)) {
            #expect(abs(old.length - new.length) < 0.03)
        }
    }
    for (old, new) in zip(before.walls, result.floor.walls) {
        #expect(abs(old.direction.cross(new.direction)) < 0.01, "Walls move, they don't turn")
        #expect(new.openings.allSatisfy { $0.center > 0 && $0.center < new.length })
    }
}

@Test func aNeighbourSlidesAlongInsteadOfShrinking() throws {
    var floor = try FloorBuilder().build(
        name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3), .init("B", .living, x: 4...7, y: 0...3)])
    let top = floor.sides(of: floor.rooms[0])[0]
    #expect(abs(top.length - 3.79) < 1e-9)
    floor.record(.init(target: .side(top.edges[0].wall, top.edges[0].side), distance: 3.85))
    let fitted = Calibrator().fit(floor).floor
    let a = fitted.sides(of: fitted.rooms[0]).map(\.length)
    let b = fitted.sides(of: fitted.rooms[1]).map(\.length)
    #expect(abs(a[0] - 3.85) < 0.002)
    #expect(abs(a[2] - 3.85) < 0.002, "The opposite side of a square room follows")
    #expect(abs(b[0] - 2.79) < 0.005)
    #expect(abs(a[1] - 2.7) < 0.001 && abs(b[1] - 2.7) < 0.001, "The other direction is untouched")
}

@Test func thicknessIsMeasuredToo() throws {
    var floor = home(.apartment)
    let exterior = floor.exteriorSides()
    let inner = try #require(floor.walls.first { exterior[$0.id] == nil && $0.kind == .solid })
    let outer = try #require(floor.walls.first { exterior[$0.id] != nil })
    let side = floor.sides(of: floor.rooms[0]).map(\.length)
    floor.record(.init(target: .thickness(inner.id), distance: 0.15))
    floor.record(.init(target: .thickness(outer.id), distance: 0.42))
    let fitted = Calibrator().fit(floor).floor
    #expect(abs(fitted.wall(inner.id)!.thickness - 0.15) < 0.001)
    #expect(abs(fitted.wall(outer.id)!.thickness - 0.42) < 1e-9)
    for (old, new) in zip(side, fitted.sides(of: fitted.rooms[0]).map(\.length)) {
        #expect(abs(old - new) < 0.016, "An outside wall grows outwards, not into the room")
    }
}

@Test func changingAMeasurementStartsFromTheScanAgain() {
    let scan = scanned(.apartment, seed: 3)
    var typo = scan
    typo.record(tape(scan, room: 0, side: 0, by: 1))
    typo.record(tape(scan, room: 2, side: 1, by: 0.02))
    var fixed = Calibrator().fit(typo).floor
    fixed.record(tape(scan, room: 0, side: 0, by: 0.03))
    #expect(fixed.measurements.count == 2, "The new value replaces the old one")
    let detour = Calibrator().fit(fixed).floor

    var direct = scan
    direct.record(tape(scan, room: 2, side: 1, by: 0.02))
    direct.record(tape(scan, room: 0, side: 0, by: 0.03))
    for (a, b) in zip(detour.walls, Calibrator().fit(direct).floor.walls) {
        #expect((a.start - b.start).length < 1e-6 && (a.end - b.end).length < 1e-6)
    }

    var none = detour
    none.measurements = []
    let back = Calibrator().fit(none).floor
    for (a, b) in zip(back.walls, scan.walls) {
        #expect((a.start - b.start).length < 1e-9 && abs(a.thickness - b.thickness) < 1e-9)
        for (x, y) in zip(a.openings, b.openings) { #expect(abs(x.center - y.center) < 1e-9) }
    }
    #expect(back.unfittedWalls == nil)
}

@Test func aTypoIsNamed() {
    // Two rooms side by side and one across both: their widths have to add up.
    var floor = home(.house)
    func side(_ room: Int, along direction: PlanPoint) -> RoomSide {
        floor.sides(of: floor.rooms[room]).first { $0.direction.dot(direction) > 0.9 }!
    }
    let measurements = [side(0, along: [1, 0]), side(2, along: [1, 0]), side(0, along: [0, 1])].map {
        TapeMeasure(target: .side($0.edges[0].wall, $0.edges[0].side), distance: $0.length)
    }
    // The opposite side of the living room is measured too, but typed wrongly.
    let opposite = side(0, along: [-1, 0])
    let wrong = TapeMeasure(
        target: .side(opposite.edges[0].wall, opposite.edges[0].side), distance: opposite.length + 0.5)
    for measurement in measurements + [wrong] { floor.record(measurement) }
    let result = Calibrator().fit(floor)
    #expect(result.largestMisfit > Calibrator.conflict)
    #expect(result.fits.filter(\.isSuspect).map(\.id) == [wrong.id])

    floor.measurements.removeLast()
    #expect(Calibrator().fit(floor).fits.allSatisfy { !$0.isSuspect && abs($0.misfit) < 1e-6 })
}

@Test func scaleIsOnlyCorrectedWhenLongMeasurementsAgree() {
    let floor = home(.apartment)
    func fit(_ factors: [Double]) -> Double {
        var floor = floor
        for (room, factor) in factors.enumerated() {
            let side = floor.sides(of: floor.rooms[room]).max { $0.length < $1.length }!
            floor.record(
                .init(
                    target: .side(side.edges[0].wall, side.edges[0].side), distance: side.length * factor))
        }
        return Calibrator().fit(floor).scale
    }
    #expect(fit([1.02, 1.02]) == 1)
    #expect(abs(fit([1.02, 1.0201, 1.0199, 1.02]) - 1.02) < 1e-3)
    #expect(fit([1.02, 0.985, 1.01, 0.99]) == 1)
}

/// The point of it all: measured rooms become right, and the others don't pay for it.
@Test func measuringImprovesTheWholeHome() {
    var (measured, others) = ((before: 0.0, after: 0.0), (before: 0.0, after: 0.0))
    let truth = home(.apartment)
    for seed in 1...60 {
        var floor = scanned(.apartment, seed: seed, noise: 0.03)
        func errors(_ floor: Floor) -> [Double] {
            zip(floor.rooms, truth.rooms).map { abs(floor.area(of: $0) - truth.area(of: $1)) }
        }
        let before = errors(floor)
        for room in 0..<3 {
            let own = floor.sides(of: floor.rooms[room])
            for side in truth.sides(of: truth.rooms[room]).prefix(2) {
                let match = own.max { $0.direction.dot(side.direction) < $1.direction.dot(side.direction) }!
                floor.record(
                    .init(target: .side(match.edges[0].wall, match.edges[0].side), distance: side.length))
            }
        }
        let after = errors(Calibrator().fit(floor).floor)
        measured.before += before.prefix(3).reduce(0, +)
        measured.after += after.prefix(3).reduce(0, +)
        others.before += before.dropFirst(3).reduce(0, +)
        others.after += after.dropFirst(3).reduce(0, +)
    }
    #expect(measured.after < measured.before * 0.35, "\(measured)")
    #expect(others.after < others.before * 1.05, "\(others)")
}

@Test func squaringUpTurnsOnlyNearlySquareWalls() throws {
    var builder = FloorBuilder()
    builder.exteriorThickness = 0.2
    let crooked = try builder.build(
        name: "F", rooms: [.init("A", .living, [[0, 0], [4, 0.08], [4.06, 3], [2, 4.5], [-0.05, 3.02]])])
    let straight = Straightener.squareUp(crooked)
    let directions = straight.walls.map(\.direction)
    #expect(abs(directions[0].dot(directions[1])) < 1e-9)
    #expect(abs(directions[1].cross(directions[4])) < 1e-9)
    #expect(abs(directions[2].cross(crooked.walls[2].direction)) < 0.03, "A slanted wall stays slanted")
    let change = straight.area(of: straight.rooms[0]) - crooked.area(of: crooked.rooms[0])
    #expect(abs(change) < 0.1)
    #expect(Straightener.worstAngle(in: crooked) > 0.01)
    #expect(Straightener.worstAngle(in: straight) < 1e-9)
    for demo in DemoHome.allCases {
        for (a, b) in zip(home(demo).walls, Straightener.squareUp(home(demo)).walls) {
            #expect((a.start - b.start).length < 1e-6)
        }
    }
}
