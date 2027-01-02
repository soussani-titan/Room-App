import Foundation
import SDCore

/// Spans of sizes that the user can change. Where a part has no room left, its span is empty instead
/// of stopping the app.
func ... (low: Double, high: Double) -> ClosedRange<Double> {
    low <= high ? ClosedRange(uncheckedBounds: (low, high)) : ClosedRange(uncheckedBounds: (low, low))
}

/// Builds furniture out of simple solids.
///
/// Everything is in metres around the middle of the item's base: x to the right as seen from the
/// front, y up, and z towards the front.
struct Shaper {
    private(set) var meshes: [(slot: Slot, mesh: MeshData)] = []
    private var transform = Transform()

    struct Transform {
        var x: SIMD3<Double> = [1, 0, 0]
        var y: SIMD3<Double> = [0, 1, 0]
        var z: SIMD3<Double> = [0, 0, 1]
        var origin: SIMD3<Double> = .zero

        func turn(_ vector: SIMD3<Double>) -> SIMD3<Double> { x * vector.x + y * vector.y + z * vector.z }
        func place(_ point: SIMD3<Double>) -> SIMD3<Double> { origin + turn(point) }
    }

    /// Everything made in `body` is moved, and turned around its own origin first.
    /// - Parameters:
    ///   - turned: radians around the vertical axis, from z towards x.
    ///   - tilted: radians around x, leaning the top back.
    mutating func at(
        _ origin: SIMD3<Double>, turned: Double = 0, tilted: Double = 0, rolled: Double = 0,
        _ body: (inout Shaper) -> Void
    ) {
        let old = transform
        func rotate(_ v: SIMD3<Double>) -> SIMD3<Double> {
            // Roll around z, then tilt around x, then turn around y.
            let a: SIMD3<Double> = [
                v.x * cos(rolled) - v.y * sin(rolled), v.x * sin(rolled) + v.y * cos(rolled), v.z,
            ]
            let b: SIMD3<Double> = [
                a.x, a.y * cos(tilted) + a.z * sin(tilted), -a.y * sin(tilted) + a.z * cos(tilted),
            ]
            return [b.x * cos(turned) + b.z * sin(turned), b.y, -b.x * sin(turned) + b.z * cos(turned)]
        }
        transform = Transform(
            x: old.turn(rotate([1, 0, 0])), y: old.turn(rotate([0, 1, 0])), z: old.turn(rotate([0, 0, 1])),
            origin: old.place(origin))
        body(&self)
        transform = old
    }

    mutating func add(
        _ slot: Slot, _ vertices: [(point: SIMD3<Double>, normal: SIMD3<Double>, uv: SIMD2<Double>)],
        _ triangles: [Int]
    ) {
        if !meshes.contains(where: { $0.slot == slot }) { meshes.append((slot, MeshData())) }
        let index = meshes.firstIndex { $0.slot == slot }!
        meshes[index].mesh.addSmooth(
            vertices.map { (transform.place($0.point), transform.turn($0.normal), $0.uv) }, triangles)
    }

    // MARK: Boxes

    typealias Span = ClosedRange<Double>

    /// A box with slightly rounded edges, which catch the light like real ones.
    mutating func box(_ slot: Slot, _ x: Span, _ y: Span, _ z: Span, round: Double = 0.003) {
        rounded(slot, x, y, z, radius: round, steps: 1, puff: 0)
    }

    /// A soft box, fuller in the middle.
    mutating func cushion(
        _ slot: Slot, _ x: Span, _ y: Span, _ z: Span, radius: Double = 0.05, puff: Double = 0.02
    ) {
        rounded(slot, x, y, z, radius: radius, steps: 3, puff: puff)
    }

    private mutating func rounded(
        _ slot: Slot, _ x: Span, _ y: Span, _ z: Span, radius: Double, steps: Int, puff: Double
    ) {
        let low: SIMD3<Double> = [x.lowerBound, y.lowerBound, z.lowerBound]
        let high: SIMD3<Double> = [x.upperBound, y.upperBound, z.upperBound]
        let half = (high - low) / 2
        let center = (high + low) / 2
        guard half.min() > 1e-6 else { return }
        // A sharp box still needs its edges to know which way each face looks.
        let radius = max(min(radius, half.min()), 1e-5)
        // Grid lines along each axis: dense in the rounded edges, sparse between.
        func stops(_ axis: Int) -> [Double] {
            let inner = half[axis] - radius
            let edge = (0...steps).map { inner + radius * tan(.pi / 4 * Double($0) / Double(steps)) }
            let middle = puff > 0 && inner > 0 ? [-0.5, 0, 0.5].map { $0 * inner } : []
            return edge.reversed().map { -$0 } + middle + edge
        }
        let lines = [stops(0), stops(1), stops(2)]
        for axis in 0..<3 {
            let (u, v) = ((axis + 1) % 3, (axis + 2) % 3)
            for sign in [-1.0, 1] {
                var vertices: [(SIMD3<Double>, SIMD3<Double>, SIMD2<Double>)] = []
                for b in lines[v] {
                    for a in lines[u] {
                        var point = SIMD3<Double>.zero
                        point[axis] = half[axis] * sign
                        point[u] = a
                        point[v] = b
                        let inner = pointwiseMin(
                            pointwiseMax(point, SIMD3<Double>(repeating: radius) - half),
                            half - SIMD3<Double>(repeating: radius))
                        let away = point - inner
                        let length = (away * away).sum().squareRoot()
                        let normal = length > 1e-12 ? away / length : .zero
                        var place = inner + normal * radius
                        if puff > 0 {
                            // Nothing at the edges, so that the faces stay joined.
                            let rim = radius * (1 - 0.5.squareRoot())
                            let (s, t) = (place[u] / (half[u] - rim), place[v] / (half[v] - rim))
                            place[axis] += sign * puff * max(1 - s * s, 0) * max(1 - t * t, 0)
                        }
                        vertices.append((center + place, normal, [center[u] + a, center[v] + b]))
                    }
                }
                add(slot, vertices, Self.grid(lines[u].count, lines[v].count))
            }
        }
    }

