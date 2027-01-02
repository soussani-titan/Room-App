import Foundation
import SDCatalog
import SDCore
import SDDesign
import Testing

@testable import SDParametric

private func close(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool { abs(a - b) < tolerance }

private func volume(of floor: Floor) -> Double {
    HomeScene.parts(for: Building(floors: [floor]))
        .filter { $0.role == .exteriorWall || $0.role == .interiorWall }
        .reduce(0) { $0 + $1.mesh.volume }
}

@Test func openingsRemoveExactlyTheirOwnVolume() throws {
    var wall = Wall(start: [1, 1], end: [6, 1], thickness: 0.2, height: 2.5)
    wall.openings = [
        Opening(kind: .window, center: 1.5, width: 1, height: 1, sill: 1),
        Opening(kind: .door, center: 3.5, width: 0.9, height: 2),
        Opening(kind: .passage, center: 4.5, width: 0.5, height: 2.5),
    ]
    let floor = Floor(name: "F", elevation: 3, walls: [wall])
    let expected = 5 * 0.2 * 2.5 - 0.2 * (1 * 1 + 0.9 * 2 + 0.5 * 2.5)
    #expect(close(volume(of: floor), expected, 1e-4))
}

@Test func cornersMeetWithoutGapsOrOverlaps() throws {
    var builder = FloorBuilder()
    builder.exteriorThickness = 0.3
    let corners: [[PlanPoint]] = [
        [[0, 0], [4, 0], [4, 3], [0, 3]],
        [[0, 0], [5, 0], [5, 2], [2, 2], [2, 4], [0, 4]],
        [[0, 0], [5, 0.5], [4, 4], [1, 3]],  // No right angles.
    ]
    for shape in corners {
        let floor = try builder.build(name: "F", rooms: [.init("A", .living, shape)])
        let inner = floor.area(of: floor.rooms[0])
        // Same walls seen from outside give the outer edge.
        var outside = floor
        outside.rooms[0].boundary = floor.rooms[0].boundary.reversed().map {
            .init(wall: $0.wall, side: $0.side == .positive ? .negative : .positive)
        }
        let outer = outside.area(of: outside.rooms[0])
        #expect(close(volume(of: floor), (outer - inner) * builder.height, 1e-3))
    }
}

@Test func junctionsOfThreeAndFourWallsAreFilledOnce() throws {
    var builder = FloorBuilder()
    builder.exteriorThickness = 0.2
    builder.interiorThickness = 0.2
    let floor = try builder.build(
        name: "F",
        rooms: [
            .init("A", .living, x: 0...3, y: 0...3), .init("B", .living, x: 3...6, y: 0...3),
            .init("C", .living, x: 0...3, y: 3...6), .init("D", .living, x: 3...6, y: 3...6),
        ])
    let rooms = floor.rooms.reduce(0) { $0 + floor.area(of: $1) }
    #expect(close(volume(of: floor), (6.2 * 6.2 - rooms) * builder.height, 1e-3))
}

@Test func sharpCornersDoNotSpike() throws {
    let floor = try FloorBuilder().build(
        name: "F", rooms: [.init("A", .living, [[0, 0], [8, 0], [8, 0.6]])])
    for part in HomeScene.parts(for: Building(floors: [floor])) {
        for position in part.mesh.positions { #expect(position.x > -1.3 && position.x < 9.3) }
    }
}

@Test func coveredSidesKeepTheWallClosed() throws {
    var floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3)])
    floor.rooms[0].floorBuildUp = 0.05
    let edge = floor.rooms[0].boundary[0]
    let index = try #require(floor.walls.firstIndex { $0.id == edge.wall })
    floor.walls[index].openings = [Opening(kind: .window, center: 2, width: 1, height: 1, sill: 0.9)]
    var surfaces = RoomSurfaces(id: floor.rooms[0].id, walls: WallCovering(Covering(.paint, 0xff0000)))
    let tiles = Covering(.tiles, 0xffffff, pieces: .init(0.2, 0.1, joint: 0.002))
    surfaces.set(WallCovering(lower: tiles, height: 1.2), of: [edge])
    let parts = HomeScene.parts(for: Building(floors: [floor]), surfaces: [surfaces])
    let walls = parts.filter { $0.role == .exteriorWall }
    #expect(close(walls.reduce(0) { $0 + $1.mesh.volume }, volume(of: floor), 1e-4))
    #expect(walls.count { $0.covering?.kind == .paint } == 3)

    let tiled = try #require(walls.first { $0.covering == tiles })
    #expect(tiled.owner == "wall-\(edge.wall)")
    let heights = tiled.mesh.positions.map(\.y)
    #expect(close(Double(heights.max() ?? 0), 1.25, 1e-5) && heights.min() == 0)
    // 4 m with plaster off on both ends, minus the part of the window below 1.25 m.
    let size = try #require(CoveringTexture.size(of: tiles))
    let wall = floor.walls[index]
    let length = floor.outline(of: floor.rooms[0], .finished).map(\.x).max()! * 2 - 4
    let area = stride(from: 0, to: tiled.mesh.indices.count, by: 3).reduce(0.0) { total, start in
        let c = (0..<3).map { tiled.mesh.textureCoordinates[Int(tiled.mesh.indices[start + $0])] }
        let (a, b) = (c[1] - c[0], c[2] - c[0])
        // Positive when the picture isn't mirrored for whoever stands in the room.
        return total + Double(a.x * b.y - a.y * b.x) / 2
    }
    let expected = (min(length, wall.length) * 1.25 - 1 * 0.35) / (size.x * size.y)
    #expect(close(area, expected, expected * 0.03))
    // The first tile starts in the left corner, on the finished floor.
    let low = tiled.mesh.textureCoordinates.reduce(SIMD2<Float>(9, 9)) { pointwiseMin($0, $1) }
    #expect(close(Double(low.x), 0, 1e-5) && close(Double(low.y) * size.y, -0.05, 1e-5))
}

