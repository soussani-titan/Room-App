import Foundation
import SDCore

extension Drawing {
    /// An arrow in a circle, around zero.
    /// - Parameters:
    ///   - north: the way it points, as in ``Site``.
    ///   - radius: of the circle, in points.
    public static func northArrow(_ north: Double, radius: Double) -> Drawing {
        func place(_ ahead: Double, _ aside: Double) -> PlanPoint {
            PlanFrame.turn([ahead * radius, aside * radius], by: north)
        }
        var drawing = Drawing()
        // Two halves: an SVG arc that ends where it starts is empty.
        for from in [0, Double.pi] {
            drawing.add(
                .labels,
                .arc(
                    center: .zero, radius: radius, from: from, to: from + .pi,
                    .init(.secondary, radius / 16)))
        }
        let (tip, tail) = (place(0.82, 0), place(-0.35, 0))
        drawing.add(.labels, .polygon([tip, place(-0.62, 0.42), tail], fill: .wall, stroke: nil))
        drawing.add(
            .labels,
            .polygon([tip, place(-0.62, -0.42), tail], fill: .opening, stroke: .init(.wall, radius / 20)))
        drawing.add(
            .labels,
            .text(.init("N", at: place(1.5, 0), size: radius * 0.75, ink: .label, isBold: true)))
        return drawing
    }
}
