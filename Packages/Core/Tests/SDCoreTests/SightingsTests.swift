import Foundation
import Testing

@testable import SDCore

private func object(
    _ category: String, at center: PlanPoint = [2, 1], _ size: SIMD3<Double>, bottom: Double = 0
)
    -> ScannedRoom.Object
{
    .init(category: category, center: center, direction: [1, 0], size: size, bottom: bottom)
}

private func named(_ object: ScannedRoom.Object, _ looks: [[String: Double]]) -> ScannedRoom.Object {
    var sightings = Sightings()
    for labels in looks { sightings.add(labels, at: object.middle + [0.05, -0.1, 0.1]) }
    return sightings.naming(ScannedRoom(walls: [], objects: [object])).objects[0]
}

@Test func aPianoIsNoCabinet() {
    let box = object("storage", [1.5, 1.2, 0.6])
    #expect(named(box, [["piano": 0.8], ["piano": 0.6, "desk": 0.2]]).category == "piano")
    #expect(named(box, [["piano": 0.9]]).category == "storage", "One look isn't enough")
    #expect(named(box, [["piano": 0.9], [:], [:], [:]]).category == "storage", "Seen once in four looks")
    #expect(named(object("storage", [0.6, 2, 0.6]), [["piano": 0.9], ["piano": 0.9]]).category == "storage")
    #expect(named(object("sofa", [1.5, 1, 0.9]), [["piano": 0.9], ["piano": 0.9]]).category == "sofa")
}

@Test func whatDoesNotFitLeavesRoomForTheNextBest() {
    let tall = object("storage", [0.6, 1.85, 0.65])
    let looks = [["piano": 0.9, "refrigerator": 0.5], ["piano": 0.8, "refrigerator": 0.6]]
    #expect(named(tall, looks).category == "refrigerator")
    let shelf = named(object("storage", [0.9, 1.9, 0.3]), [["bookshelf": 0.9], ["bookshelf": 0.9]])
    #expect(shelf.category == "storage" && shelf.kind == "shelf")
}

@Test func cabinetsAboveEachOtherAreDifferentThings() {
    let (low, high) = (
        object("storage", [0.6, 0.85, 0.6]), object("storage", [0.6, 0.7, 0.35], bottom: 1.45)
    )
    var sightings = Sightings()
    for _ in 0..<3 {
        sightings.add(["dishwasher": 0.8], at: low.middle)
        sightings.add([:], at: high.middle)
    }
    #expect(sightings.looks(at: low.middle) == 3)
    let room = sightings.naming(ScannedRoom(walls: [], objects: [low, high]))
    #expect(room.objects.map(\.category) == ["dishwasher", "storage"])
}

@Test func onlyVisibleThingsAreLookedAt() throws {
    let picture: PlanPoint = [1920, 1440]
    let all = try #require(Sightings.crop([[500, 400], [1100, 900]], in: picture))
    #expect(all.x < 500 && all.y < 400 && all.x + all.width > 1100 && all.y + all.height > 900)
    #expect(Sightings.crop([[-900, 400], [300, 900]], in: picture) == nil, "Mostly outside")
    #expect(Sightings.crop([[500, 400], [560, 450]], in: picture) == nil, "Tiny")
    let cut = try #require(Sightings.crop([[-200, 400], [900, 900]], in: picture))
    #expect(cut.x == 0)
}
