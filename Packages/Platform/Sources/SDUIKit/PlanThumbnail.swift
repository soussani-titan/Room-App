import SDCore
import SwiftUI

/// A small floor plan drawn live from the model, so it is never out of date.
public struct PlanThumbnail: View {
    private let floor: Floor?

    public init(building: Building) { floor = building.floors.first { !$0.walls.isEmpty } }

    public var body: some View {
        Group {
            if let floor {
                Canvas { context, size in Self.draw(floor, in: &context, size: size) }
            } else {
                Image(systemName: "square.dashed")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.fill.tertiary, in: .rect(cornerRadius: 10))
        .accessibilityHidden(true)
    }

    private static func draw(_ floor: Floor, in context: inout GraphicsContext, size: CGSize) {
        guard let bounds = PlanGeometry.bounds(floor.walls.flatMap { [$0.start, $0.end] }) else { return }
        let extent = bounds.max - bounds.min
        let margin = 6.0
        let scale = min(
            (size.width - 2 * margin) / max(extent.x, 0.1), (size.height - 2 * margin) / max(extent.y, 0.1))
        let center = (bounds.min + bounds.max) / 2
        func place(_ point: PlanPoint) -> CGPoint {
            CGPoint(
                x: size.width / 2 + (point.x - center.x) * scale,
                y: size.height / 2 + (point.y - center.y) * scale)
        }
        for room in floor.rooms {
            var path = Path()
            path.addLines(floor.outline(of: room, .centerline).map(place))
            path.closeSubpath()
            context.fill(path, with: .color(.accentColor.opacity(0.14)))
        }
        for wall in floor.walls where wall.kind == .solid {
            var path = Path()
            path.addLines([place(wall.start), place(wall.end)])
            context.stroke(
                path, with: .color(.primary.opacity(0.75)),
                style: StrokeStyle(lineWidth: max(1, wall.thickness * scale), lineCap: .square))
        }
    }
}
