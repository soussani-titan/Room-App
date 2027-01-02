import Foundation
import SDCore

/// Puts a photo back on the walls, floor and ceiling it shows, so that one can see what is behind the
/// plaster later.
public enum PhotoMesher {
    /// Small enough that the picture isn't bent between two corners.
    private static let cell = 0.1

    /// - Parameter gap: how far in front of the bare surfaces.
    /// - Returns: what the photo shows of its room. Texture coordinates are those of the picture.
    public static func mesh(_ photo: SitePhoto, in floor: Floor, gap: Double = 0) -> MeshData {
        var mesh = MeshData()
        let here: PlanPoint = [photo.eye.x, photo.eye.z]
        let room = floor.rooms.first { $0.id == photo.room } ?? floor.room(at: here)
        guard let room else { return mesh }
        let sides = floor.sides(of: room)
        let (low, high) = (floor.elevation, floor.elevation + room.ceilingHeight)
        for (index, side) in sides.enumerated() {
            let others = sides.enumerated().filter { $0.offset != index }.map(\.element)
            let (inward, along) = (side.inward, side.direction)
            for (from, to) in steps(0, side.length) {
                let middle = side.start + along * ((from + to) / 2)
                guard !others.contains(where: { isBetween($0, here, middle + inward * 0.01) }) else {
                    continue
                }
                let (a, b) = (side.start + along * from, side.start + along * to)
                for (bottom, top) in steps(low, room.type.isOutdoor ? low + 1 : high) {
                    add(
                        [[a.x, bottom, a.y], [b.x, bottom, b.y], [b.x, top, b.y], [a.x, top, a.y]],
                        normal: [inward.x, 0, inward.y], photo, gap, to: &mesh)
                }
            }
        }
        let outline = floor.outline(of: room)
        guard let bounds = PlanGeometry.bounds(outline) else { return mesh }
        for (height, up) in room.type.isOutdoor ? [(low, 1.0)] : [(low, 1.0), (high, -1)] {
            for (left, right) in steps(bounds.min.x, bounds.max.x) {
                for (near, far) in steps(bounds.min.y, bounds.max.y) {
                    let middle: PlanPoint = [(left + right) / 2, (near + far) / 2]
                    guard PlanGeometry.contains(outline, middle),
                        !sides.contains(where: { isBetween($0, here, middle) })
                    else { continue }
                    add(
                        [
                            [left, height, near], [right, height, near], [right, height, far],
                            [left, height, far],
                        ],
                        normal: [0, up, 0], photo, gap, to: &mesh)
                }
            }
        }
        return mesh
    }

    private static func steps(_ from: Double, _ to: Double) -> [(Double, Double)] {
        let count = max(Int(((to - from) / cell).rounded(.up)), 1)
        let step = (to - from) / Double(count)
        return (0..<count).map { (from + Double($0) * step, from + Double($0 + 1) * step) }
    }

    /// Whether a wall is in the line of sight.
    private static func isBetween(_ side: RoomSide, _ eye: PlanPoint, _ point: PlanPoint) -> Bool {
        let (way, wall) = (point - eye, side.end - side.start)
        let turn = way.cross(wall)
        guard abs(turn) > 1e-9 else { return false }
        let ahead = (side.start - eye).cross(wall) / turn
        let along = (side.start - eye).cross(way) / turn
        return ahead > 1e-6 && ahead < 1 - 1e-6 && along > 0 && along < 1
    }

    /// Adds the part of a flat piece that is in the picture.
    private static func add(
        _ corners: [SIMD3<Double>], normal: SIMD3<Double>, _ photo: SitePhoto, _ gap: Double,
        to mesh: inout MeshData
    ) {
        let middle = corners.reduce(SIMD3<Double>.zero, +) / Double(corners.count)
        let way = photo.eye - middle
        let distance = (way * way).sum().squareRoot()
        // Seen along the surface, a few pixels would be drawn out over metres.
        guard distance > 0.05, (way * normal).sum() / distance > 0.15 else { return }
        let edges = photo.edges
        let limits: [(SIMD3<Double>) -> Double] = [
            { $0.z - 0.05 }, { $0.x + edges.left * $0.z }, { edges.right * $0.z - $0.x },
            { $0.y + edges.bottom * $0.z }, { edges.top * $0.z - $0.y },
        ]
        var shape = corners
        for limit in limits {
            shape = clipped(shape) { limit(photo.seen($0)) }
            if shape.count < 3 { return }
        }
        let vertices = shape.map { point in
            (point: point + normal * gap, normal: normal, uv: photo.spot(of: point) ?? .zero)
        }
        mesh.addSmooth(vertices, (1..<shape.count - 1).flatMap { [0, $0, $0 + 1] })
    }

    /// The part of a shape where a value isn't negative.
    private static func clipped(
        _ shape: [SIMD3<Double>], _ value: (SIMD3<Double>) -> Double
    ) -> [SIMD3<Double>] {
        let values = shape.map(value)
        if values.allSatisfy({ $0 >= 0 }) { return shape }
        var result: [SIMD3<Double>] = []
        for index in shape.indices {
            let next = (index + 1) % shape.count
            let (a, b) = (values[index], values[next])
            if a >= 0 { result.append(shape[index]) }
            if (a >= 0) != (b >= 0) {
                let way = shape[next] - shape[index]
                result.append(shape[index] + way * (a / (a - b)))
            }
        }
        return result
    }
}
