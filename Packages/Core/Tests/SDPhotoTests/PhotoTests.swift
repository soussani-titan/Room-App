import Foundation
import SDCore
import SDDesign
import SDParametric
import Testing

@testable import SDPhoto

/// A closed room of 4 by 3 metres, 2.5 high.
private func box(window: Bool = false, isToTheSun: Bool = false) throws -> Building {
    var floor = try FloorBuilder().build(name: "F", rooms: [.init("Room", .bedroom, x: 0...4, y: 0...3)])
    // North is at the top of the plan.
    let place = isToTheSun ? 2.9...3.3 : -0.3...0.1
    if window,
        let wall = floor.walls.firstIndex(where: { place.contains($0.start.y) && place.contains($0.end.y) })
    {
        floor.walls[wall].openings = [Opening(kind: .window, center: 2, width: 1.6, height: 1.4, sill: 0.8)]
    }
    return Building(floors: [floor])
}

private func setting(hour: Double, lamps: LightSetting.Lamps = .automatic) -> LightSetting {
    // A day in June.
    var light = LightSetting(date: Date(timeIntervalSince1970: 1_781_000_000), zone: .gmt)
    light.hour = hour
    light.lamps = lamps
    return light
}

@Suite struct PhotoTests {
    /// In a closed room, light goes around until the walls have taken it all: what they get is what the
    /// lamp gives, divided by the area and by the share they keep.
    @Test func lightAddsUp() throws {
        let building = try box()
        let room = building.floors[0].rooms[0]
        // Half of the light comes back.
        let gray = Covering(.paint, 0xBCBCBC)
        let surfaces = RoomSurfaces(id: room.id, walls: WallCovering(gray), floor: gray, ceiling: gray)
        let scene = PhotoScene(
            building, [], surfaces: [surfaces], light: setting(hour: 0), eye: [2, 1.5, 1.5])
        let bulb = try #require(scene.bulbs.first)
        #expect(scene.bulbs.count == 1 && scene.windows.isEmpty)

        let corners = building.floors[0].outline(of: room, .finished)
        let bounds = try #require(PlanGeometry.bounds(corners))
        let low = Vector(SIMD3(bounds.min.x, 0, bounds.min.y))
        let high = Vector(SIMD3(bounds.max.x, room.finishedHeight, bounds.max.y))
        let size = high - low
        let areas = [size.y * size.z, size.x * size.z, size.x * size.y]
        let whole = 2 * areas.reduce(0, +)
        var dice = Dice(1, 2, 3)
        var sum: Float = 0
        let count = 40_000
        withUnsafeTemporaryAllocation(of: Int32.self, capacity: 128) { stack in
            let tracer = Tracer(scene, white: 1e6, stack: stack.baseAddress!)
            for index in 0..<count {
                let axis = index % 3
                var place = low + size * Vector(dice.roll(), dice.roll(), dice.roll())
                var normal = Vector.zero
                let isLow = dice.roll() < 0.5
                place[axis] = isLow ? low[axis] + 1e-3 : high[axis] - 1e-3
                normal[axis] = isLow ? 1 : -1
                let light = luminance(tracer.light(on: place, facing: normal, isIndoors: true, &dice))
                sum += light * areas[axis] * 6 / whole
            }
        }
        let expected = luminance(bulb.power) / (whole * 0.5)
        #expect(abs(sum / Float(count) / expected - 1) < 0.04)
    }

    /// On open ground there is the sky and the sun, and nothing else.
    @Test func lightOutdoors() throws {
        let scene = PhotoScene(try box(), [], light: setting(hour: 12), eye: [30, 1.5, 1.5])
        var dice = Dice(1, 2, 3)
        var sum = Vector.zero
        withUnsafeTemporaryAllocation(of: Int32.self, capacity: 128) { stack in
            let tracer = Tracer(scene, white: 1e6, stack: stack.baseAddress!)
            for _ in 0..<2000 {
                sum += tracer.light(on: [60, 0, 60], facing: [0, 1, 0], isIndoors: false, &dice)
            }
        }
        let expected = luminance(scene.sky) + luminance(scene.sun) * scene.toSun.y
        #expect(abs(luminance(sum) / 2000 / expected - 1) < 0.02)
    }

    /// Asking the windows for light finds as much as waiting for rays to hit one by chance.
    @Test(arguments: [false, true])
    func windowsGiveWhatTheSkyGives(isToTheSun: Bool) throws {
        let scene = PhotoScene(
            try box(window: true, isToTheSun: isToTheSun), [], light: setting(hour: 12, lamps: .off),
            eye: [2, 1.5, 2])
        #expect(scene.windows.count == 1)
        #expect(scene.sunnySpots.isEmpty == !isToTheSun)
        var dice = Dice(1, 2, 3)
        var (asked, chance): (Float, Float) = (0, 0)
        withUnsafeTemporaryAllocation(of: Int32.self, capacity: 128) { stack in
            let tracer = Tracer(scene, white: 1e6, stack: stack.baseAddress!)
            for _ in 0..<60_000 {
                let place: Vector = [1.5, 0.9, 1.4]
                asked += luminance(tracer.light(on: place, facing: [0, 1, 0], isIndoors: true, &dice))
                chance += luminance(tracer.light(on: place, facing: [0, 1, 0], isIndoors: false, &dice))
            }
        }
        #expect(asked > 0)
        #expect(abs(asked / chance - 1) < 0.06)
    }

