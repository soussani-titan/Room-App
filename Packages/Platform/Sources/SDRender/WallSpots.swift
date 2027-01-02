import SDCore
import SDDesign
import SDPlan2D
import SDUIKit
import SwiftUI

/// The room from above, with a button at every place where something can stand.
public struct WallSpots: View {
    private let floor: Floor
    private let items: [PlacedItem]
    private let spots: [Spot]
    private let onTap: (Spot) -> Void
    @Environment(\.units) private var units

    public struct Spot: Identifiable {
        public let wall: Room.Edge
        public let middle: PlanPoint
        public let isUsed: Bool
        public let title: LocalizedStringKey
        /// Walls can have several.
        public var id: String { "\(wall.wall) \(wall.side) \(middle.x) \(middle.y)" }

        public init(_ wall: Room.Edge, middle: PlanPoint, isUsed: Bool, title: LocalizedStringKey) {
            self.wall = wall
            self.middle = middle
            self.isUsed = isUsed
            self.title = title
        }
    }

    /// - Parameter floor: with nothing but the room.
    public init(
        _ floor: Floor, items: [PlacedItem], spots: [Spot], onTap: @escaping (Spot) -> Void
    ) {
        self.floor = floor
        self.items = items
        self.spots = spots
        self.onTap = onTap
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            Canvas { context, _ in
                for item in drawing(viewport.scale).items { context.draw(item.shape, viewport) }
            }
            .accessibilityHidden(true)
            ForEach(spots) { spot in
                let place = viewport.toScreen(spot.middle)
                Button {
                    onTap(spot)
                } label: {
                    Image(systemName: spot.isUsed ? "checkmark.circle.fill" : "plus.circle")
                        .font(.title2)
                        .foregroundStyle(spot.isUsed ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                        .background(spot.isUsed ? Color.accentColor : Color(.systemBackground), in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Wall, \(Text(spot.title))"))
                .accessibilityAddTraits(spot.isUsed ? .isSelected : [])
                .position(x: place.x, y: place.y)
            }
        }
    }

    private func drawing(_ scale: Double) -> Drawing {
        var options = FloorPlan.Options(scale: scale, units: units, showsDimensions: false)
        options.items = items
        return FloorPlan.drawing(of: floor, options)
    }

    private func viewport(_ size: CGSize) -> PlanViewport {
        var viewport = PlanViewport()
        viewport.fit(
            floor, in: PlanPoint(x: size.width, y: size.height), margins: ([24, 24], [24, 24]))
        return viewport
    }
}
