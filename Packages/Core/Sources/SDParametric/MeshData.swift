/// Triangles in world space: metres, Y up, counter-clockwise when seen from the front.
public struct MeshData: Sendable, Equatable {
    public private(set) var positions: [SIMD3<Float>] = []
    public private(set) var normals: [SIMD3<Float>] = []
    /// In metres, so textures keep their real size.
    public private(set) var textureCoordinates: [SIMD2<Float>] = []
    public private(set) var indices: [UInt32] = []

    public init() {}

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

    /// Enclosed volume. Only meaningful for a closed mesh.
    var volume: Double {
        stride(from: 0, to: indices.count, by: 3).reduce(0) { total, start in
            let corners = (0..<3).map { SIMD3<Double>(positions[Int(indices[start + $0])]) }
            return total + (corners[0] * cross(corners[1], corners[2])).sum() / 6
        }
    }
}

private func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    [a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x]
}