    @Test func picturesAreTheSameEveryTime() async throws {
        let project = DemoHome.studio.makeFurnishedProject()
        let floor = project.building.floors[0]
        let view = try #require(Photo.View(of: floor.rooms[0], on: floor, in: project))
        let scene = PhotoScene(
            project.building, project.items, surfaces: project.surfaces, light: setting(hour: 11),
            eye: view.eye)
        let photo = Photo(scene, view, width: 48, height: 36)
        let first = try #require(await photo.take(passes: 2)).picture()
        #expect(first.width == 48 && first.height == 36 && first.pixels.count == 48 * 36 * 4)
        #expect(await photo.take(passes: 2)?.picture() == first)
        // Neither black nor white.
        let mean = first.pixels.enumerated().filter { $0.offset % 4 == 1 }.reduce(0) { $0 + Int($1.element) }
        #expect((60...215).contains(mean / (48 * 36)))
    }

    @Test func aDarkRoomIsBlack() async throws {
        let scene = PhotoScene(
            try box(), [], light: setting(hour: 0, lamps: .off), eye: [2, 1.5, 1.5])
        let view = Photo.View(eye: [2, 1.5, 1.5], heading: 0)
        let picture = try #require(await Photo(scene, view, width: 16, height: 12).take(passes: 1)).picture()
        #expect(picture.pixels.enumerated().allSatisfy { $0.offset % 4 == 3 || $0.element == 0 })
    }

    /// A photographer turns on the light where no daylight gets in, but not when someone wants it dark.
    @Test func lampsHelpWithoutDaylight() throws {
        func scene(_ building: Building, _ lamps: LightSetting.Lamps = .automatic) -> PhotoScene {
            .lit(building, [], light: setting(hour: 11, lamps: lamps), eye: [2, 1.5, 1.5])
        }
        #expect(try scene(box()).bulbs.count == 1)
        #expect(try scene(box(window: true)).bulbs.isEmpty)
        #expect(try scene(box(), .off).bulbs.isEmpty)
    }

    @Test func itStopsWhenCancelled() async throws {
        let scene = PhotoScene(try box(), [], light: setting(hour: 0), eye: [2, 1.5, 1.5])
        let photo = Photo(scene, .init(eye: [2, 1.5, 1.5], heading: 0), width: 400, height: 300)
        let task = Task { await photo.take(passes: 10_000) }
        task.cancel()
        #expect(await task.value == nil, "Cancelled")
    }

    /// Whoever looks a little up or down still sees upright walls.
    @Test func wallsStayUpright() {
        let camera = Camera(.init(eye: .zero, heading: 0.7, pitch: -0.3), 400, 300)
        let (top, bottom) = (camera.way(40, 10), camera.way(40, 290))
        #expect(abs(atan2(top.x, top.z) - atan2(bottom.x, bottom.z)) < 1e-4)
        // The middle of the picture is where the eyes point.
        #expect(abs(asin(camera.way(200, 150).y) + 0.3) < 1e-3)
    }

    /// Set PHOTOS to a folder to look at pictures of the demo homes.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PHOTOS"] != nil))
    func takePhotos() async throws {
        let environment = ProcessInfo.processInfo.environment
        let folder = URL(filePath: environment["PHOTOS"]!)
        let side = Int(environment["SIDE"] ?? "") ?? 640
        let passes = Int(environment["PASSES"] ?? "") ?? 16
        let hour = Double(environment["HOUR"] ?? "") ?? 11
        for home in DemoHome.allCases {
            let project = home.makeFurnishedProject()
            for floor in project.building.floors {
                for room in floor.rooms where !room.type.isOutdoor {
                    if let only = environment["ROOM"], !only.isEmpty, !room.name.contains(only) { continue }
                    let clock = ContinuousClock()
                    let view = try #require(Photo.View(of: room, on: floor, in: project))
                    var light = LightSetting(
                        date: Date(timeIntervalSince1970: 1_781_000_000), zone: .gmt)
                    light.hour = hour
                    let start = clock.now
                    let scene = PhotoScene.lit(
                        project.building, project.items, surfaces: project.surfaces, light: light,
                        eye: view.eye)
                    let built = clock.now
                    let photo = Photo(scene, view, width: side, height: side * 2 / 3)
                    let picture = try #require(await photo.take(passes: passes)).picture()
                    print(
                        "@@", home, room.name, scene.triangleCount, Int(scene.level(at: view.eye)),
                        scene.bulbs.count,
                        built - start, clock.now - built)
                    var data = Data("P6\n\(picture.width) \(picture.height)\n255\n".utf8)
                    for index in 0..<picture.width * picture.height {
                        data.append(contentsOf: picture.pixels[index * 4..<index * 4 + 3])
                    }
                    try data.write(to: folder.appending(path: "\(home)-\(room.name).ppm"))
                }
            }
        }
    }
}
