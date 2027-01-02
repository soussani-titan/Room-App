import Foundation
import SDCatalog
import SDCore
import SDPlan2D
import SDSolve
import Testing

@testable import SDDesign

private typealias Object = ScannedRoom.Object

/// A flat with one big space: living room, kitchen and hallway without a wall between them.
private func openFlat() throws -> Floor {
    var floor = try FloorBuilder().build(
        name: "",
        rooms: [
            .init(
                "Living Room", .living,
                [[0, 0], [9, 0], [9, 3.2], [6, 3.2], [6, 5], [1.5, 5], [1.5, 8.5], [0, 8.5]]),
            .init("Bedroom", .bedroom, x: 1.5...6, y: 5...8.5),
        ])
    func wall(_ point: PlanPoint) -> Int {
        floor.walls.firstIndex {
            PlanGeometry.distance(from: point, toSegment: $0.start, $0.end) < 1e-6
        }!
    }
    floor.walls[wall([0.75, 8.5])].openings = [.init(kind: .door, center: 0.75, width: 0.9, height: 2.1)]
    floor.walls[wall([0, 2])].openings = [
        .init(kind: .window, center: 2, width: 1.5, height: 1.3, sill: 0.9)
    ]
    return floor
}

private struct Camera {
    var frame: PlanFrame
    let base = 0.0
    func object(
        _ category: String, kind: String? = nil, at center: PlanPoint, angle: Double = 0,
        _ size: SIMD3<Double>, bottom: Double = 0
    ) -> Object {
        Object(
            category: category, kind: kind, center: frame.toWorld(center),
            direction: PlanFrame.turn([cos(angle), sin(angle)], by: frame.angle), size: size, bottom: bottom)
    }
}

private func scanned(_ floor: Floor, _ objects: (Camera) -> [Room.ID: [Object]]) -> [ScannedRoom] {
    let simulated = SimulatedScan()
    let camera = Camera(frame: PlanFrame(origin: simulated.origin, angle: simulated.heading))
    let all = objects(camera)
    return simulated.rooms(of: floor).map { room in
        var room = room
        room.objects = all[room.id] ?? []
        return room
    }
}

/// Furniture of the open flat, in the original plan's coordinates.
private func openFlatScans(_ floor: Floor, hasAreas: Bool = false) -> [ScannedRoom] {
    let (living, bedroom) = (floor.rooms[0].id, floor.rooms[1].id)
    var scans = scanned(floor) { camera in
        [
            living: [
                camera.object("sofa", at: [3, 4.4], angle: .pi, [2.2, 0.85, 0.95]),
                camera.object("television", at: [3, 0.25], [1.25, 0.72, 0.1], bottom: 0.52),
                camera.object("storage", at: [3, 0.4], [1.8, 0.5, 0.42]),
                camera.object("table", kind: "dining rectangular", at: [5.2, 1.8], [0.9, 0.75, 1.6]),
                camera.object("storage", at: [7.5, 0.47], [1.8, 0.9, 0.62]),
                camera.object("storage", at: [7.5, 0.33], [1.8, 0.7, 0.35], bottom: 1.45),
                camera.object("stove", at: [8.55, 1.6], angle: .pi / 2, [0.6, 0.9, 0.6]),
                camera.object("refrigerator", at: [8.5, 2.6], angle: .pi / 2, [0.6, 1.85, 0.65]),
                camera.object("chair", kind: "dining", at: [5.2, 0.7], angle: 0.3, [0.5, 0.85, 0.5]),
            ],
            bedroom: [
                // RoomPlan gave the long side as the width.
                camera.object("bed", at: [2.7, 6.8], [2.05, 0.9, 1.6]),
                camera.object("storage", at: [5.5, 7], angle: -.pi / 2, [1.6, 2.45, 0.6]),
                camera.object("storage", kind: "shelf", at: [4.2, 5.9], angle: 0.6, [0.8, 1.9, 0.3]),
            ],
        ]
    }
    if hasAreas { scans[0].areas = [.init(type: .living, center: scans[0].objects[0].center)] }
    return scans
}

@Test func anOpenSpaceBecomesItsRooms() throws {
    let floor = try openFlat()
    let scans = openFlatScans(floor)
    let whole = HomeAssembler().assemble(scans).building
    #expect(whole.roomCount == 2)
    let home = OpenAreas.divide(whole, with: scans)
    let rooms = home.floors[0].rooms
    #expect(Set(rooms.map(\.type)) == [.living, .kitchen, .hallway, .bedroom])
    #expect(rooms.count == 4)
    #expect(Set(rooms.map(\.name)).count == 4)
    // No wall appeared, and no floor was lost.
    #expect(home.floors[0].walls.count { $0.kind == .open } == 2)
    #expect(abs(home.area - whole.area) < 0.05, "\(home.area) \(whole.area)")
    let areas = Dictionary(uniqueKeysWithValues: rooms.map { ($0.type, home.floors[0].area(of: $0)) })
    #expect((4...6).contains(try #require(areas[.hallway])))
    #expect((7...11).contains(try #require(areas[.kitchen])))
    // The same every time, so names stay.
    let again = OpenAreas.divide(whole, with: scans).floors[0].rooms.map(\.id)
    #expect(again == rooms.map(\.id))
    for room in rooms where room.type != .bedroom {
        #expect(OpenAreas.scannedRoom(of: room.id, among: scans.map(\.id)) == scans[0].id)
    }
    // And back.
    let joined = OpenAreas.join(scans[0].id, in: home)
    #expect(joined.roomCount == 2)
    #expect(joined.floors[0].walls.allSatisfy { $0.kind == .solid })
    #expect(abs(joined.area - whole.area) < 0.01)
}

