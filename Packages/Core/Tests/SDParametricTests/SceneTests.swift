import Foundation
import SDCore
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
