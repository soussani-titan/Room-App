import Foundation
import SDCore
import Testing

@testable import SDParametric

struct PhotoMesherTests {
    /// 4 by 5 metres with a 1 by 2 metre corner cut out at the far right.
    private let floor: Floor = {
        let corners: [PlanPoint] = [[0, 0], [3, 0], [3, 2], [4, 2], [4, 5], [0, 5]]
        let walls = corners.indices.map {
            Wall(start: corners[$0], end: corners[($0 + 1) % corners.count], thickness: 0, height: 2.5)
        }
        let outline = Room(
            name: "Room", type: .living, boundary: walls.map { .init(wall: $0.id, side: .positive) },
            ceilingHeight: 2.5)
        return Floor(name: "Floor", walls: walls, rooms: [outline])
    }()

    /// Looks along plan -y, at the wall from (0, 0) to (3, 0).
    private func photo(at eye: SIMD3<Double>, _ reach: Double = 0.5) -> SitePhoto {
        SitePhoto(
            floor: floor.id, room: floor.rooms[0].id, eye: eye, right: [1, 0, 0], up: [0, 1, 0],
            edges: .init(left: reach, right: reach, top: reach, bottom: reach))
    }

    private func area(_ mesh: MeshData) -> Double {
        stride(from: 0, to: mesh.indices.count, by: 3).reduce(0) { sum, start in
            let corners = (0..<3).map { SIMD3<Double>(mesh.positions[Int(mesh.indices[start + $0])]) }
            let turned = cross(corners[1] - corners[0], corners[2] - corners[0])
            return sum + length(turned) / 2
        }
    }

    @Test func aPhotoFromTheFrontCoversWhatItShows() {
        let photo = photo(at: [1.5, 1.25, 2])
        #expect(photo.ahead == [0, 0, -1])
        let mesh = PhotoMesher.mesh(photo, in: floor)
        // Two metres away, half a metre to each side for every metre.
        #expect(abs(area(mesh) - 4) < 0.001)
        for (point, uv) in zip(mesh.positions, mesh.textureCoordinates) {
            #expect(abs(point.z) < 1e-6)
            #expect(abs(uv.x - (point.x - 0.5) / 2) < 1e-5)
            #expect(abs(uv.y - (point.y - 0.25) / 2) < 1e-5)
        }
        #expect(mesh.normals.allSatisfy { $0 == [0, 0, 1] })
    }

    @Test func wallsHideWhatIsBehindThem() {
        // From the right half of the room, the cut out corner is in the way.
        let mesh = PhotoMesher.mesh(photo(at: [3.5, 1.25, 4.5], 1), in: floor)
        for triangle in stride(from: 0, to: mesh.indices.count, by: 3) {
            let points = (0..<3).map { mesh.positions[Int(mesh.indices[triangle + $0])] }
            let middle = (points[0] + points[1] + points[2]) / 3
            guard middle.z < 0.01 else { continue }
            // The line past the corner at (3, 2) meets the far wall at x = 2.6.
            #expect(middle.x < 2.7)
        }
        #expect(mesh.positions.contains { $0.z > 1.99 && $0.z < 2.01 && $0.x > 3.1 })
    }

    @Test func picturesStandUpright() {
        // In portrait, the right side of ARKit's picture is the lower end of the phone.
        var photo = SitePhoto(
            floor: floor.id, room: nil, eye: .zero, right: [0, -1, 0], up: [1, 0, 0],
            edges: .init(size: [1920, 1440], focal: [1400, 1400], middle: [950, 730]))
        let before = photo
        let point: SIMD3<Double> = [0.2, 0.5, -2]
        let old = before.spot(of: point)!
        #expect(photo.makeUpright() == 1)
        #expect(photo.up == [0, 1, 0] && photo.right == [1, 0, 0])
        #expect(photo.ahead == before.ahead)
        // Turned clockwise, the left side becomes the upper one.
        let new = photo.spot(of: point)!
        #expect(abs(new.x - old.y) < 1e-9 && abs(new.y - (1 - old.x)) < 1e-9)
        #expect(photo.makeUpright() == 0)
    }
}