@Test func closedRoomsStayWhole() {
    for demo in DemoHome.allCases {
        let original = demo.makeProject().building
        let scans = original.floors.flatMap { SimulatedScan().rooms(of: $0) }
        let home = HomeAssembler().assemble(scans).building
        #expect(OpenAreas.divide(home, with: scans) == home)
    }
}

@Test func scannedFurnitureIsWhereItStands() throws {
    let floor = try openFlat()
    let scans = openFlatScans(floor)
    let home = OpenAreas.divide(HomeAssembler().assemble(scans).building, with: scans)
    let items = ScannedFurniture.items(from: scans, in: home)
    let kinds = items.map(\.catalogID).sorted()
    #expect(
        kinds
            == [
                "base-cabinet-60", "bed-160", "bookcase", "cooker-60", "dining-chair-wood",
                "dining-table-6", "fridge-tall", "sofa-3", "tv-stand-55", "tv-unit",
                "wall-cabinet-60", "wardrobe-3",
            ])
    func item(_ id: String) throws -> PlacedItem { try #require(items.first { $0.catalogID == id }) }
    let wardrobe = try item("wardrobe-3")
    #expect(wardrobe.size == [1.6, 2.45, 0.6])
    #expect(wardrobe.elevation == 0)
    let shelf = try item("bookcase")
    let television = try item("tv-stand-55")
    #expect(abs(television.elevation - 0.5) < 1e-9)
    #expect(abs(try item("wall-cabinet-60").elevation - 1.45) < 1e-9)
    let bed = try item("bed-160")
    #expect(bed.size.z > bed.size.x)
    // The assembled plan can be turned by a quarter, so compare angles with a wall's.
    let turn = home.floors[0].scanFrame!.angle - SimulatedScan().heading
    func off(_ angle: Double, _ original: Double) -> Double {
        abs(sin((angle + turn - original) / 2))
    }
    #expect(off(shelf.angle, 0.6) < 0.01)
    #expect(off(try item("dining-chair-wood").angle, 0.3) < 0.01)
    // Against a wall, with the back to it.
    for id in ["wardrobe-3", "fridge-tall", "sofa-3", "tv-unit", "bed-160"] {
        let item = try item(id)
        let back = item.position - item.front * (item.size.z / 2 + 0.06)
        let front = item.position + item.front * (item.size.z / 2 + 0.06)
        let rooms = home.floors[0].rooms.map { home.floors[0].outline(of: $0, .finished) }
        #expect(!rooms.contains { PlanGeometry.contains($0, back) }, "\(id) \(item)")
        #expect(rooms.contains { PlanGeometry.contains($0, front) }, "\(id)")
    }
    // Scanning the same things again adds nothing.
    #expect(ScannedFurniture.items(from: scans, in: home, besides: items).isEmpty)
    if let folder = ProcessInfo.processInfo.environment["SCANS"] {
        var options = FloorPlan.Options(scale: 90)
        options.items = items
        try SVGWriter.svg(FloorPlan.drawing(of: home.floors[0], options), scale: 90).write(
            to: URL(filePath: folder).appending(path: "scan.svg"), atomically: true, encoding: .utf8)
    }
}

@Test func everythingRoomPlanKnowsHasAPiece() throws {
    let floor = try FloorBuilder().build(name: "", rooms: [.init("Room", .living, x: 0...6, y: 0...6)])
    let categories = [
        "bathtub", "bed", "chair", "dishwasher", "fireplace", "oven", "refrigerator", "sink", "sofa",
        "storage", "stove", "table", "television", "toilet", "washerDryer",
    ]
    for type in RoomType.allCases {
        for category in categories {
            for size in [0.2, 0.5, 1, 1.5, 2.2, 3] as [Double] {
                for (height, bottom) in [(0.1, 0.0), (0.5, 1.2), (0.9, 0), (1.9, 0), (4, 0)] {
                    var scans = scanned(floor) { camera in
                        [
                            floor.rooms[0].id: [
                                camera.object(
                                    category, at: [3, 3], [size, height, size * 0.6], bottom: bottom)
                            ]
                        ]
                    }
                    scans[0].suggestedType = type
                    let home = HomeAssembler().assemble(scans).building
                    let items = ScannedFurniture.items(from: scans, in: home)
                    #expect(!items.isEmpty, "\(category)")
                    for item in items {
                        #expect(item.catalogItem != nil)
                        #expect(
                            item.elevation >= 0 && item.elevation + item.size.y < 2.9,
                            "\(category) \(size) \(item.catalogID) \(item.elevation) \(item.size)")
                        #expect(item.size.min() > 0)
                    }
                }
            }
        }
    }
}