@Test func tilesRunOnWhereAnotherWallJoinsFromBehind() throws {
    let floor = try FloorBuilder().build(
        name: "F",
        rooms: [
            .init("A", .bathroom, x: 0...4, y: 0...3), .init("B", .living, x: 0...1.5, y: 3...6),
            .init("C", .living, x: 1.5...4, y: 3...6),
        ])
    let tiles = Covering(.tiles, 0xffffff, pieces: .init(0.37, 0.1, joint: 0.002))
    let surfaces = RoomSurfaces(id: floor.rooms[0].id, walls: WallCovering(tiles))
    let parts = HomeScene.parts(for: Building(floors: [floor]), surfaces: [surfaces])
        .filter { $0.covering != nil }
    #expect(parts.count == 5)
    // Corners two walls share have the same place in the pattern, or a new pattern starts there.
    var places: [SIMD3<Int>: [SIMD2<Float>]] = [:]
    for part in parts {
        for (position, place) in zip(part.mesh.positions, part.mesh.textureCoordinates) {
            let millimetres = (position * 1000).rounded(.toNearestOrEven)
            places[SIMD3<Int>(millimetres), default: []].append(place)
        }
    }
    let joint = places.filter { abs($0.key.x - 1500) < 100 }
    #expect(joint.count == 2)
    for (_, both) in joint { #expect(both.count == 2 && abs(both[0].x - both[1].x) < 1e-5) }
}

@Test func floorPatternsFollowTheLongestWall() throws {
    let turn = 0.3
    let corners = [[0, 0], [5, 0], [5, 3], [0, 3]].map { (p: [Double]) -> PlanPoint in
        [p[0] * cos(turn) - p[1] * sin(turn), p[0] * sin(turn) + p[1] * cos(turn)]
    }
    let floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, corners)])
    let boards = Covering(.wood, 0xffffff, pieces: .init(2, 0.2, joint: 0.001))
    let surfaces = RoomSurfaces(id: floor.rooms[0].id, floor: boards)
    let part = try #require(
        HomeScene.parts(for: Building(floors: [floor]), surfaces: [surfaces]).first { $0.covering == boards })
    let size = try #require(CoveringTexture.size(of: boards))
    let places = part.mesh.textureCoordinates.map { SIMD2<Double>($0) * size }
    let (low, high) = (places.reduce(places[0], pointwiseMin), places.reduce(places[0], pointwiseMax))
    #expect(close((high - low).x, 5, 0.01) && close((high - low).y, 3, 0.01))
}

