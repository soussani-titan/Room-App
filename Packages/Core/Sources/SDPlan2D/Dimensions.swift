import Foundation
import SDCore

// Sizes along straight views: walls and kitchens seen from the front.

extension Drawing {
    /// How long a metre is on the drawing, in points, and how lengths are written.
    struct Sizing {
        var scale: Double
        var units: UnitSystem
        /// For things made to measure, where millimetres count.
        var isExact = false

        func text(_ length: Double) -> String { isExact ? units.smallLength(length) : units.length(length) }
    }

    /// Returns how far its text reaches below it, in points.
    mutating func addChain(_ stops: [Double], row: Double, turnsUp: Bool = false, _ sizing: Sizing) -> Double
    {
        var (depth, lastTurned) = (0.0, -Double.infinity)
        addLine([stops[0], row], [stops[stops.count - 1], row], tick: [0, 4], .estimate, sizing)
        for stop in stops.dropFirst().dropLast() { tick(at: [stop, row], [0, 4], .estimate, sizing) }
        for (from, to) in zip(stops, stops.dropFirst()) {
            let text = sizing.text(to - from)
            let at: PlanPoint = [(from + to) / 2, row]
            let space = (to - from) * sizing.scale
            if FloorPlan.width(of: text, size: 11) + 6 <= space {
                addLength(to - from, at: at, space: to - from, sizing)
            } else if (at.x - lastTurned) * sizing.scale >= 12 {
                // Too narrow: turned, and on the outer side of the line.
                lastTurned = at.x
                depth = max(depth, FloorPlan.width(of: text, size: 10) + 6)
                add(
                    .dimensions,
                    .text(
                        .init(
                            text, at: at,
                            offset: [0, (FloorPlan.width(of: text, size: 10) / 2 + 6) * (turnsUp ? -1 : 1)],
                            size: 10,
                            angle: -.pi / 2, ink: .estimate)))
            }
        }
        return depth
    }

    mutating func addLine(
        _ a: PlanPoint, _ b: PlanPoint, tick length: PlanPoint, _ ink: Ink, _ sizing: Sizing
    ) {
        add(.dimensions, .line(a, b, .init(ink, 1)))
        tick(at: a, length, ink, sizing)
        tick(at: b, length, ink, sizing)
    }

    private mutating func tick(at point: PlanPoint, _ length: PlanPoint, _ ink: Ink, _ sizing: Sizing) {
        let half = length / sizing.scale
        add(.dimensions, .line(point - half, point + half, .init(ink, 1)))
    }

    /// - Parameter space: metres the text can use. It is left out when it needs more.
    mutating func addLength(
        _ value: Double, at point: PlanPoint, space: Double, isVertical: Bool = false,
        isMeasured: Bool = false, isBold: Bool = false, _ sizing: Sizing
    ) {
        let text = sizing.text(value)
        guard FloorPlan.width(of: text, size: 11) + 6 <= space * sizing.scale else { return }
        add(
            .dimensions,
            .text(
                .init(
                    text, at: point, size: 11, angle: isVertical ? -.pi / 2 : 0,
                    ink: isMeasured ? .measured : .estimate, isBold: isBold, hasBackground: true)))
    }
}
