import Foundation
import SDCore

/// Doors and windows as lines, from above and from the front.
enum OpeningSymbol {
    private static let line = Drawing.Stroke(.line, 1)
    private static let faint = Drawing.Stroke(.faint, 1)

    /// From above, without the sides of the hole.
    static func plan(_ opening: Opening, in wall: Wall, of floor: Floor) -> [Drawing.Shape] {
        let from = wall.start + wall.direction * opening.range.lowerBound
        let to = wall.start + wall.direction * opening.range.upperBound
        let (positive, negative) = (wall.faceShift(.positive), wall.faceShift(.negative))
        switch opening.kind {
        case .window:
            let parts = opening.shownStyle.sashes
            let posts = (1..<max(parts, 1)).map { part -> Drawing.Shape in
                let post = from + (to - from) * (Double(part) / Double(parts))
                return .line(post + positive * 0.5, post + negative * 0.5, line)
            }
            return [positive, (positive + negative) / 2, negative].map { .line(from + $0, to + $0, line) }
                + posts
        case .passage:
            return [positive, negative].map { .line(from + $0, to + $0, .init(.faint, 1, dash: [4, 3])) }
        case .door:
            let swing = floor.swing(of: opening, in: wall)
            let face = swing.opensTo == .positive ? positive : negative
            let normal = wall.normal(swing.opensTo)
            let (start, end) = (from + face, to + face)
            switch opening.shownStyle.motion {
            case .hinged:
                return swing.hingeAtStart
                    ? leaf(start, latch: end, normal) : leaf(end, latch: start, normal)
            case .double:
                let middle = (start + end) / 2
                return leaf(start, latch: middle, normal) + leaf(end, latch: middle, normal)
            case .sliding:
                func panel(_ a: PlanPoint, _ b: PlanPoint, fill: Drawing.Ink?, _ stroke: Drawing.Stroke)
                    -> Drawing.Shape
                {
                    .polygon(
                        [a + normal * 0.02, b + normal * 0.02, b + normal * 0.06, a + normal * 0.06],
                        fill: fill, stroke: stroke)
                }
                // Dashed where the leaf goes when it is open.
                let away = swing.hingeAtStart ? start - end : end - start
                return [
                    panel(start + away, end + away, fill: nil, .init(.faint, 1, dash: [4, 3])),
                    panel(start, end, fill: .opening, line),
                ]
            }
        }
    }

    /// An open leaf and the way it turns.
    private static func leaf(_ hinge: PlanPoint, latch: PlanPoint, _ normal: PlanPoint) -> [Drawing.Shape] {
        let radius = (latch - hinge).length
        let open = hinge + normal * radius
        func angle(_ point: PlanPoint) -> Double { atan2(point.y - hinge.y, point.x - hinge.x) }
        let start = angle(latch)
        let turn = (angle(open) - start).remainder(dividingBy: 2 * .pi)
        return [
            .line(hinge, open, .init(.line, 2)),
            .arc(center: hinge, radius: radius, from: start, to: start + turn, faint),
        ]
    }

    // MARK: From the front

    typealias Span = ClosedRange<Double>

    /// What is inside the hole, in a wall view where the floor is at zero and up is negative.
    /// - Parameter handleOnRight: of a door, as seen from there.
    static func front(
        _ opening: Opening, _ x: Span, _ heights: Span, handleOnRight: Bool
    ) -> [Drawing.Shape] {
        switch opening.kind {
        case .window: window(opening.shownStyle, x, heights)
        case .door: door(opening.shownStyle, x, heights, handleOnRight)
        case .passage: []
        }
    }

    private static func box(_ x: Span, _ heights: Span) -> Drawing.Shape {
        .polygon(
            [
                [x.lowerBound, -heights.upperBound], [x.upperBound, -heights.upperBound],
                [x.upperBound, -heights.lowerBound], [x.lowerBound, -heights.lowerBound],
            ], fill: nil, stroke: faint)
    }

