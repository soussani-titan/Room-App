import SDCore
import SDDesign
import SDPlan2D
import SDUIKit
import SwiftUI

/// A furnished plan with the places marked where space is short.
public struct SpacePlan: View {
    private let floor: Floor
    private let items: [PlacedItem]
    private let findings: [Finding]
    private let chosen: Finding?

    /// - Parameter chosen: comes closer, and only its room is shown.
    public init(_ floor: Floor, _ items: [PlacedItem], _ findings: [Finding], chosen: Finding?) {
        self.floor = floor
        self.items = items
        self.findings = findings
        self.chosen = chosen
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            let plan = plan(viewport.scale)
            let marks = (chosen.map { [$0] } ?? findings).drawing(on: floor.id, chosen: chosen?.id)
            Canvas { context, _ in
                for item in plan.items + marks.items { context.draw(item.shape, viewport) }
            }
        }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel(chosen.map { Text("Plan, showing \($0.title)") } ?? Text("Plan"))
        .accessibilityIdentifier("space-plan")
    }

    private func plan(_ scale: Double) -> Drawing {
        var options = FloorPlan.Options(scale: scale, finished: true, showsDimensions: false)
        options.items = items
        return FloorPlan.drawing(of: floor, options)
    }

    private func viewport(_ size: CGSize) -> PlanViewport {
        var viewport = PlanViewport()
        let space = PlanPoint(x: size.width, y: size.height)
        let margins = (PlanPoint(repeating: 12), PlanPoint(repeating: 12))
        if let room = floor.rooms.first(where: { $0.id == chosen?.room }),
            let bounds = PlanGeometry.bounds(floor.outline(of: room, .centerline))
        {
            let edge = PlanPoint(repeating: 0.2)
            viewport.fit((bounds.min - edge, bounds.max + edge), in: space, margins: margins)
        } else {
            viewport.fit(floor, in: space, margins: margins)
        }
        return viewport
    }
}
