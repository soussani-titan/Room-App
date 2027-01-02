import Foundation

/// Triangles in world space: metres, Y up, counter-clockwise when seen from the front.
public struct MeshData: Sendable, Equatable {
    public private(set) var positions: [SIMD3<Float>] = []
    public private(set) var normals: [SIMD3<Float>] = []
    /// In metres, so textures keep their real size.
    public private(set) var textureCoordinates: [SIMD2<Float>] = []
    public private(set) var indices: [UInt32] = []

    public init() {}

    /// A surface of one colour, which needs no texture coordinates.
    init(positions: [SIMD3<Float>], normals: [SIMD3<Float>], indices: [UInt32]) {
        self.positions = positions
        self.normals = normals
        self.indices = indices
        textureCoordinates = Array(repeating: .zero, count: positions.count)
    }

    public var isEmpty: Bool { indices.isEmpty }
    public var triangleCount: Int { indices.count / 3 }

    /// Adds a flat convex polygon facing `normal`, whatever order the corners are in.
    mutating func addPolygon(
        _ corners: [SIMD3<Double>], normal: SIMD3<Double>, uAxis: SIMD3<Double>, vAxis: SIMD3<Double>
    ) {
        guard corners.count > 2 else { return }
        addTriangles(
            corners, (1..<corners.count - 1).flatMap { [0, $0, $0 + 1] }, normal: normal, uAxis: uAxis,
            vAxis: vAxis)
    }

    mutating func addTriangles(
        _ corners: [SIMD3<Double>], _ triangles: [Int], normal: SIMD3<Double>, uAxis: SIMD3<Double>,
        vAxis: SIMD3<Double>
    ) {
        let base = UInt32(positions.count)
        for corner in corners {
            positions.append(SIMD3<Float>(corner))
            normals.append(SIMD3<Float>(normal))
            textureCoordinates.append([
                Float((corner * uAxis).sum()), Float((corner * vAxis).sum()),
            ])
        }
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let (a, b, c) = (triangles[start], triangles[start + 1], triangles[start + 2])
            let facing = cross(corners[b] - corners[a], corners[c] - corners[a])
            let isFront = (facing * normal).sum() >= 0
            indices += [base + UInt32(a), base + UInt32(isFront ? b : c), base + UInt32(isFront ? c : b)]
        }
    }

    /// Adds triangles whose corners have their own normals. Each triangle faces the way they point.
    mutating func addSmooth(
        _ vertices: [(point: SIMD3<Double>, normal: SIMD3<Double>, uv: SIMD2<Double>)], _ triangles: [Int]
    ) {
        let base = UInt32(positions.count)
        for vertex in vertices {
            positions.append(SIMD3<Float>(vertex.point))
            normals.append(SIMD3<Float>(vertex.normal))
            textureCoordinates.append(SIMD2<Float>(vertex.uv))
        }
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let (a, b, c) = (triangles[start], triangles[start + 1], triangles[start + 2])
            let facing = cross(
                vertices[b].point - vertices[a].point, vertices[c].point - vertices[a].point)
            // Where a cone ends in a point, two corners coincide.
            guard (facing * facing).sum() > 1e-20 else { continue }
            let normal = vertices[a].normal + vertices[b].normal + vertices[c].normal
            let isFront = (facing * normal).sum() >= 0
            indices += [base + UInt32(a), base + UInt32(isFront ? b : c), base + UInt32(isFront ? c : b)]
        }
    }

    mutating func add(_ other: MeshData) {
        let base = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        textureCoordinates += other.textureCoordinates
        indices += other.indices.map { base + $0 }
    }

    /// Moves every face forward, out of the surface it lies on.
    mutating func lift(by distance: Float) {
        for index in positions.indices { positions[index] += normals[index] * distance }
    }

    mutating func clamp(_ low: SIMD3<Float>, _ high: SIMD3<Float>) {
        for index in positions.indices {
            positions[index] = pointwiseMin(pointwiseMax(positions[index], low), high)
        }
    }

    /// With texture coordinates that count repeats of a picture, for a flat mesh.
    /// - Parameters:
    ///   - origin: where the first picture starts.
    ///   - angle: how far the picture is turned, in radians.
    func mapped(
        from origin: SIMD3<Double>, uAxis: SIMD3<Double>, vAxis: SIMD3<Double>, angle: Double,
        size: SIMD2<Double>
    ) -> MeshData {
        let (c, s) = (cos(angle), sin(angle))
        var mesh = self
        for index in positions.indices {
            let place = SIMD3<Double>(positions[index]) - origin
            let (u, v) = ((place * uAxis).sum(), (place * vAxis).sum())
            mesh.textureCoordinates[index] = SIMD2<Float>(SIMD2(u * c + v * s, v * c - u * s) / size)
        }
        return mesh
    }

    /// Turned by a plan angle around the vertical axis, then moved.
    public func turned(by angle: Double, movedBy offset: SIMD3<Double>) -> MeshData {
        let (c, s) = (Float(cos(angle)), Float(sin(angle)))
        let base = SIMD3<Float>(offset)
        func turn(_ v: SIMD3<Float>) -> SIMD3<Float> { [v.x * c - v.z * s, v.y, v.x * s + v.z * c] }
        var mesh = self
        for index in positions.indices {
            mesh.positions[index] = turn(positions[index]) + base
            mesh.normals[index] = turn(normals[index])
        }
        return mesh
    }

    /// Left and right swapped.
    var mirrored: MeshData {
        var mesh = self
        for index in positions.indices {
            mesh.positions[index].x.negate()
            mesh.normals[index].x.negate()
        }
        // Mirroring turns triangles inside out.
        for start in stride(from: 0, to: indices.count, by: 3) { mesh.indices.swapAt(start + 1, start + 2) }
        return mesh
    }

    /// Enclosed volume. Only meaningful for a closed mesh.
    var volume: Double {
        stride(from: 0, to: indices.count, by: 3).reduce(0) { total, start in
            let corners = (0..<3).map { SIMD3<Double>(positions[Int(indices[start + $0])]) }
            return total + (corners[0] * cross(corners[1], corners[2])).sum() / 6
        }
    }
}