    /// Triangles of a grid of points. Which way they face is settled by their normals later.
    static func grid(_ columns: Int, _ rows: Int) -> [Int] {
        var triangles: [Int] = []
        for row in 0..<rows - 1 {
            for column in 0..<columns - 1 {
                let a = row * columns + column
                triangles += [a, a + 1, a + columns, a + 1, a + columns + 1, a + columns]
            }
        }
        return triangles
    }

    // MARK: Round things

    /// Turns an outline around a vertical axis.
    /// - Parameter outline: radius and height from one end to the other. Corners sharper than 35
    ///   degrees stay sharp.
    mutating func lathe(
        _ slot: Slot, x: Double = 0, z: Double = 0, _ outline: [(radius: Double, y: Double)],
        segments: Int = 24, stretch: PlanPoint = [1, 1]
    ) {
        guard outline.count > 1 else { return }
        // Which way is out: to the right of the walk for an outline that goes up.
        func normal(_ a: (radius: Double, y: Double), _ b: (radius: Double, y: Double)) -> PlanPoint {
            PlanPoint(x: b.y - a.y, y: a.radius - b.radius).normalized
        }
        let edges = zip(outline, outline.dropFirst()).map { normal($0, $1) }
        for (index, edge) in edges.enumerated() {
            func smooth(_ other: Int) -> PlanPoint {
                guard edges.indices.contains(other), edges[other].dot(edge) > cos(35 * .pi / 180) else {
                    return edge
                }
                return (edges[other] + edge).normalized
            }
            let ends = [(outline[index], smooth(index - 1)), (outline[index + 1], smooth(index + 1))]
            var vertices: [(SIMD3<Double>, SIMD3<Double>, SIMD2<Double>)] = []
            for (end, normal) in ends {
                for step in 0...segments {
                    let angle = 2 * .pi * Double(step) / Double(segments)
                    let way: PlanPoint = [sin(angle), cos(angle)]
                    var out: SIMD3<Double> = [
                        way.x * normal.x / stretch.x, normal.y, way.y * normal.x / stretch.y,
                    ]
                    out /= max((out * out).sum().squareRoot(), 1e-9)
                    vertices.append(
                        (
                            [
                                x + way.x * end.radius * stretch.x, end.y,
                                z + way.y * end.radius * stretch.y,
                            ], out, [angle * max(end.radius, 0.05), end.y + end.radius]
                        ))
                }
            }
            add(slot, vertices, Self.grid(segments + 1, 2))
        }
    }

    /// A standing cylinder or cone.
    mutating func cylinder(
        _ slot: Slot, x: Double = 0, z: Double = 0, y: Span, radius: Double, top: Double? = nil,
        segments: Int = 20, stretch: PlanPoint = [1, 1]
    ) {
        let top = top ?? radius
        let edge = min(0.002, (y.upperBound - y.lowerBound) / 4)
        lathe(
            slot, x: x, z: z,
            [
                (0, y.lowerBound), (max(radius - edge, 0), y.lowerBound), (radius, y.lowerBound + edge),
                (top, y.upperBound - edge), (max(top - edge, 0), y.upperBound), (0, y.upperBound),
            ], segments: segments, stretch: stretch)
    }

    mutating func sphere(
        _ slot: Slot, _ center: SIMD3<Double>, radius: Double, height: Double? = nil, segments: Int = 16
    ) {
        let half = (height ?? radius * 2) / 2
        let rings = segments / 2
        lathe(
            slot, x: center.x, z: center.z,
            (0...rings).map { ring in
                let angle = .pi * (Double(ring) / Double(rings) - 0.5)
                return (radius * max(cos(angle), 0), center.y + half * sin(angle))
            }, segments: segments)
    }

    /// A rod from one point to another, for legs and rails.
    mutating func rod(
        _ slot: Slot, _ start: SIMD3<Double>, _ end: SIMD3<Double>, radius: Double, to other: Double? = nil,
        segments: Int = 10
    ) {
        tube(slot, [start, end], radius: radius, to: other, segments: segments)
    }