@Test(arguments: DemoHome.allCases)
func demoScenesAreWellFormed(home: DemoHome) throws {
    let building = home.makeProject().building
    let parts = HomeScene.parts(for: building)
    #expect(Set(parts.map(\.id)).count == parts.count)
    for part in parts {
        let mesh = part.mesh
        #expect(!mesh.isEmpty)
        #expect(mesh.positions.count == mesh.normals.count)
        #expect(mesh.positions.count == mesh.textureCoordinates.count)
        #expect(mesh.indices.allSatisfy { $0 < mesh.positions.count })
        #expect(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        switch part.role {
        case .floor, .ceiling: break
        default: #expect(mesh.volume > 0)
        }
    }
    #expect(parts.count { if case .floor = $0.role { true } else { false } } == building.roomCount)
    #expect(HomeScene.parts(for: building) == parts, "Same input must give the same scene")
}

@Test func onlyWallsFacingTheCameraAreCutAway() throws {
    let floor = try FloorBuilder().build(name: "F", rooms: [.init("A", .living, x: 0...4, y: 0...3)])
    let walls = HomeScene.parts(for: Building(floors: [floor])).filter { $0.role == .exteriorWall }
    let hidden = walls.filter { HomeScene.isCutAway($0, towardCamera: [0, 1]) }
    #expect(hidden.count == 1)
    #expect(hidden.first?.outward == [0, 1])
    #expect(walls.count { HomeScene.isCutAway($0, towardCamera: [1, 1]) } == 2)
}

@Test func cameraFramesAndStaysInBounds() {
    let floors = DemoHome.apartment.makeProject().building.floors
    var tall = OrbitCamera()
    tall.frame(floors, aspect: 0.46)
    var wide = OrbitCamera()
    wide.frame(floors, aspect: 2)
    #expect(tall.distance > wide.distance)
    #expect(close(tall.target.x, 5.5, 1e-9))

    var camera = tall
    camera.orbit(horizontal: 100, vertical: 100)
    #expect(camera.elevation < .pi / 2)
    #expect(camera.position.y > 0)
    camera.orbit(horizontal: 0, vertical: -100)
    #expect(camera.position.y > 0, "The camera must not go under the floor")
    for _ in 0..<100 { camera.zoom(by: 2) }
    #expect(camera.distance == 1.5)
    camera.zoom(by: .nan)
    #expect(camera.distance == 1.5)
    for _ in 0..<100 { camera.pan(right: 5, down: 5) }
    #expect(camera.target.x >= 0 && camera.target.x <= 11)
}

@Test func draggingMovesTheHomeWithTheFinger() {
    var camera = OrbitCamera()
    camera.frame(DemoHome.apartment.makeProject().building.floors, aspect: 1)
    camera.orbit(horizontal: camera.azimuth, vertical: 0)  // Look along -z, so screen right is +x.
    let before = camera.target
    camera.pan(right: 0.1, down: 0)
    #expect(camera.target.x < before.x, "The view centre moves left when the home is dragged right")
    camera.pan(right: 0, down: 0.1)
    #expect(camera.target.z < before.z, "Dragging down brings the far side closer")
}

@Test func shiftedWallsKeepTheirVolumeAndPosition() throws {
    var floor = try FloorBuilder().build(
        name: "F",
        rooms: [.init("A", .living, x: 0...4, y: 0...3), .init("B", .living, x: 4...7, y: 0...3)])
    let plain = volume(of: floor)
    let before = floor.rooms.map { floor.area(of: $0) }
    let shared = try #require(floor.walls.firstIndex { floor.exteriorSides()[$0.id] == nil })
    floor.walls[shared].shift = 0.03
    let change = zip(floor.rooms, before).map { floor.area(of: $0) - $1 }
    #expect(close(abs(change[0]), 0.03 * 2.7, 1e-9))
    #expect(close(change[0] + change[1], 0, 1e-9), "One room gains what the other loses")
    #expect(close(volume(of: floor), plain, 1e-3), "Moving a wall sideways doesn't change its volume")
    let mesh = try #require(
        HomeScene.parts(for: Building(floors: [floor])).first { $0.role == .interiorWall }?.mesh)
    let x = mesh.positions.map { Double($0.x) }
    // The ends reach into the junction, so look at the middle of the wall's faces.
    let side = floor.walls[shared].normal(.positive).x
    #expect(close((x.min()! + x.max()!) / 2, 4 + 0.03 * side, 1e-6))
}

