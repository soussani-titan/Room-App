import SDCore
import SDPlan2D
import SDUIKit
import SwiftUI

/// One side of a room as seen from inside it, with sizes.
public struct WallCanvas: View {
    private let edge: Room.Edge
    private let floor: Floor
    private let finished: Bool
    private let surfaces: [RoomSurfaces]
    @Environment(\.units) private var units

    public init(edge: Room.Edge, floor: Floor, finished: Bool, surfaces: [RoomSurfaces] = []) {
        self.surfaces = surfaces
        self.edge = edge
        self.floor = floor
        self.finished = finished
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            let drawing = WallElevation.drawing(of: edge, in: floor, options(viewport.scale))
            Canvas { context, _ in
                for item in drawing?.items ?? [] { context.draw(item.shape, viewport) }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityIdentifier("wall-view")
    }

    private func options(_ scale: Double) -> WallElevation.Options {
        var options = WallElevation.Options(scale: scale, units: units, finished: finished)
        let room = floor.rooms.first { $0.boundary.contains(edge) }
        options.lowered = floor.loweredShapes(surfaces).first { $0.room == room?.id }
        return options
    }

    private func viewport(_ size: CGSize) -> PlanViewport {
        var viewport = PlanViewport()
        if let wall = WallElevation.size(of: edge, in: floor) {
            viewport.fit(
                ([0, -wall.y], [wall.x, 0]), in: PlanPoint(x: size.width, y: size.height),
                margins: WallElevation.margins)
        }
        return viewport
    }

    private var label: Text {
        guard let size = WallElevation.size(of: edge, in: floor) else { return Text("Wall") }
        return Text("Wall, \(units.length(size.x)) wide and \(units.length(size.y)) high")
    }
}
