import SDCore
import SDPlan2D
import SDUIKit
import SwiftUI

/// A plan with furniture to look at, drawn live and as large as fits.
public struct FurnishedPlan: View {
    private let floor: Floor
    private let items: [PlacedItem]
    private let marks: Drawing
    private let room: Room.ID?
    private let wells: [StairWell]
    private let showsConnections: Bool

    /// - Parameters:
    ///   - room: comes closer. Nil shows the whole floor.
    ///   - wells: stairs of the whole home.
    ///   - showsConnections: sockets, switches and pipes among the items.
    public init(
        _ floor: Floor, _ items: [PlacedItem], marks: Drawing = Drawing(), room: Room.ID? = nil,
        wells: [StairWell] = [], showsConnections: Bool = false
    ) {
        self.floor = floor
        self.items = items
        self.marks = marks
        self.room = room
        self.wells = wells
        self.showsConnections = showsConnections
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            let plan = plan(viewport.scale)
            Canvas { context, _ in
                for item in plan.items + marks.items { context.draw(item.shape, viewport) }
            }
        }
        .clipped()
        .accessibilityElement()
        .accessibilityLabel("Plan")
    }

    private func plan(_ scale: Double) -> Drawing {
        var options = FloorPlan.Options(scale: scale, finished: true, showsDimensions: false)
        options.items = items
        options.wells = wells
        options.showsConnections = showsConnections
        return FloorPlan.drawing(of: floor, options)
    }

    private func viewport(_ size: CGSize) -> PlanViewport {
        var viewport = PlanViewport()
        let space = PlanPoint(x: size.width, y: size.height)
        let margin = PlanPoint(repeating: min(12, min(space.x, space.y) / 12))
        if let room = floor.rooms.first(where: { $0.id == room }),
            let bounds = PlanGeometry.bounds(floor.outline(of: room, .centerline))
        {
            let edge = PlanPoint(repeating: 0.2)
            viewport.fit((bounds.min - edge, bounds.max + edge), in: space, margins: (margin, margin))
        } else {
            viewport.fit(floor, in: space, margins: (margin, margin))
        }
        return viewport
    }
}