@Test(arguments: DemoHome.allCases, [0.46, 1, 2.1])
func theWholeHomeFitsOnScreenFromEverySide(home: DemoHome, aspect: Double) {
    let building = home.makeProject().building
    let points = HomeScene.parts(for: building).flatMap(\.mesh.positions).map { SIMD3<Double>($0) }
    var camera = OrbitCamera()
    camera.frame(building.floors, aspect: aspect)
    let halfHeight = tan(OrbitCamera.fieldOfViewDegrees * .pi / 360)
    for _ in 0..<12 {
        camera.orbit(horizontal: .pi / 6, vertical: 0)
        func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            [a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x]
        }
        func unit(_ a: SIMD3<Double>) -> SIMD3<Double> { a / (a * a).sum().squareRoot() }
        let forward = unit(camera.target - camera.position)
        let right = unit(cross(forward, [0, 1, 0]))
        let up = cross(right, forward)
        #expect(
            points.allSatisfy { point in
                let offset = point - camera.position
                let depth = (offset * forward).sum()
                return depth > 0 && abs((offset * up).sum()) < depth * halfHeight
                    && abs((offset * right).sum()) < depth * halfHeight * aspect
            })
    }
}

// MARK: Furniture

@Test func aFingerFindsTheItemItTouches() throws {
    let project = DemoHome.apartment.makeProject()
    let floor = project.building.floors[0]
    let sofa = Catalog.item("sofa-chaise-left")!.placed(on: floor.id, at: [2, 2])
    var lamp = Catalog.item("pendant-dome")!.placed(on: floor.id, at: [2, 2])
    lamp.elevation = 1.8
    let places = ItemScene.places(of: [sofa, lamp], in: project.building)
    #expect(places.count == 2)
    var camera = OrbitCamera()
    camera.frame(project.building.floors, aspect: 0.5)

    // A point in the world, to the screen and back.
    let goal = SIMD3<Double>(2.4, 0.3, 2.2)
    let forward = unit(camera.target - camera.position)
    let right = unit(cross(forward, [0, 1, 0]))
    let offset = goal - camera.position
    let depth = (offset * forward).sum() * tan(OrbitCamera.fieldOfViewDegrees * .pi / 360)
    let screen = SIMD2(
        (offset * right).sum() / depth / 0.5, (offset * cross(right, forward)).sum() / depth)
    let ray = camera.ray(through: screen, aspect: 0.5)
    let ground = try #require(ray.meets(height: 0.3))
    #expect((ground - [2.4, 2.2]).length < 1e-9)
    #expect(ItemScene.hit(ray, places)?.place.id == sofa.id)
    #expect(ItemScene.hit(Ray(origin: [2, 5, 2], direction: [0, -1, 0]), places)?.place.id == lamp.id)
    #expect(ItemScene.hit(Ray(origin: [9, 5, 9], direction: [0, -1, 0]), places) == nil)
}

@Test func mirroredItemsKeepTheirVolume() {
    var item = Catalog.item("sofa-chaise-left")!.placed(on: UUID(), at: .zero)
    let plain = FurnitureMesher.parts(item)
    item.isMirrored = true
    for (a, b) in zip(plain, FurnitureMesher.parts(item)) {
        #expect(abs(a.mesh.volume - b.mesh.volume) < 1e-4)
        #expect(a.mesh.positions[0].x == -b.mesh.positions[0].x)
    }
}

@Test func thingsOnOutsideWallsDisappearWithThem() {
    let project = DemoHome.studio.makeFurnishedProject()
    let places = ItemScene.places(of: project.items, in: project.building)
    let curtain = places.first { $0.item.shape == .curtain }
    #expect(curtain?.outward.map { ($0 - [0, -1]).length < 1e-9 } == true)
    #expect(places.filter { $0.item.mount == .floor }.allSatisfy { $0.outward == nil })
}

@Test func theHomeIsShownFinished() throws {
    var building = DemoHome.studio.makeProject().building
    building.floors[0].rooms[0].floorBuildUp = 0.08
    building.floors[0].rooms[0].ceilingBuildUp = 0.1
    let room = building.floors[0].rooms[0]
    let parts = HomeScene.parts(for: building)
    let floor = try #require(parts.first { $0.id == "floor-\(room.id)" })
    let ceiling = try #require(parts.first { $0.id == "ceiling-\(room.id)" })
    #expect(abs(floor.mesh.positions[0].y - 0.08) < 1e-6)
    #expect(abs(Double(ceiling.mesh.positions[0].y) - room.ceilingHeight + 0.1) < 1e-6)
}
