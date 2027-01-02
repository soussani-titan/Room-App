import Foundation
import SDCore

/// Measures between two points in space, in the model and through the camera.
public struct SpaceRuler: Sendable, Equatable {
    public private(set) var start: SIMD3<Double>?
    public private(set) var end: SIMD3<Double>?

    public init() {}

    /// Sets one end after the other. A third point starts again.
    public mutating func add(_ point: SIMD3<Double>) {
        if start == nil || end != nil {
            start = point
            end = nil
        } else {
            end = point
        }
    }

    public mutating func clear() { self = SpaceRuler() }

    public struct Lengths: Sendable, Equatable {
        public let direct: Double
        public let level: Double
        public let upright: Double
        /// True when it makes sense to show the level and upright parts as well.
        public var isSloped: Bool { level > 0.02 && upright > 0.02 }
    }

    public var lengths: Lengths? { end.flatMap(lengths) }

    /// To a point that isn't set yet, for a live preview.
    public func lengths(to point: SIMD3<Double>) -> Lengths? {
        guard let start else { return nil }
        let way = point - start
        return Lengths(
            direct: (way * way).sum().squareRoot(), level: (way.x * way.x + way.z * way.z).squareRoot(),
            upright: abs(way.y))
    }
}

/// A flat surface in space, for example a wall the camera found.
public struct FlatSurface: Sendable, Equatable {
    public var point: SIMD3<Double>
    /// One metre long.
    public var normal: SIMD3<Double>

    public init(point: SIMD3<Double>, normal: SIMD3<Double>) {
        self.point = point
        self.normal = normal
    }

    func distance(to other: SIMD3<Double>) -> Double { dot(normal, other - point) }
}

public enum PointSnapper {
    /// Moves a point onto the edges and corners where surfaces meet.
    ///
    /// Surfaces come from many readings, so where they meet is more exact than any one reading.
    /// - Parameter surfaces: only ones that reach near the point.
    public static func snap(
        _ point: SIMD3<Double>, to surfaces: [FlatSurface], reach: Double
    ) -> SIMD3<Double> {
        let near = surfaces.filter { abs($0.distance(to: point)) < reach }
            .sorted { abs($0.distance(to: point)) < abs($1.distance(to: point)) }
        var used: [FlatSurface] = []
        for surface in near where used.allSatisfy({ abs(dot($0.normal, surface.normal)) < 0.5 }) {
            used.append(surface)
            if used.count == 3 { break }
        }
        var result = point
        // Going back and forth between surfaces that are nearly square ends where they meet.
        for _ in 0..<12 {
            for surface in used { result -= surface.normal * surface.distance(to: result) }
        }
        let moved = result - point
        return dot(moved, moved).squareRoot() < 2 * reach ? result : point
    }

    /// The point of the home along a line of sight, pulled to corners and edges.
    /// - Parameters:
    ///   - meshes: what is visible.
    ///   - reach: how far it is pulled, in metres per metre of distance.
    public static func hit(_ ray: Ray, _ meshes: [MeshData], reach: Double) -> SIMD3<Double>? {
        var best: (distance: Double, corners: [SIMD3<Double>])?
        for mesh in meshes {
            for index in stride(from: 0, to: mesh.indices.count - 2, by: 3) {
                let corners = (0..<3).map { SIMD3<Double>(mesh.positions[Int(mesh.indices[index + $0])]) }
                guard let distance = distance(ray, corners), distance < best?.distance ?? .infinity else {
                    continue
                }
                best = (distance, corners)
            }
        }
        guard let best else { return nil }
        let point = ray.origin + ray.direction * best.distance
        let pull = reach * best.distance
        func away(_ other: SIMD3<Double>) -> Double { length(other - point) }
        // Corners of the whole surface, not only of the one triangle.
        let around = meshes.flatMap { $0.positions.map { SIMD3<Double>($0) } }
        if let corner = around.min(by: { away($0) < away($1) }), away(corner) < pull { return corner }
        let edges = (0..<3).map { nearest(to: point, best.corners[$0], best.corners[($0 + 1) % 3]) }
        // The line between two triangles of one wall isn't an edge anybody can see.
        let normal = cross(best.corners[1] - best.corners[0], best.corners[2] - best.corners[0])
        for (index, edge) in edges.enumerated().sorted(by: { away($0.element) < away($1.element) })
        where away(edge) < pull {
            let (a, b) = (best.corners[index], best.corners[(index + 1) % 3])
            if !isInside(a, b, normal, meshes) { return edge }
        }
        return point
    }

    /// Where a line of sight meets a mesh first, and which way the mesh faces there.
    static func surface(_ ray: Ray, _ mesh: MeshData) -> (distance: Double, normal: SIMD3<Double>)? {
        var best: (distance: Double, normal: SIMD3<Double>)?
        for index in stride(from: 0, to: mesh.indices.count - 2, by: 3) {
            let corners = (0..<3).map { SIMD3<Double>(mesh.positions[Int(mesh.indices[index + $0])]) }
            guard let distance = distance(ray, corners), distance < best?.distance ?? .infinity else {
                continue
            }
            best = (distance, SIMD3<Double>(mesh.normals[Int(mesh.indices[index])]))
        }
        return best
    }

    /// True when another triangle of the same flat surface goes on behind this side.
    private static func isInside(
        _ a: SIMD3<Double>, _ b: SIMD3<Double>, _ normal: SIMD3<Double>, _ meshes: [MeshData]
    ) -> Bool {
        let middle = (a + b) / 2
        let out = unit(cross(b - a, normal)) * 0.002
        let up = unit(normal)
        return [out, -out].allSatisfy { side in
            let ray = Ray(origin: middle + side + up * 0.001, direction: -up)
            return meshes.contains { mesh in
                stride(from: 0, to: mesh.indices.count - 2, by: 3).contains { index in
                    let corners = (0..<3).map {
                        SIMD3<Double>(mesh.positions[Int(mesh.indices[index + $0])])
                    }
                    return distance(ray, corners).map { $0 < 0.002 } ?? false
                }
            }
        }
    }

    private static func nearest(
        to point: SIMD3<Double>, _ a: SIMD3<Double>, _ b: SIMD3<Double>
    ) -> SIMD3<Double> {
        let way = b - a
        let share = dot(way, way) > 0 ? dot(point - a, way) / dot(way, way) : 0
        return a + way * min(max(share, 0), 1)
    }

    /// Where a line of sight goes through a triangle, from either side.
    private static func distance(_ ray: Ray, _ corners: [SIMD3<Double>]) -> Double? {
        let (a, b) = (corners[1] - corners[0], corners[2] - corners[0])
        let p = cross(ray.direction, b)
        let scale = dot(a, p)
        guard abs(scale) > 1e-12 else { return nil }
        let offset = ray.origin - corners[0]
        let u = dot(offset, p) / scale
        guard u >= 0, u <= 1 else { return nil }
        let q = cross(offset, a)
        let v = dot(ray.direction, q) / scale
        guard v >= 0, u + v <= 1 else { return nil }
        let distance = dot(b, q) / scale
        return distance > 1e-9 ? distance : nil
    }
}
