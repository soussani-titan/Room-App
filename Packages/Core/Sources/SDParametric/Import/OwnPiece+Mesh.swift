import Foundation
import SDCatalog
import SDCore

extension OwnPiece {
    /// Its surface in a size, round where it is round and sharp at edges.
    func meshes(size: SIMD3<Double>) -> [FurnitureMesher.Part] {
        parts.compactMap { part in
            let triangles = part.triangles
            guard !triangles.isEmpty else { return nil }
            let points = part.points.map { ($0 - [0.5, 0, 0.5]) * size }
            return .init(slot: part.slot, mesh: Self.mesh(points, triangles))
        }
    }

    /// Faces that meet at a smaller angle than this look like one.
    private static let crease = cos(40.0 * .pi / 180)

    private static func mesh(_ points: [SIMD3<Double>], _ triangles: [UInt32]) -> MeshData {
        let count = triangles.count / 3
        var around = [[Int32]](repeating: [], count: points.count)
        var directions: [SIMD3<Double>] = []
        var areas: [SIMD3<Double>] = []
        directions.reserveCapacity(count)
        areas.reserveCapacity(count)
        for face in 0..<count {
            let corners = (0..<3).map { points[Int(triangles[face * 3 + $0])] }
            let area = cross(corners[1] - corners[0], corners[2] - corners[0])
            areas.append(area)
            directions.append(unit(area))
            for place in 0..<3 { around[Int(triangles[face * 3 + place])].append(Int32(face)) }
        }
        var (positions, normals, indices): ([SIMD3<Float>], [SIMD3<Float>], [UInt32]) = ([], [], [])
        indices.reserveCapacity(triangles.count)
        /// Corners made so far at each point.
        var made = [[UInt32]](repeating: [], count: points.count)
        for face in 0..<count {
            for place in 0..<3 {
                let corner = Int(triangles[face * 3 + place])
                var sum = SIMD3<Double>.zero
                for other in around[corner]
                where (directions[Int(other)] * directions[face]).sum() > crease {
                    sum += areas[Int(other)]
                }
                let normal = SIMD3<Float>(length(sum) > 0 ? unit(sum) : directions[face])
                let same = made[corner].first { index in
                    let apart = normals[Int(index)] - normal
                    return (apart * apart).sum() < 1e-4
                }
                if let same {
                    indices.append(same)
                } else {
                    let index = UInt32(positions.count)
                    positions.append(SIMD3<Float>(points[corner]))
                    normals.append(normal)
                    made[corner].append(index)
                    indices.append(index)
                }
            }
        }
        return MeshData(positions: positions, normals: normals, indices: indices)
    }
}
