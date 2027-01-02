import Foundation
import SDCore
import Testing

@testable import SDSolve

private let truth = PlanFrame(origin: [2.3, -1.7], angle: 0.8)
private let floor = DemoHome.apartment.makeProject().building.floors[0]

private func sight(
    _ time: Double, rooms: [String], isOnMap: Bool = false, in frame: PlanFrame = truth
) -> PlacementGuide.Sight {
    let room = floor.rooms.first { $0.name == rooms.first } ?? floor.rooms[0]
    let here = frame.toWorld(PlanGeometry.labelPoint(in: floor.outline(of: room)))
    return .init(
        time: time, isTracking: true, isOnMap: isOnMap, camera: [here.x, 0.2, here.y],
        walls: seen(floor, rooms: rooms, from: frame, seed: UInt64(time * 10)), ground: -1.2)
}

private func isRight(_ placement: HomePlacement?, _ frame: PlanFrame = truth) -> Bool {
    guard let placement else { return false }
    return (placement.frame.toWorld([4, 4]) - frame.toWorld([4, 4])).length < 0.06
        && abs(placement.ground + 1.2) < 0.02
}

@Test func theSavedMapPlacesTheHomeAtOnce() {
    var guide = PlacementGuide(floor, saved: HomePlacement(frame: truth, ground: -1.2))
    guide.update(sight(0, rooms: []))
    #expect(guide.phase == .looking)
    guide.update(sight(0.5, rooms: [], isOnMap: true))
    #expect(guide.phase == .placed)
    #expect(isRight(guide.placement))
    #expect(guide.misfit == nil)
}

@Test func wallsPlaceTheHomeWithoutAMap() throws {
    var guide = PlacementGuide(floor, saved: nil)
    for step in 0..<8 { guide.update(sight(Double(step) * 0.5, rooms: ["Living Room", "Hallway"])) }
    #expect(guide.phase == .placed)
    for step in 8..<20 { guide.update(sight(Double(step) * 0.5, rooms: ["Living Room", "Hallway"])) }
    #expect(isRight(guide.placement))
    #expect(try #require(guide.misfit) < 0.03)
}

@Test func aPlainRoomLeadsToAQuestion() {
    var guide = PlacementGuide(floor, saved: nil)
    for step in 0..<60 { guide.update(sight(Double(step) * 0.5, rooms: ["Bedroom"])) }
    #expect(guide.phase == .asking)
    #expect(guide.hasOtherSuggestions)
    // One of the suggestions is right.
    var found = false
    for _ in 0..<4 where !found {
        found = isRight(guide.placement)
        if !found { guide.tryAnother() }
    }
    #expect(found)
    guide.confirm()
    #expect(guide.phase == .placed)
}

@Test func cornersPlaceTheHome() throws {
    var guide = PlacementGuide(floor, saved: nil)
    guide.startPointing()
    let corners = guide.corners(in: floor.rooms[0].id)
    #expect(corners.count >= 4)
    #expect((corners[0] - corners[1]).length > 4)
    for (index, corner) in corners.prefix(3).enumerated() {
        let world = truth.toWorld(corner)
        guide.mark(corner, at: [world.x, Double(index), world.y])
        #expect((guide.placement == nil) == (index == 0))
    }
    #expect(try #require(guide.misfit) < 0.001)
    guide.removeLastMark()
    #expect(guide.marks.count == 2)
    guide.update(sight(1, rooms: ["Living Room"]))
    guide.finishPointing()
    for step in 2..<20 { guide.update(sight(Double(step), rooms: ["Living Room"])) }
    #expect(guide.phase == .placed)
    #expect(isRight(guide.placement))
}

@Test func driftIsCorrectedWithoutJumps() throws {
    var guide = PlacementGuide(floor, saved: HomePlacement(frame: truth, ground: -1.2))
    guide.update(sight(0, rooms: [], isOnMap: true))
    let drifted = PlanFrame(origin: truth.origin + [0.15, 0.1], angle: truth.angle + 0.01)
    var before = try #require(guide.placement).frame
    for step in 1..<30 {
        let sight = sight(Double(step) * 0.5, rooms: ["Living Room", "Hallway"], in: drifted)
        guide.update(sight)
        let now = try #require(guide.placement).frame
        let here = PlanPoint(x: sight.camera.x, y: sight.camera.z)
        #expect((now.toPlan(here) - before.toPlan(here)).length < 0.07)
        before = now
    }
    #expect(isRight(guide.placement, drifted))
    // Nothing moves while the user is moving something.
    guide.update(sight(20, rooms: ["Living Room", "Hallway"]), isBusy: true)
    #expect(guide.placement?.frame == before)
}

@Test func aWrongMapIsNoticed() {
    let wrong = PlanFrame(origin: truth.origin + [1.3, 0.9], angle: truth.angle + 0.5)
    var guide = PlacementGuide(floor, saved: HomePlacement(frame: wrong, ground: -1.2))
    for step in 0..<40 {
        guide.update(sight(Double(step) * 0.5, rooms: ["Living Room", "Hallway"], isOnMap: true))
    }
    #expect(guide.phase == .placed)
    #expect(isRight(guide.placement))
}

@Test func aScannedFloorKnowsItsPlaceOnTheMap() throws {
    var simulated = SimulatedScan()
    simulated.drift = 0
    let scans = simulated.rooms(of: floor)
    let home = HomeAssembler().assembleBest(of: [scans]).building
    let placement = try #require(home.floors[0].placement(onScanMap: scans))
    let scanned = try #require(scans[0].walls.first)
    let plan = placement.toPlan([scanned.start.x, scanned.bottom, scanned.start.y])
    #expect(abs(plan.y - home.floors[0].elevation) < 0.02)
    #expect(DemoHome.studio.makeProject().building.floors[0].placement(onScanMap: scans) == nil)
}

/// The screen redraws for every difference, so a phone that is held still must not cause many.
@Test func holdingStillLooksTheSame() {
    var guide = PlacementGuide(floor, saved: nil)
    for step in 0..<20 { guide.update(sight(Double(step) * 0.5, rooms: ["Living Room", "Hallway"])) }
    #expect(guide.phase == .placed)
    #expect(!guide.looksLike(PlacementGuide(floor, saved: nil)))
    var (shown, changes) = (guide, 0)
    for step in 20..<60 {
        guide.update(sight(Double(step) * 0.5, rooms: ["Living Room", "Hallway"]))
        if !guide.looksLike(shown) { (shown, changes) = (guide, changes + 1) }
    }
    // The walls seen here are off by a different amount every time.
    #expect(changes < 12, "\(changes)")
    guide.startPointing()
    #expect(!guide.looksLike(shown))
}
