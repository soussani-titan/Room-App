import Foundation

/// A triangle, ready to be hit.
struct Triangle {
    var corner: Vector
    var edge1: Vector
    var edge2: Vector
    var normals: (Vector, Vector, Vector)
    var places: (SIMD2<Float>, SIMD2<Float>, SIMD2<Float>)
    /// Index of what it is made of.
    var look: Int32
    /// The lamp it belongs to, or -1. A lamp throws no shadow of itself.
    var lamp: Int32
    var isClear: Bool
    /// Whether it is inside of the home, where daylight only comes in through windows.
    var isIndoors: Bool
}

/// Only what is needed to find out whether a ray hits. Small, because these are read all the time.
private struct Face {
    /// The fourth number of the corner says which lamp, of the first edge whether it is clear.
    var corner: SIMD4<Float>
    var edge1: SIMD4<Float>
    var edge2: SIMD4<Float>

    init(_ triangle: Triangle) {
        corner = SIMD4(triangle.corner, Float(triangle.lamp))
        edge1 = SIMD4(triangle.edge1, triangle.isClear ? 1 : 0)
        edge2 = SIMD4(triangle.edge2, 0)
    }

    private init() { (corner, edge1, edge2) = (.zero, .zero, .zero) }
    static let nothing = Face()
}