    private static func inset(_ span: Span, _ low: Double, _ high: Double? = nil) -> Span? {
        let (from, to) = (span.lowerBound + low, span.upperBound - (high ?? low))
        return to - from > 0.03 ? from...to : nil
    }

    private static func parts(_ span: Span, _ count: Int) -> [Span] {
        let size = (span.upperBound - span.lowerBound) / Double(max(count, 1))
        return (0..<max(count, 1)).map {
            span.lowerBound + Double($0) * size...span.lowerBound + Double($0 + 1) * size
        }
    }

    /// Lines between equal parts.
    private static func bars(_ x: Span, _ heights: Span, columns: Int, rows: Int) -> [Drawing.Shape] {
        parts(x, columns).dropFirst().map {
            .line([$0.lowerBound, -heights.lowerBound], [$0.lowerBound, -heights.upperBound], faint)
        }
            + parts(heights, rows).dropFirst().map {
                .line([x.lowerBound, -$0.lowerBound], [x.upperBound, -$0.lowerBound], faint)
            }
    }

    private static func window(_ style: Opening.Style, _ x: Span, _ heights: Span) -> [Drawing.Shape] {
        var shapes: [Drawing.Shape] = []
        for sash in parts(x, style.sashes) {
            if sash.lowerBound > x.lowerBound {
                shapes.append(
                    .line(
                        [sash.lowerBound, -heights.lowerBound], [sash.lowerBound, -heights.upperBound], line))
            }
            guard let pane = inset(sash, 0.06), let glass = inset(heights, 0.06) else { continue }
            shapes.append(box(pane, glass))
            let count = style.bars.count(
                width: pane.upperBound - pane.lowerBound, height: glass.upperBound - glass.lowerBound)
            shapes += bars(pane, glass, columns: count.columns, rows: count.rows)
        }
        return shapes
    }

    private static func door(
        _ style: Opening.Style, _ x: Span, _ heights: Span, _ handleOnRight: Bool
    ) -> [Drawing.Shape] {
        let leaves = parts(x, style.motion == .double ? 2 : 1)
        var shapes: [Drawing.Shape] = []
        for (index, leaf) in leaves.enumerated() {
            if index > 0 {
                shapes.append(
                    .line(
                        [leaf.lowerBound, -heights.lowerBound], [leaf.lowerBound, -heights.upperBound], line))
            }
            shapes += panel(style.leaf, leaf, heights)
            guard heights.upperBound > heights.lowerBound + 1.1 else { continue }
            let isRight = leaves.count > 1 ? index == 0 : handleOnRight
            shapes.append(
                .dot(
                    [isRight ? leaf.upperBound - 0.08 : leaf.lowerBound + 0.08, -heights.lowerBound - 1.05],
                    radius: 2.5, .line))
        }
        return shapes
    }

    private static func panel(_ leaf: Opening.Style.Leaf, _ x: Span, _ heights: Span) -> [Drawing.Shape] {
        let height = heights.upperBound - heights.lowerBound
        switch leaf {
        case .flat: return []
        case .grooved: return bars(x, heights, columns: 1, rows: Int((height / 0.42).rounded()))
        case .glass:
            guard let pane = inset(x, 0.09), let glass = inset(heights, 0.11, 0.09) else { return [] }
            return [box(pane, glass)]
        case .grid:
            guard let pane = inset(x, 0.04), let glass = inset(heights, 0.04) else { return [] }
            return [box(pane, glass)] + bars(pane, glass, columns: 2, rows: 4)
        case .panels, .glassAbove:
            let rail = heights.lowerBound + min(0.95, height / 2)
            guard let inside = inset(x, 0.11), let low = inset(heights.lowerBound...rail, 0.19, 0.055),
                let high = inset(rail...heights.upperBound, 0.055, 0.11)
            else { return [] }
            return [box(inside, low), box(inside, high)]
        }
    }
}
