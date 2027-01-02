import Foundation
import SDCatalog
import SDCore

/// Part of an item that takes up space: a convex base and the heights above it.
struct Solid: Sendable {
    let polygon: [PlanPoint]
    let heights: ClosedRange<Double>

    /// In the way of someone who walks.
    var blocksWay: Bool { heights.lowerBound < 1.9 && heights.upperBound > 0.05 }

    func distance(to point: PlanPoint) -> Double {
        if PlanGeometry.contains(polygon, point) { return 0 }
        var nearest = Double.infinity
        for (a, b) in Self.edges(polygon) {
            nearest = min(nearest, PlanGeometry.distance(from: point, toSegment: a, b))
        }
        return nearest
    }

    static func edges(_ polygon: [PlanPoint]) -> Zip2Sequence<[PlanPoint], [PlanPoint]> {
        zip(polygon, Array(polygon.dropFirst() + polygon.prefix(1)))
    }

    /// How far a ray goes before it enters. Nil when it passes by, zero when it starts inside.
    func hit(from point: PlanPoint, along direction: PlanPoint) -> Double? {
        if PlanGeometry.contains(polygon, point) { return 0 }
        return Self.edges(polygon).compactMap { Self.hit(from: point, along: direction, $0, $1) }.min()
    }

    static func hit(from point: PlanPoint, along direction: PlanPoint, _ a: PlanPoint, _ b: PlanPoint)
        -> Double?
    {
        let side = b - a
        let across = direction.cross(side)
        guard abs(across) > 1e-9 else { return nil }
        let distance = (a - point).cross(side) / across
        let share = (a - point).cross(direction) / across
        return distance >= -1e-6 && share >= 0 && share <= 1 ? max(distance, 0) : nil
    }

    /// How deep two convex shapes are in each other, by the shortest way out. Zero when they are apart.
    static func overlap(_ a: [PlanPoint], _ b: [PlanPoint]) -> Double {
        var depth = Double.infinity
        for (from, to) in Array(edges(a)) + Array(edges(b)) where (to - from).length > 1e-6 {
            let axis = (to - from).normalized.perpendicular
            let (first, second) = (a.map { axis.dot($0) }, b.map { axis.dot($0) })
            guard let low = first.min(), let high = first.max(), let least = second.min(),
                let most = second.max()
            else { return 0 }
            depth = min(depth, high - least, most - low)
            if depth <= 0 { return 0 }
        }
        return depth.isFinite ? depth : 0
    }

    func overlap(_ other: Solid) -> Double {
        let heights =
            min(heights.upperBound, other.heights.upperBound)
            - max(self.heights.lowerBound, other.heights.lowerBound)
        guard heights > 0.02 else { return 0 }
        return Self.overlap(polygon, other.polygon)
    }
}

extension PlacedItem {
    /// What the item really fills. A chair fits under a table, and a coffee table into a corner sofa.
    var solids: [Solid] {
        let (w, h, d) = (size.x, size.y, size.z)
        /// In the item's own axes, from its middle.
        func part(_ x: ClosedRange<Double>, _ z: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Solid {
            let side = isMirrored ? -1.0 : 1
            let corners = [
                (x.lowerBound, z.lowerBound), (x.upperBound, z.lowerBound), (x.upperBound, z.upperBound),
                (x.lowerBound, z.upperBound),
            ]
            return Solid(
                polygon: corners.map { position + along * ($0.0 * side) + front * $0.1 },
                heights: elevation + y.lowerBound...elevation + y.upperBound)
        }
        func round(_ width: Double, _ depth: Double, _ y: ClosedRange<Double>) -> Solid {
            let corners = (0..<12).map { index -> PlanPoint in
                let angle = Double(index) * .pi / 6
                return position + along * (cos(angle) * width / 2) + front * (sin(angle) * depth / 2)
            }
            return Solid(polygon: corners, heights: elevation + y.lowerBound...elevation + y.upperBound)
        }
        let (wide, deep, whole) = (-w / 2...w / 2, -d / 2...d / 2, 0...max(h, 0))
        switch shape {
        case .sofa(let sofa):
            guard let chaise = sofa.chaise, d > 0.95 else { return [part(wide, deep, whole)] }
            let long = w / Double(max(sofa.seats, 1))
            return [
                part(wide, -d / 2...(-d / 2 + 0.95), whole),
                part(
                    chaise == .left ? -w / 2...(-w / 2 + long) : w / 2 - long...w / 2, deep, 0...min(h, 0.45)),
            ]
        case .chair, .officeChair, .stool(.barWithBack):
            let seat = h > 1 && shape == .stool(.barWithBack) ? h - 0.3 : min(h, 0.5)
            return [part(wide, deep, 0...seat), part(wide, -d / 2...(-d / 2 + d * 0.2), whole)]
        case .table(let table):
            let top = max(h - (table.drawers > 0 ? 0.15 : 0.08), 0)...max(h, 0)
            return [table.top == .oval ? round(w, d, top) : part(wide, deep, top)]
        case .pouf, .stool, .plant, .rug(isRound: true): return [round(w, d, whole)]
        case .parasol: return [round(0.48, 0.48, whole), round(w, d, max(h - 0.6, 0)...max(h, 0))]
        case .lamp(.arc):
            return [round(0.3, 0.3, 0...min(h, 0.1)), part(wide, deep, max(h - 0.5, 0)...max(h, 0))]
        case .stairs(let stairs):
            return stairs.steps.map { step in
                part(
                    step.area.x, step.area.z,
                    (stairs.isOpen ? step.top - Stairs.boardThickness : 0)...step.top)
            }
        default: return [part(wide, deep, whole)]
        }
    }

    /// From its middle to a corner.
    var radius: Double { (size.x * size.x + size.z * size.z).squareRoot() / 2 }

    /// Pushed aside without a thought.
    var isLight: Bool {
        switch shape {
        case .chair(.lounge): false
        case .chair, .officeChair, .stool, .pouf: true
        default: false
        }
    }

    /// Soft or flat, so it can share its place with other things.
    var isSoft: Bool {
        switch shape {
        case .rug, .curtain, .blind, .connection: true
        default: false
        }
    }
}
