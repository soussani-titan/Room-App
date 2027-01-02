import Foundation
import SDCatalog
import SDCore
import SDPlan2D

extension ItemEditor {
    /// The selected items that can't stand where they are, also while they are being dragged.
    public func inTheWay(_ items: [PlacedItem], in floors: [Floor]) -> Set<PlacedItem.ID> {
        guard !selection.isEmpty else { return [] }
        let shown = shown(items)
        return Set(
            shown.filter { item in
                guard selection.contains(item.id), !item.isHidden,
                    let floor = floors.first(where: { $0.id == item.floor })
                else { return false }
                return DesignChecker.isInTheWay(item, among: shown, in: floor)
            }.map(\.id))
    }

    /// Distance from the front to the turning handle, in points.
    private static let handleDistance = 30.0

    /// Where to grab the selection to turn it. Nil when it can't be turned.
    /// - Parameter scale: points per metre.
    public func handle(for items: [PlacedItem], scale: Double) -> PlanPoint? {
        let chosen = shown(items).filter {
            selection.contains($0.id) && !$0.isLocked
                && (!$0.isConnection || $0.connection == .floorHeating)
        }
        guard let first = chosen.first, !selectsMore, first.mount != .wall else { return nil }
        if chosen.count == 1 {
            return first.position + first.front * (first.size.z / 2 + Self.handleDistance / scale)
        }
        guard let bounds = PlanGeometry.bounds(chosen.flatMap(\.footprint)) else { return nil }
        return [(bounds.min.x + bounds.max.x) / 2, bounds.max.y + Self.handleDistance / scale]
    }

    /// What is selected and what it lines up with, drawn on top of the plan.
    /// - Parameter scale: points per metre.
    public func marks(for items: [PlacedItem], in floor: Floor, scale: Double, units: UnitSystem) -> Drawing {
        var drawing = Drawing()
        let shown = shown(items)
        let chosen = shown.filter { selection.contains($0.id) && $0.floor == floor.id }
        guard !chosen.isEmpty else { return drawing }
        for guide in guides {
            drawing.add(.marks, .line(guide.from, guide.to, .init(.selection, 1, dash: [6, 4])))
        }
        let wrong = inTheWay(items, in: [floor])
        let symbols = ConnectionPlan(shown.filter { $0.floor == floor.id }, scale: scale)
        for symbol in symbols.symbols where selection.contains(symbol.item.id) {
            let radius = symbols.radius + 6 / scale
            let circle = (0..<32).map { step in
                let angle = Double(step) / 32 * 2 * .pi
                return symbol.center + PlanPoint(x: cos(angle), y: sin(angle)) * radius
            }
            drawing.add(.marks, .polygon(circle, fill: .selection, stroke: .init(.selection, 2)))
        }
        for item in chosen where !item.isConnection || item.connection == .floorHeating {
            let ink: Drawing.Ink = wrong.contains(item.id) ? .warning : .selection
            drawing.add(.marks, .polygon(item.footprint, fill: ink, stroke: .init(ink, 2)))
            // A short line at the front, because many things look the same from both sides.
            let middle = item.position + item.front * (item.size.z / 2)
            let half = item.along * (min(item.size.x, 0.5) * 0.3)
            drawing.add(.marks, .line(middle - half, middle + half, .init(ink, 5)))
        }
        if isDragging, let lead = chosen.first, chosen.count == 1 {
            let around = Surroundings(floor, [])
            for gap in around.gaps(around: lead) where gap.length * scale > 30 {
                drawing.add(.marks, .line(gap.from, gap.to, .init(.selection, 1)))
                drawing.add(
                    .marks,
                    .text(
                        .init(
                            units.length(gap.length), at: (gap.from + gap.to) / 2, size: 12, ink: .selection,
                            isBold: true, hasBackground: true)))
            }
        } else if let handle = handle(for: items, scale: scale) {
            let bounds = PlanGeometry.bounds(chosen.flatMap(\.footprint)) ?? (.zero, .zero)
            let root =
                chosen.count == 1
                ? chosen[0].position + chosen[0].front * (chosen[0].size.z / 2)
                : PlanPoint(x: (bounds.min.x + bounds.max.x) / 2, y: bounds.max.y)
            drawing.add(.marks, .line(root, handle, .init(.selection, 1.5)))
            drawing.add(.marks, .dot(handle, radius: 10, .opening))
            drawing.add(.marks, .dot(handle, radius: 8, .selection))
        }
        return drawing
    }
}
