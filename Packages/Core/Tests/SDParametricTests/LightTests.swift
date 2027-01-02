import Foundation
import SDCatalog
import SDCore
import SDDesign
import Testing

@testable import SDParametric

private func apartment() -> Building { DemoHome.apartment.makeProject().building }

private func lamp(_ id: String, in room: Room, of floor: Floor, elevation: Double = 0) throws -> PlacedItem {
    let item = try #require(Catalog.item(id))
    return PlacedItem(
        catalogID: id, floor: floor.id, position: PlanGeometry.labelPoint(in: floor.outline(of: room)),
        elevation: elevation, size: item.size)
}

/// Noon on a day in spring in Berlin, so the sun stands in the south, 38 degrees high.
private func noon() throws -> LightSetting {
    LightSetting(
        date: try #require(ISO8601DateFormatter().date(from: "2026-03-20T11:14:00Z")),
        zone: try #require(TimeZone(identifier: "Europe/Berlin")))
}

@Test func everyRoomHasLight() throws {
    let building = apartment()
    let floor = building.floors[0]
    let living = try #require(floor.rooms.first { $0.type == .living })
    let bulbs = Lamp.all(in: building, [])
    #expect(bulbs.count == floor.rooms.filter { !$0.type.isOutdoor }.count)
    #expect(bulbs.allSatisfy { $0.isStandIn })

    let hanging = try lamp("pendant-dome", in: living, of: floor, elevation: 1.5)
    let lamps = Lamp.all(in: building, [hanging])
    #expect(lamps.count == bulbs.count, "A lamp takes the place of the bulb")
    let pendant = try #require(lamps.first { $0.id == hanging.id })
    #expect(pendant.room == living.id && pendant.shinesDown && !pendant.isStandIn)
    // Below the shade, near the lower end.
    #expect(pendant.position.y > 1.45 && pendant.position.y < 1.65)
    #expect(pendant.position.x == hanging.position.x)
    // A table lamp alone doesn't light a room.
    let small = try lamp("globe-lamp", in: living, of: floor)
    #expect(Lamp.all(in: building, [small]).count == bulbs.count + 1)
}

@Test func lampsTurnWithTheirFurniture() throws {
    let building = apartment()
    let floor = building.floors[0]
    var arc = try lamp("floor-lamp-arc", in: floor.rooms[0], of: floor)
    func bulb() throws -> PlanPoint {
        let found = try #require(Lamp.all(in: building, [arc]).first { $0.id == arc.id })
        return [found.position.x, found.position.z]
    }
    // It hangs at the right end, and a quarter turn from +x to +y takes it to +y.
    let before = try bulb()
    #expect(before.x > arc.position.x + 0.3)
    arc.angle = .pi / 2
    let after = try bulb()
    #expect(after.y > arc.position.y + 0.3)
    #expect(abs(after.x - arc.position.x) < 0.05)
}

/// One room of 4 by 5 metres with a window of 2 square metres.
@Test func daylightFactorLikeTheBuildingHandbooks() throws {
    var floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, x: 0...5, y: 0...4)])
    try floor.addOpening(.window, at: [2.5, 0], width: 1.6, height: 1.25, sill: 0.9)
    let light = HomeLight(Building(floors: [floor]), [])
    let sky = Sky(SunPosition(azimuth: 0, altitude: 40))
    // North is down, so the window in the upper wall faces south, away from the sun: only the sky.
    let level = try #require(light.levels(sky, north: .pi / 2, lampsOn: false).day.values.first)
    let factor = level / sky.diffuse
    // The BRE formula gives about 1.6 percent for this room. A clear day with sun on the ground outside
    // brings up to twice that.
    #expect(factor > 0.01 && factor < 0.035, "\(factor)")
    // With the sun in the window there is much more.
    let sunny = try #require(light.levels(sky, north: -.pi / 2, lampsOn: false).day.values.first)
    #expect(sunny > level * 2)
}

