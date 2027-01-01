import Foundation
import SDCore

// Curved surfaces: shells, curtains, leaves, tubs and basins.
extension Shaper {
    typealias Vertex = (point: SIMD3<Double>, normal: SIMD3<Double>, uv: SIMD2<Double>)

    /// A curved sheet with thickness. `surface` gives a point for u and v from 0 to 1. The side that
    /// shows when u goes right and v goes up is the front.
    mutating func sheet(
        _ slot: Slot, columns: Int, rows: Int, thickness: Double,
        _ surface: (_ u: Double, _ v: Double) -> SIMD3<Double>
    ) {
        func at(_ column: Int, _ row: Int) -> SIMD3<Double> {
            surface(Double(column) / Double(columns), Double(row) / Double(rows))
        }
        func normal(_ column: Int, _ row: Int) -> SIMD3<Double> {
            let du = at(min(column + 1, columns), row) - at(max(column - 1, 0), row)
            let dv = at(column, min(row + 1, rows)) - at(column, max(row - 1, 0))
            return unit(cross(du, dv))
        }
        let size: PlanPoint = [length(at(columns, 0) - at(0, 0)), length(at(0, rows) - at(0, 0))]
        var front: [Vertex] = []
        var back: [Vertex] = []
        for row in 0...rows {
            for column in 0...columns {
                let (point, out) = (at(column, row), normal(column, row))
                let uv: PlanPoint = [
                    Double(column) / Double(columns) * size.x, Double(row) / Double(rows) * size.y,
                ]
                front.append((point + out * thickness / 2, out, uv))
                back.append((point - out * thickness / 2, -out, uv))
            }
        }
        let triangles = Self.grid(columns + 1, rows + 1)
        add(slot, front, triangles)
        add(slot, back, triangles)
        guard thickness > 0.001 else { return }
        // The edge all around.
        let across = columns + 1
        let rim =
            (0...columns).map { $0 } + (1...rows).map { $0 * across + columns }
            + (0..<columns).reversed().map { rows * across + $0 } + (1..<rows).reversed().map { $0 * across }
        let center = front.reduce(SIMD3<Double>.zero) { $0 + $1.point } / Double(front.count)
        for (index, a) in rim.enumerated() {
            let b = rim[(index + 1) % rim.count]
            var out = unit(cross(front[b].point - front[a].point, front[a].normal))
            if ((front[a].point - center) * out).sum() < 0 { out = -out }
            add(
                slot,
                [
                    (front[a].point, out, .zero), (front[b].point, out, .zero), (back[a].point, out, .zero),
                    (back[b].point, out, .zero),
                ], [0, 1, 2, 1, 3, 2])
        }
    }

    /// A level ring between a rectangle and an ellipse. Power 2 is an ellipse.
    struct Ring {
        var width: Double
        var depth: Double
        var y: Double
        var x = 0.0
        var z = 0.0
        var power = 2.0

        func point(_ angle: Double) -> SIMD3<Double> {
            let (s, c) = (sin(angle), cos(angle))
            let scale = pow(pow(abs(s), power) + pow(abs(c), power), -1 / power)
            return [x + s * scale * width / 2, y, z + c * scale * depth / 2]
        }
    }

    /// A skin over rings, in order. Out is to the right of the walk from ring to ring: up on the
    /// outside, over the rim, and down on the inside.
    mutating func loft(_ slot: Slot, _ rings: [Ring], segments: Int = 32) {
        let angles = (0...segments).map { 2 * .pi * Double($0) / Double(segments) }
        let points = rings.map { ring in angles.map { ring.point($0) } }
        let strips = zip(rings.indices, rings.indices.dropFirst()).map { low, high in
            (0...segments).map { step -> SIMD3<Double> in
                let (before, after) = (step == 0 ? segments - 1 : step - 1, step == segments ? 1 : step + 1)
                // A ring that closes in the middle has no direction of its own.
                let du =
                    (points[low][after] - points[low][before]) + (points[high][after] - points[high][before])
                return unit(cross(du, points[high][step] - points[low][step]))
            }
        }
        for (index, strip) in strips.enumerated() {
            var vertices: [Vertex] = []
            for (ring, other) in [(index, index - 1), (index + 1, index + 1)] {
                for step in 0...segments {
                    var normal = strip[step]
                    if strips.indices.contains(other),
                        (strips[other][step] * normal).sum() > cos(35 * .pi / 180)
                    {
                        normal = unit(normal + strips[other][step])
                    }
                    let point = points[ring][step]
                    vertices.append((point, normal, [point.x + point.z, point.y]))
                }
            }
            add(slot, vertices, Self.grid(segments + 1, 2))
        }
    }

    /// A leaf from its stem to its tip, seen from both sides.
    /// - Parameters:
    ///   - droop: how far the tip hangs below a straight line.
    mutating func leaf(
        _ slot: Slot, from stem: SIMD3<Double>, to tip: SIMD3<Double>, width: Double, droop: Double = 0,
        widest: Double = 0.4, steps: Int = 4
    ) {
        let way = tip - stem
        let level = cross(way, [0, 1, 0])
        let side = length(level) > 1e-6 ? unit(level) : [1, 0, 0]
        sheet(slot, columns: 2, rows: steps, thickness: 0.0008) { u, v in
            // Full at its widest place and pointed at the tip.
            let shape = v < widest ? sin(v / widest * .pi / 2) : cos((v - widest) / (1 - widest) * .pi / 2)
            let half = max(shape, v == 0 ? 0.15 : 0.02) * width / 2
            let fold = abs(u - 0.5) * 2 * half * 0.35
            return stem + way * v + side * (u - 0.5) * 2 * half + [0, fold - droop * v * v, 0]
        }
    }
}

func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    [a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x]
}

func length(_ v: SIMD3<Double>) -> Double { (v * v).sum().squareRoot() }

func unit(_ v: SIMD3<Double>) -> SIMD3<Double> { v / max(length(v), 1e-12) }

func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