    /// A bent pipe. The radius changes evenly from start to end.
    mutating func tube(
        _ slot: Slot, _ path: [SIMD3<Double>], radius: Double, to other: Double? = nil, segments: Int = 10
    ) {
        guard path.count > 1 else { return }
        let ways = zip(path, path.dropFirst()).map { unit($1 - $0) }
        let first = ways[0]
        var side = unit(cross(first, abs(first.y) < 0.9 ? [0, 1, 0] : [1, 0, 0]))
        var vertices: [(SIMD3<Double>, SIMD3<Double>, SIMD2<Double>)] = []
        var along = 0.0
        for (index, point) in path.enumerated() {
            let before = ways[max(index - 1, 0)]
            let after = ways[min(index, ways.count - 1)]
            let way = unit(before + after)
            side = unit(side - way * (side * way).sum())
            let up = cross(way, side)
            // Wider at bends, so the pipe keeps its width.
            let bend = 1 / max((way * after).sum(), 0.5)
            let share = Double(index) / Double(path.count - 1)
            let radius = radius + ((other ?? radius) - radius) * share
            if index > 0 {
                along += ((point - path[index - 1]) * (point - path[index - 1])).sum().squareRoot()
            }
            for step in 0...segments {
                let angle = 2 * .pi * Double(step) / Double(segments)
                let out = side * cos(angle) + up * sin(angle)
                vertices.append((point + out * radius * bend, out, [angle * radius, along]))
            }
        }
        add(slot, vertices, Self.grid(segments + 1, path.count))
        for (point, out, radius) in [
            (path[0], -first, radius), (path[path.count - 1], ways[ways.count - 1], other ?? radius),
        ] {
            let side = unit(cross(out, abs(out.y) < 0.9 ? [0, 1, 0] : [1, 0, 0]))
            let up = cross(out, side)
            let ring = (0..<segments).map { step -> (SIMD3<Double>, SIMD3<Double>, SIMD2<Double>) in
                let angle = 2 * .pi * Double(step) / Double(segments)
                return (point + (side * cos(angle) + up * sin(angle)) * radius, out, .zero)
            }
            add(slot, ring, (1..<segments - 1).flatMap { [0, $0, $0 + 1] })
        }
    }

    // MARK: Plates

    /// A flat shape with thickness, seen from above: x to the right and y to the front.
    mutating func plate(_ slot: Slot, _ outline: [PlanPoint], y: Span) {
        let triangles = PlanGeometry.triangulate(outline)
        for (height, up) in [(y.upperBound, 1.0), (y.lowerBound, -1)] {
            add(slot, outline.map { ([$0.x, height, $0.y], [0, up, 0], $0) }, triangles)
        }
        let isForward = PlanGeometry.signedArea(outline) > 0
        for index in outline.indices {
            let (a, b) = (outline[index], outline[(index + 1) % outline.count])
            let out = (b - a).normalized.perpendicular * (isForward ? -1 : 1)
            let length = (b - a).length
            func smooth(_ c: PlanPoint, _ d: PlanPoint) -> PlanPoint {
                let other = (d - c).normalized.perpendicular * (isForward ? -1 : 1)
                return other.dot(out) > cos(35 * .pi / 180) ? (other + out).normalized : out
            }
            let count = outline.count
            let first = smooth(outline[(index + count - 1) % count], a)
            let last = smooth(b, outline[(index + 2) % count])
            add(
                slot,
                [
                    ([a.x, y.lowerBound, a.y], [first.x, 0, first.y], [0, y.lowerBound]),
                    ([b.x, y.lowerBound, b.y], [last.x, 0, last.y], [length, y.lowerBound]),
                    ([a.x, y.upperBound, a.y], [first.x, 0, first.y], [0, y.upperBound]),
                    ([b.x, y.upperBound, b.y], [last.x, 0, last.y], [length, y.upperBound]),
                ], [0, 1, 2, 1, 3, 2])
        }
    }

    /// Corner points of a rectangle with round corners.
    static func roundedRectangle(_ width: Double, _ depth: Double, radius: Double, steps: Int = 6)
        -> [PlanPoint]
    {
        let radius = min(radius, width / 2, depth / 2)
        let corners: [(PlanPoint, Double)] = [
            ([width / 2 - radius, depth / 2 - radius], 0), ([-width / 2 + radius, depth / 2 - radius], 1),
            ([-width / 2 + radius, -depth / 2 + radius], 2), ([width / 2 - radius, -depth / 2 + radius], 3),
        ]
        var points: [PlanPoint] = []
        for (center, quarter) in corners {
            for step in 0...steps {
                let angle = (quarter + Double(step) / Double(steps)) * .pi / 2
                let point = center + PlanPoint(x: cos(angle), y: sin(angle)) * radius
                if let last = points.last, (last - point).length < 1e-6 { continue }
                points.append(point)
            }
        }
        if let first = points.first, let last = points.last, (first - last).length < 1e-6 {
            points.removeLast()
        }
        return points
    }
}
