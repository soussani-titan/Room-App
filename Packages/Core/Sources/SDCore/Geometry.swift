import Foundation

/// A point on the floor plan, in metres.
///
/// Plan x is world x and plan y is world z (ARKit axes, Y up). Seen from above with
/// x to the right, plan y points down the page.
public typealias PlanPoint = SIMD2<Double>

extension SIMD2<Double> {
    public var length: Double { (self * self).sum().squareRoot() }

    public var normalized: Self {
        let length = length
        return length > 0 ? self / length : .zero
    }

    /// The vector turned a quarter turn. It points to a wall's `.positive` side.
    public var perpendicular: Self { [-y, x] }

    public func dot(_ other: Self) -> Double { (self * other).sum() }
    public func cross(_ other: Self) -> Double { x * other.y - y * other.x }
}

/// A plan's position in world coordinates: turned by `angle`, then moved to `origin`.
public struct PlanFrame: Codable, Sendable, Equatable {
    public var origin: PlanPoint
    /// Radians, turning from +x towards +y.
    public var angle: Double

    public init(origin: PlanPoint, angle: Double) {
        self.origin = origin
        self.angle = angle
    }

    public func toWorld(_ point: PlanPoint) -> PlanPoint { origin + Self.turn(point, by: angle) }
    public func toPlan(_ point: PlanPoint) -> PlanPoint { Self.turn(point - origin, by: -angle) }

    public static func turn(_ point: PlanPoint, by angle: Double) -> PlanPoint {
        [point.x * cos(angle) - point.y * sin(angle), point.x * sin(angle) + point.y * cos(angle)]
    }
}

public enum PlanGeometry {
    /// Lengths below this are treated as zero. One tenth of a millimetre.
    public static let tolerance = 1e-4
    /// Walls that turn by less than this run straight on. Sine of two degrees.
    public static let straight = 0.035

    /// Where two infinite lines cross, or nil when they are (nearly) parallel.
    public static func intersection(
        _ p: PlanPoint, _ direction: PlanPoint, _ q: PlanPoint, _ otherDirection: PlanPoint
    ) -> PlanPoint? {
        let a = direction.normalized
        let b = otherDirection.normalized
        let cross = a.cross(b)
        guard abs(cross) > 1e-3 else { return nil }
        return p + a * ((q - p).cross(b) / cross)
    }

    /// Drops points that lie on a straight line between their neighbours.
    public static func removingStraightPoints(_ polygon: [PlanPoint]) -> [PlanPoint] {
        guard polygon.count > 3 else { return polygon }
        return polygon.indices.filter { index in
            let previous = polygon[(index + polygon.count - 1) % polygon.count]
            let next = polygon[(index + 1) % polygon.count]
            return distance(from: polygon[index], toSegment: previous, next) > tolerance
        }.map { polygon[$0] }
    }

    public static func distance(from point: PlanPoint, toSegment a: PlanPoint, _ b: PlanPoint) -> Double {
        let length = (b - a).length
        guard length > 0 else { return (point - a).length }
        let along = min(max((b - a).normalized.dot(point - a), 0), length)
        return (point - a - (b - a).normalized * along).length
    }

    /// Shoelace area. Positive when the polygon turns from +x towards +y.
    public static func signedArea(_ polygon: [PlanPoint]) -> Double {
        guard polygon.count > 2 else { return 0 }
        return polygon.indices.reduce(0) { sum, index in
            sum + polygon[index].cross(polygon[(index + 1) % polygon.count])
        } / 2
    }

    public static func bounds(_ points: [PlanPoint]) -> (min: PlanPoint, max: PlanPoint)? {
        guard let first = points.first else { return nil }
        return points.reduce((first, first)) { bounds, point in
            (pointwiseMin(bounds.0, point), pointwiseMax(bounds.1, point))
        }
    }

    public static func contains(_ polygon: [PlanPoint], _ point: PlanPoint) -> Bool {
        var inside = false
        var previous = polygon.last ?? .zero
        for current in polygon {
            if (current.y > point.y) != (previous.y > point.y),
                point.x < (previous.x - current.x) * (point.y - current.y) / (previous.y - current.y)
                    + current.x
            {
                inside.toggle()
            }
            previous = current
        }
        return inside
    }

    /// A point well inside a polygon, as far from the edges as possible.
    public static func labelPoint(in polygon: [PlanPoint]) -> PlanPoint {
        guard let bounds = bounds(polygon) else { return .zero }
        func clearance(_ point: PlanPoint) -> Double {
            guard contains(polygon, point) else { return -1 }
            return polygon.indices.map {
                distance(from: point, toSegment: polygon[$0], polygon[($0 + 1) % polygon.count])
            }.min() ?? 0
        }
        var best = (bounds.min + bounds.max) / 2
        var clear = clearance(best)
        var step = (bounds.max - bounds.min) / 2
        // A grid first, then closer and closer around the best point.
        for round in 0..<5 {
            let center = best
            for x in -4...4 {
                for y in -4...4 {
                    let point = center + step * [Double(x) / 4, Double(y) / 4]
                    let distance = clearance(point)
                    if distance > clear + 1e-6 { (best, clear) = (point, distance) }
                }
            }
            step *= round == 0 ? 0.3 : 0.4
        }
        return best
    }

    /// The area covered by both polygons, counted in 10 cm squares.
    public static func sharedArea(_ a: [PlanPoint], _ b: [PlanPoint]) -> Double {
        guard let first = bounds(a), let second = bounds(b) else { return 0 }
        let low = pointwiseMax(first.min, second.min)
        let high = pointwiseMin(first.max, second.max)
        guard low.x < high.x, low.y < high.y else { return 0 }
        let step = 0.1
        var shared = 0
        for x in stride(from: low.x + step / 2, to: high.x, by: step) {
            for y in stride(from: low.y + step / 2, to: high.y, by: step)
            where contains(a, [x, y]) && contains(b, [x, y]) {
                shared += 1
            }
        }
        return Double(shared) * step * step
    }

    /// Ear-clipping triangulation of a simple polygon in either winding.
    /// Returns vertex indices, three per triangle, all turning from +x towards +y.
    public static func triangulate(_ polygon: [PlanPoint]) -> [Int] {
        var remaining = Array(polygon.indices)
        if signedArea(polygon) < 0 { remaining.reverse() }
        var triangles: [Int] = []
        while remaining.count > 3 {
            let count = remaining.count
            let ear = (0..<count).first { position in
                let a = polygon[remaining[(position + count - 1) % count]]
                let b = polygon[remaining[position]]
                let c = polygon[remaining[(position + 1) % count]]
                guard (b - a).cross(c - b) > 1e-12 else { return false }
                return !remaining.contains { index in
                    let p = polygon[index]
                    guard p != a, p != b, p != c else { return false }
                    return (b - a).cross(p - a) >= 0 && (c - b).cross(p - b) >= 0
                        && (a - c).cross(p - c) >= 0
                }
            }
            if let ear {
                triangles += [
                    remaining[(ear + count - 1) % count], remaining[ear], remaining[(ear + 1) % count],
                ]
                remaining.remove(at: ear)
            } else if let flat = (0..<count).first(where: { position in
                let a = polygon[remaining[(position + count - 1) % count]]
                let b = polygon[remaining[position]]
                let c = polygon[remaining[(position + 1) % count]]
                return abs((b - a).cross(c - b)) <= 1e-12
            }) {
                remaining.remove(at: flat)  // A point on a straight edge adds no area.
            } else {
                return triangles  // Self-intersecting input; keep what is valid.
            }
        }
        if remaining.count == 3 { triangles += remaining }
        return triangles
    }
}