@Test func scanningAgainReplacesOnlyWhatTheScanFound() throws {
    let floor = try openFlat()
    let scans = openFlatScans(floor)
    let first = ScannedHome(.init(home: Building()), old: [], new: scans)
    #expect(first.isRebuilt && first.replaced.isEmpty)
    #expect(first.assembly.building.roomCount == 4)

    // Nothing was changed: everything is built again, and each piece is there once.
    var home = first.assembly.building
    home.floors[0].rooms[0].name = "My Living Room"
    let same = ScannedHome(
        .init(
            home: home, items: first.furniture, scannedItems: first.furniture, built: first.assembly.building),
        old: scans, new: [])
    #expect(same.isRebuilt)
    #expect(same.furniture.count == first.furniture.count)
    #expect(Set(same.replaced) == Set(first.furniture.map(\.id)))
    #expect(same.assembly.building.floors[0].rooms.contains { $0.name == "My Living Room" })
    #expect(same.assembly.building.roomCount == 4)

    // North from the compass, turned like the plan. What the user said stays.
    let frame = try #require(first.assembly.building.floors[0].scanFrame)
    let found = ScannedHome(.init(home: Building()), old: [], new: scans, north: 1)
    #expect(found.assembly.building.site == Site(north: 1 - frame.angle))
    home.site = Site(north: 2)
    let kept = ScannedHome(.init(home: home, built: home), old: scans, new: [], north: 1)
    #expect(kept.assembly.building.site?.north == 2)
    home.site = nil

    // The sofa was moved and a plant added. Both stay, and so does the bedroom.
    var items = first.furniture
    let sofa = try #require(items.firstIndex { $0.catalogID == "sofa-3" })
    items[sofa].position.x += 0.4
    items.append(try #require(Catalog.item("plant-ficus")).placed(on: home.floors[0].id, at: [4.5, 3]))
    let again = ScannedHome(
        .init(
            home: home, items: items, scannedItems: first.furniture, built: first.assembly.building,
            isFurnished: true), old: scans, new: [scans[0]])
    #expect(!again.isRebuilt)
    #expect(again.assembly.issues.isEmpty)
    #expect(again.assembly.building.roomCount == 4)
    #expect(Set(again.assembly.building.floors[0].rooms.map(\.id)) == Set(home.floors[0].rooms.map(\.id)))
    #expect(again.assembly.building.floors[0].rooms.contains { $0.name == "My Living Room" })
    let after = items.filter { !again.replaced.contains($0.id) } + again.furniture
    #expect(after.count == items.count)
    #expect(after.contains(items[sofa]))
    #expect(after.count { $0.catalogID == "sofa-3" } == 1)
    #expect(after.contains { $0.catalogID == "plant-ficus" })
    for item in first.furniture where ["bed-160", "wardrobe-3", "bookcase"].contains(item.catalogID) {
        #expect(after.contains(item))
    }
}

@Test func aPieceBecomesSomethingElseInItsPlace() throws {
    let floor = try openFlat()
    let scans = openFlatScans(floor)
    let scanned = ScannedHome(.init(home: Building()), old: [], new: scans)
    let home = scanned.assembly.building.floors[0]
    let unit = try #require(scanned.furniture.first { $0.catalogID == "tv-unit" })
    let piano = ItemArranging.replace(unit, with: try #require(Catalog.item("piano-upright")), in: home)
    #expect(piano.id == unit.id && piano.catalogID == "piano-upright")
    #expect(piano.angle == unit.angle)
    let (old, new) = (
        unit.position - unit.front * (unit.size.z / 2), piano.position - piano.front * (piano.size.z / 2)
    )
    #expect((old - new).length < 1e-6)
}

@Test func aScannedPianoStandsAgainstItsWall() throws {
    let floor = try openFlat()
    let scans = scanned(floor) { camera in
        [
            floor.rooms[1].id: [
                camera.object("piano", at: [5.68, 7], angle: 0, [0.6, 1.2, 1.5]),
                camera.object("piano", at: [3, 6.8], angle: 0.2, [1.9, 1, 1.5]),
            ]
        ]
    }
    let items = ScannedHome(.init(home: Building()), old: [], new: scans).furniture
    #expect(items.map(\.catalogID).sorted() == ["piano-grand", "piano-upright"])
    let upright = try #require(items.first { $0.catalogID == "piano-upright" })
    #expect(abs(upright.size.x - 1.5) < 0.01 && abs(upright.size.z - 0.6) < 0.01)
}