@Test func lightFindsItsWayThroughDoors() throws {
    let building = apartment()
    let floor = building.floors[0]
    let light = HomeLight(building, [])
    let levels = light.levels(Sky(SunPosition(azimuth: 180, altitude: 35)), north: -.pi / 2, lampsOn: false)
    let hallway = try #require(floor.rooms.first { $0.type == .hallway })
    let living = try #require(floor.rooms.first { $0.type == .living })
    let (dark, bright) = (try #require(levels.day[hallway.id]), try #require(levels.day[living.id]))
    #expect(dark > 1 && dark < bright)
    #expect(levels.lamps.values.allSatisfy { $0 == 0 })
    #expect(levels.outdoors > 30000)
}

@Test func lampsGiveLivingRoomLevels() throws {
    let building = apartment()
    let light = HomeLight(building, [])
    let night = light.levels(Sky(SunPosition(azimuth: 0, altitude: -40)), north: 0, lampsOn: true)
    #expect(night.outdoors < 1)
    for (_, lux) in night.lamps { #expect(lux > 20 && lux < 250, "\(lux)") }
    #expect(night.day.values.allSatisfy { $0 < 1 })
}

@Test func theSceneIsNeverTooBrightOrBlack() throws {
    let building = apartment()
    let floor = building.floors[0]
    let light = HomeLight(building, [])
    var setting = try noon()
    for hour in stride(from: 0.0, to: 24, by: 1.5) {
        setting.hour = hour
        for room in floor.rooms where !room.type.isOutdoor {
            let middle = PlanGeometry.labelPoint(in: floor.outline(of: room))
            let scene = LightScene(light, building, setting, in: room.id, at: [middle.x, 1.6, middle.y])
            let level = try #require(scene.rooms[room.id]).level
            #expect(level > 0.15 && level < 1, "\(room.name) at \(hour): \(level)")
            #expect(scene.sun <= 3.2 * LightScene.white)
            #expect(scene.lampsOn == scene.lamps.keys.contains(room.id))
        }
    }
    setting.hour = 1
    setting.lamps = .off
    let room = floor.rooms[0].id
    let dark = LightScene(light, building, setting, in: room, at: .zero)
    let level = try #require(dark.rooms[room]).level
    #expect(level < 0.1)
    #expect(dark.lamps.isEmpty && dark.sun == 0)
}

@Test func timeOfDay() throws {
    var setting = try noon()
    #expect(abs(setting.hour - (12 + 14 / 60)) < 1e-6)
    setting.hour = 18.5
    #expect(setting.date == ISO8601DateFormatter().date(from: "2026-03-20T17:30:00Z"))
    setting.hour = 24
    #expect(abs(setting.hour - (24 - 1.0 / 60)) < 1e-6)
    // The day clocks go forward has the same hours on its slider.
    setting.date = try #require(ISO8601DateFormatter().date(from: "2026-03-29T12:00:00Z"))
    setting.hour = 11
    #expect(setting.hour == 11)
}

@Test func wallsSplitByRoom() throws {
    let building = apartment()
    let floor = building.floors[0]
    let whole = HomeScene.parts(for: building)
    let split = HomeScene.parts(for: building, isLitByRoom: true)
    func area(_ parts: [ScenePart]) -> Int { parts.reduce(0) { $0 + $1.mesh.triangleCount } }
    #expect(area(whole) == area(split), "Nothing is lost or doubled")
    #expect(whole.allSatisfy { $0.litIn == nil })
    #expect(Set(split.map(\.id)).count == split.count)
    for part in split {
        guard let wall = part.wall, part.id != part.owner else { continue }
        // The room it is lit in is in front of it.
        let point = SIMD3<Double>(part.mesh.positions.reduce(.zero, +) / Float(part.mesh.positions.count))
        let normal = SIMD3<Double>(part.mesh.normals[0])
        let front: PlanPoint = [point.x + normal.x * 0.1, point.z + normal.z * 0.1]
        let room = floor.room(at: front)
        #expect(part.litIn == (room?.type.isOutdoor == false ? room?.id : nil), "\(wall)")
    }
    for part in split where part.role == .ceiling { #expect(part.litIn == part.room) }
    #expect(split.contains { if case .leaf = $0.role { $0.litIn != nil } else { false } })
}

/// Sunlight must not get in where a wall meets the ceiling.
@Test(arguments: DemoHome.allCases)
func everyRoomHasASlabOnTop(demo: DemoHome) {
    let building = demo.makeProject().building
    let slabs = HomeOverlay.slabs(of: building)
    for floor in building.floors {
        for room in floor.rooms where !room.type.isOutdoor {
            let ceiling = Float(floor.elevation + room.floorBuildUp + room.finishedHeight)
            let corners = floor.outline(of: room, .centerline).map { SIMD2<Float>(Float($0.x), Float($0.y)) }
            let above = slabs.positions.filter { $0.y > ceiling && $0.y < ceiling + 0.3 }
            for corner in corners {
                let heights = above.filter { abs($0.x - corner.x) + abs($0.z - corner.y) < 1e-4 }.map(\.y)
                #expect((heights.max() ?? 0) - (heights.min() ?? 0) > 0.1, "\(room.name)")
            }
        }
        // Nobody sees them in the rooms above.
        for other in building.floors where other.elevation > floor.elevation {
            #expect(!slabs.positions.contains { abs($0.y - Float(other.elevation)) < 0.01 })
        }
    }
}
