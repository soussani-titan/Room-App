import Foundation
import Testing

@testable import SDCore

private func all() -> [Stairs] {
    Stairs.Form.allCases.flatMap { form in
        [2.6, 3.0, 3.35].flatMap { rise in
            [nil, 3].map { Stairs(form, width: 0.85, rise: rise, lower: $0) }
        }
    }
}

@Test func stairsClimbStepByStepToTheNextFloor() {
    for stairs in all() {
        let steps = stairs.steps
        #expect(steps.count == stairs.risers - 1)
        for (index, step) in steps.enumerated() {
            #expect(abs(step.top - Double(index + 1) * stairs.step) < 1e-9)
            // Nothing sticks out of the item's own box.
            #expect(step.area.x.lowerBound > -stairs.size.x / 2 - 1e-9)
            #expect(step.area.x.upperBound < stairs.size.x / 2 + 1e-9)
            #expect(step.area.z.lowerBound > -stairs.size.z / 2 - 1e-9)
            #expect(step.area.z.upperBound < stairs.size.z / 2 + 1e-9)
        }
        // Every step touches the next one.
        for (a, b) in zip(steps, steps.dropFirst()) {
            #expect(a.area.x.lowerBound < b.area.x.upperBound + 1e-9)
            #expect(b.area.x.lowerBound < a.area.x.upperBound + 1e-9)
            #expect(a.area.z.lowerBound < b.area.z.upperBound + 1e-9)
            #expect(b.area.z.lowerBound < a.area.z.upperBound + 1e-9)
        }
        #expect(steps.count(where: \.isLanding) == (stairs.form == .straight ? 0 : 1))
    }
}

@Test func usualStairsAreComfortable() {
    for rise in stride(from: 2.3, through: 3.8, by: 0.05) {
        let stairs = Stairs(rise: rise)
        #expect(stairs.step > 0.165 && stairs.step < 0.195, "\(rise)")
        #expect(abs(stairs.stride - 0.63) < 0.006, "\(rise)")
        #expect(Stairs.possibleRisers(rise).contains(stairs.risers))
    }
}

@Test func theOpeningLeavesHeadroom() {
    for stairs in all() {
        let ceiling = stairs.rise - 0.3
        let openings = stairs.openings(below: ceiling)
        for step in stairs.steps where ceiling - step.top < Stairs.headroom - 1e-6 {
            let middle = PlanPoint(
                x: (step.area.x.lowerBound + step.area.x.upperBound) / 2,
                y: (step.area.z.lowerBound + step.area.z.upperBound) / 2)
            #expect(openings.contains { $0.x.contains(middle.x) && $0.z.contains(middle.y) })
        }
        #expect(stairs.openings(below: 10).isEmpty)
    }
}

private func area(_ shapes: [[PlanPoint]]) -> Double {
    shapes.reduce(0) { $0 + abs(PlanGeometry.signedArea($1)) }
}

@Test func holesAreCutOutOfShapes() {
    let square: [PlanPoint] = [[0, 0], [4, 0], [4, 4], [0, 4]]
    let inside: [PlanPoint] = [[1, 1], [1, 2], [3, 2], [3, 1]]  // The other way round.
    #expect(abs(area(PlanGeometry.subtract(inside, from: [square])) - 14) < 1e-9)
    let turned: [PlanPoint] = [[0, 2], [2, 0], [4, 2], [2, 4]]
    #expect(abs(area(PlanGeometry.subtract(turned, from: [square])) - 8) < 1e-9)
    let corner: [PlanPoint] = [[3, 3], [6, 3], [6, 6], [3, 6]]
    #expect(abs(area(PlanGeometry.subtract(corner, from: [square])) - 15) < 1e-9)
    let apart: [PlanPoint] = [[4, 0], [5, 0], [5, 4], [4, 4]]
    #expect(PlanGeometry.subtract(apart, from: [square]) == [square])
    // Close to a slanted side, but not touching it.
    let slanted: [PlanPoint] = [[0, 0], [4, 0], [0, 4]]
    #expect(
        PlanGeometry.subtract([[3, 3], [3.5, 3], [3.5, 3.5], [3, 3.5]], from: [slanted]) == [slanted])
    #expect(PlanGeometry.subtract([[-1, -1], [9, -1], [9, 9], [-1, 9]], from: [square]).isEmpty)
}

@Test func aWellKnowsItsEdges() throws {
    let building = DemoHome.house.makeProject().building
    for stairs in all() where abs(stairs.rise - 3) < 0.01 {
        for isMirrored in [false, true] {
            let item = PlacedItem(
                catalogID: "fitted-stairs", floor: building.floors[0].id, position: [3, 6.5], angle: 0.4,
                size: stairs.size, isMirrored: isMirrored, joinery: .stairs(stairs))
            let well = try #require(StairWell(item, in: building))
            #expect(well.above == building.floors[1].id)
            #expect(abs(well.steps.last!.top + stairs.step - well.top) < 1e-9)
            #expect(abs(well.steps[0].top - stairs.step) < 1e-9)
            let exits = well.edges.filter(\.isExit)
            #expect(exits.count == 1)
            #expect(abs((exits[0].to - exits[0].from).length - stairs.width) < 1e-6)
            for edge in well.edges {
                let middle = (edge.from + edge.to) / 2
                #expect(well.isOpen(at: middle + edge.inward * 0.01))
                #expect(!well.isOpen(at: middle - edge.inward * 0.01))
            }
            #expect(!well.isOpen(at: well.exit + well.exitDirection * 0.01))
            #expect(well.isOpen(at: well.exit - well.exitDirection * 0.01))
            // As long as all around it, so nothing is missing.
            let turns = well.edges.reduce(PlanPoint.zero) {
                $0 + $1.inward * ($1.to - $1.from).length
            }
            #expect(turns.length < 1e-6)
        }
    }
}

@Test func stairsNeedAFloorAbove() {
    let building = DemoHome.house.makeProject().building
    let stairs = Stairs(rise: 3)
    func well(_ floor: Floor) -> StairWell? {
        StairWell(
            PlacedItem(
                catalogID: "fitted-stairs", floor: floor.id, position: [3, 6.5], size: stairs.size,
                joinery: .stairs(stairs)), in: building)
    }
    #expect(well(building.floors[0]) != nil)
    #expect(well(building.floors[1]) == nil)
}

@Test func stairsSurviveSaving() throws {
    let joinery = Joinery.stairs(Stairs(.half, rise: 2.9, isOpen: true, railing: .bothSides))
    #expect(try JSONDecoder().decode(Joinery.self, from: JSONEncoder().encode(joinery)) == joinery)
}