@inline(__always) private func dot(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> Float {
    a.x * b.x + a.y * b.y + a.z * b.z
}

/// The fourth number is zero.
@inline(__always) private func cross(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> {
    let turnedA = SIMD4(a.y, a.z, a.x, 0)
    let turnedB = SIMD4(b.y, b.z, b.x, 0)
    let c = a * turnedB - turnedA * b
    return SIMD4(c.y, c.z, c.x, 0)
}

/// Finds what a ray hits without looking at every triangle: boxes in boxes, each split where that
/// saves the most work.
final class TriangleTree: @unchecked Sendable {
    /// A box while the tree grows.
    private struct Node {
        var low: Vector
        var high: Vector
        /// The first of two boxes inside of it, or the first triangle.
        var first: Int
        /// Zero when it holds boxes.
        var count: Int
    }

    /// Two boxes next to each other, in one line of the processor's memory: for each axis the lower
    /// ends of both, then the upper ends.
    private struct Pair {
        var x: SIMD4<Float>
        var y: SIMD4<Float>
        var z: SIMD4<Float>
        /// A pair inside of each box, or the first triangle and, in the other half, how many.
        var inside: SIMD4<Int32>
    }

    struct Hit {
        var distance: Float
        var triangle: Int
        var u: Float
        var v: Float
    }

    let triangles: UnsafeMutableBufferPointer<Triangle>
    private let faces: UnsafeMutablePointer<Face>
    private let pairs: UnsafeMutablePointer<Pair>
    /// Deep enough for any home. A box that would go deeper keeps its triangles.
    static let depth = 48

    init(_ source: [Triangle]) {
        let count = source.count
        var nodes = [Node(low: .zero, high: .zero, first: 0, count: 0)]
        triangles = .allocate(capacity: count)
        faces = .allocate(capacity: count + 1)
        // At the end, one that nothing can hit.
        (faces + count).initialize(to: .nothing)
        var order = Array(0..<count)
        let boxes = source.map { triangle -> (low: Vector, high: Vector) in
            let (a, b) = (triangle.corner + triangle.edge1, triangle.corner + triangle.edge2)
            return (
                pointwiseMin(pointwiseMin(triangle.corner, a), b),
                pointwiseMax(pointwiseMax(triangle.corner, a), b)
            )
        }
        var open = [(node: 0, range: 0..<count, depth: 1)]
        while let (node, range, depth) = open.popLast() {
            var (low, high) = (Vector(repeating: .infinity), Vector(repeating: -.infinity))
            var (near, far) = (low, high)
            for index in order[range] {
                let box = boxes[index]
                low = pointwiseMin(low, box.low)
                high = pointwiseMax(high, box.high)
                let middle = (box.low + box.high) / 2
                near = pointwiseMin(near, middle)
                far = pointwiseMax(far, middle)
            }
            var made = Node(
                low: low - 1e-5, high: high + 1e-5, first: range.lowerBound, count: range.count)
            defer { nodes[node] = made }
            guard range.count > 2, depth < Self.depth - 1,
                let split = Self.split(order[range], boxes, near, far, Self.area(low, high))
            else { continue }
            let middle = order[range].partition { index in
                let box = boxes[index]
                return (box.low[split.axis] + box.high[split.axis]) / 2 >= split.at
            }
            guard middle > range.lowerBound, middle < range.upperBound else { continue }
            (made.first, made.count) = (nodes.count, 0)
            open.append((nodes.count, range.lowerBound..<middle, depth + 1))
            open.append((nodes.count + 1, middle..<range.upperBound, depth + 1))
            nodes += [made, made]
        }
        for (place, index) in order.enumerated() {
            triangles.initializeElement(at: place, to: source[index])
            (faces + place).initialize(to: Face(source[index]))
        }

        // Every node but the first is one of two that belong together.
        pairs = .allocate(capacity: nodes.count / 2 + 1)
        func pair(_ a: Node, _ b: Node) -> Pair {
            func inside(_ node: Node) -> (Int32, Int32) {
                (Int32(node.count > 0 ? node.first : (node.first + 1) / 2), Int32(node.count))
            }
            let (left, right) = (inside(a), inside(b))
            return Pair(
                x: [a.low.x, b.low.x, a.high.x, b.high.x], y: [a.low.y, b.low.y, a.high.y, b.high.y],
                z: [a.low.z, b.low.z, a.high.z, b.high.z], inside: [left.0, right.0, left.1, right.1])
        }
        // The first pair is the whole home and a box with nothing in it.
        let nothing = Node(low: .zero, high: .zero, first: count, count: 1)
        pairs.initialize(to: pair(nodes[0], nothing))
        for start in stride(from: 1, to: nodes.count, by: 2) {
            (pairs + (start + 1) / 2).initialize(to: pair(nodes[start], nodes[start + 1]))
        }
    }

    deinit {
        triangles.deallocate()
        faces.deallocate()
        pairs.deallocate()
    }

    private static func area(_ low: Vector, _ high: Vector) -> Float {
        let size = pointwiseMax(high - low, .zero)
        return size.x * size.y + size.y * size.z + size.z * size.x
    }

    private static func split(
        _ range: ArraySlice<Int>, _ boxes: [(low: Vector, high: Vector)], _ near: Vector, _ far: Vector,
        _ whole: Float
    ) -> (axis: Int, at: Float)? {
        let bins = 16
        var best: (cost: Float, axis: Int, at: Float)?
        for axis in 0..<3 {
            let width = far[axis] - near[axis]
            guard width > 1e-6 else { continue }
            var counts = [Int](repeating: 0, count: bins)
            var lows = [Vector](repeating: .init(repeating: .infinity), count: bins)
            var highs = [Vector](repeating: .init(repeating: -.infinity), count: bins)
            let scale = Float(bins) / width
            for index in range {
                let box = boxes[index]
                let middle = (box.low[axis] + box.high[axis]) / 2
                let bin = min(Int((middle - near[axis]) * scale), bins - 1)
                counts[bin] += 1
                lows[bin] = pointwiseMin(lows[bin], box.low)
                highs[bin] = pointwiseMax(highs[bin], box.high)
            }
            var rights = [Float](repeating: 0, count: bins)
            var (low, high, count) = (
                Vector(repeating: .infinity), Vector(repeating: -.infinity), 0
            )
            for bin in stride(from: bins - 1, to: 0, by: -1) {
                low = pointwiseMin(low, lows[bin])
                high = pointwiseMax(high, highs[bin])
                count += counts[bin]
                rights[bin] = count == 0 ? .infinity : area(low, high) * Float(count)
            }
            (low, high, count) = (Vector(repeating: .infinity), Vector(repeating: -.infinity), 0)
            for bin in 0..<bins - 1 {
                low = pointwiseMin(low, lows[bin])
                high = pointwiseMax(high, highs[bin])
                count += counts[bin]
                guard count > 0 else { continue }
                let cost = area(low, high) * Float(count) + rights[bin + 1]
                if cost < best?.cost ?? .infinity {
                    best = (cost, axis, near[axis] + Float(bin + 1) / scale)
                }
            }
        }
        guard let best else { return nil }
        // Looking into two more boxes costs about as much as one triangle.
        let stay = whole * Float(range.count)
        return range.count > 8 || best.cost + whole < stay ? (best.axis, best.at) : nil
    }

    /// A ray, prepared for boxes.
    private struct Line {
        let origin: SIMD4<Float>
        let way: SIMD4<Float>
        let inverse: Vector
        /// Where it starts, divided by where it goes.
        let start: Vector

        @inline(__always) init(_ origin: Vector, _ way: Vector) {
            func safe(_ value: Float) -> Float {
                abs(value) < 1e-9 ? (value < 0 ? -1e9 : 1e9) : 1 / value
            }
            self.origin = SIMD4(origin, 0)
            self.way = SIMD4(way, 0)
            inverse = Vector(safe(way.x), safe(way.y), safe(way.z))
            start = origin * inverse
        }
    }

    /// Where a line enters both boxes of a pair. Infinity where it doesn't.
    ///
    /// Number by number: the SIMD functions of the standard library that compare make a call for each
    /// of them, which took twice as long for a whole picture.
    @inline(__always) private static func enters(
        _ pair: UnsafePointer<Pair>, _ line: Line, _ limit: Float
    ) -> (left: Float, right: Float) {
        let x = pair.pointee.x * line.inverse.x - line.start.x
        let y = pair.pointee.y * line.inverse.y - line.start.y
        let z = pair.pointee.z * line.inverse.z - line.start.z
        @inline(__always) func enter(_ low: SIMD3<Float>, _ high: SIMD3<Float>) -> Float {
            let (nearX, farX) = low.x < high.x ? (low.x, high.x) : (high.x, low.x)
            let (nearY, farY) = low.y < high.y ? (low.y, high.y) : (high.y, low.y)
            let (nearZ, farZ) = low.z < high.z ? (low.z, high.z) : (high.z, low.z)
            var start: Float = nearX > nearY ? nearX : nearY
            start = start > nearZ ? start : nearZ
            start = start > 0 ? start : 0
            var end: Float = farX < farY ? farX : farY
            end = end < farZ ? end : farZ
            end = end < limit ? end : limit
            return start <= end ? start : .infinity
        }
        return (enter([x.x, y.x, z.x], [x.z, y.z, z.z]), enter([x.y, y.y, z.y], [x.w, y.w, z.w]))
    }

    @inline(__always) private static func meets(
        _ face: UnsafePointer<Face>, _ origin: SIMD4<Float>, _ way: SIMD4<Float>, _ limit: Float
    ) -> (distance: Float, u: Float, v: Float) {
        let (edge1, edge2) = (face.pointee.edge1, face.pointee.edge2)
        let p = cross(way, edge2)
        let area = dot(edge1, p)
        let inverse = 1 / area
        let to = origin - face.pointee.corner
        let u = dot(to, p) * inverse
        guard u >= 0, u <= 1, abs(area) > 1e-12 else { return (-1, 0, 0) }
        let q = cross(to, edge1)
        let v = dot(way, q) * inverse
        guard v >= 0, u + v <= 1 else { return (-1, 0, 0) }
        let distance = dot(edge2, q) * inverse
        return distance > 0 && distance < limit ? (distance, u, v) : (-1, 0, 0)
    }

    /// The first thing in the way.
    func hit(_ origin: Vector, _ way: Vector, _ stack: UnsafeMutablePointer<Int32>) -> Hit? {
        guard !triangles.isEmpty else { return nil }
        let (pairs, faces) = (pairs, faces)
        let line = Line(origin, way)
        var best = Hit(distance: .infinity, triangle: -1, u: 0, v: 0)
        var (depth, place) = (0, 0)
        @inline(__always) func look(at first: Int32, _ count: Int32) {
            for index in Int(first)..<Int(first + count) {
                let found = Self.meets(faces + index, line.origin, line.way, best.distance)
                if found.distance > 0 {
                    best = Hit(distance: found.distance, triangle: index, u: found.u, v: found.v)
                }
            }
        }
        while true {
            let pair = pairs + place
            let inside = pair.pointee.inside
            var (left, right) = Self.enters(pair, line, best.distance)
            // Triangles first: what they stop needs no further look.
            if left < .infinity, inside.z > 0 {
                look(at: inside.x, inside.z)
                left = .infinity
            }
            if right < .infinity, inside.w > 0 {
                look(at: inside.y, inside.w)
                right = .infinity
            }
            if left < .infinity || right < .infinity {
                let isLeftFirst = left <= right
                if left < .infinity, right < .infinity {
                    stack[depth] = isLeftFirst ? inside.y : inside.x
                    depth += 1
                }
                place = Int(isLeftFirst ? inside.x : inside.y)
                continue
            }
            guard depth > 0 else { break }
            depth -= 1
            place = Int(stack[depth])
        }
        return best.triangle < 0 ? nil : best
    }

    /// How much of the light gets through, from 0 to 1. Each side of a pane takes a little.
    func passes(
        _ origin: Vector, _ way: Vector, _ limit: Float, without lamp: Int32,
        _ stack: UnsafeMutablePointer<Int32>
    ) -> Float {
        guard !triangles.isEmpty else { return 1 }
        let (pairs, faces) = (pairs, faces)
        let line = Line(origin, way)
        let own = Float(lamp)
        var light: Float = 1
        var (depth, place) = (0, 0)
        /// False when nothing gets through.
        @inline(__always) func look(at first: Int32, _ count: Int32) -> Bool {
            for index in Int(first)..<Int(first + count)
            where Self.meets(faces + index, line.origin, line.way, limit).distance > 0 {
                if lamp >= 0, faces[index].corner.w == own { continue }
                guard faces[index].edge1.w > 0 else { return false }
                light *= 0.94
            }
            return true
        }
        while true {
            let pair = pairs + place
            let inside = pair.pointee.inside
            var (left, right) = Self.enters(pair, line, limit)
            if left < .infinity, inside.z > 0 {
                guard look(at: inside.x, inside.z) else { return 0 }
                left = .infinity
            }
            if right < .infinity, inside.w > 0 {
                guard look(at: inside.y, inside.w) else { return 0 }
                right = .infinity
            }
            if left < .infinity || right < .infinity {
                let goesLeft = left < .infinity
                if goesLeft, right < .infinity {
                    stack[depth] = inside.y
                    depth += 1
                }
                place = Int(goesLeft ? inside.x : inside.y)
                continue
            }
            guard depth > 0 else { return light }
            depth -= 1
            place = Int(stack[depth])
        }
    }
}
