import SDCore
import SDDesign
import SDParametric
import SDPlan2D
import SDUIKit
import SwiftUI

/// A kitchen in 3D, drawn in the background whenever it changes.
public struct KitchenPicture: View {
    private let items: [PlacedItem]
    private let angle: Double
    private let isFromLeft: Bool
    @State private var image: CGImage?

    /// - Parameters:
    ///   - angle: of the row to look at.
    ///   - isFromLeft: whether to stand to the left of it.
    public init(_ items: [PlacedItem], angle: Double, isFromLeft: Bool) {
        self.items = items
        self.angle = angle
        self.isFromLeft = isFromLeft
    }

    public var body: some View {
        ZStack {
            Color.clear
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
        }
        .task(id: items) {
            // Colours can change many times a second.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let (items, angle, turn) = (items, angle, isFromLeft ? -0.5 : 0.5)
            let drawn = await Task.detached(priority: .userInitiated) {
                Portrait(camera: .init(turn: turn, lift: 0.42), side: 720, hasShadow: false)
                    .draw(items, facing: angle).trimmed.image
            }.value
            if !Task.isCancelled { image = drawn }
        }
        .accessibilityElement()
        .accessibilityLabel("Picture of the kitchen")
        .accessibilityIdentifier(image == nil ? "kitchen-picture-empty" : "kitchen-picture")
    }
}

/// A row of a kitchen from the front. Its units can be tapped.
public struct KitchenRow: View {
    public typealias Position = KitchenElevation.Position

    private let run: Kitchen.Run
    private let style: Kitchen.Style
    @Binding private var selection: Position?
    @Environment(\.units) private var units

    public init(_ run: Kitchen.Run, _ style: Kitchen.Style, selection: Binding<Position?>) {
        self.run = run
        self.style = style
        _selection = selection
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            let drawing = KitchenElevation.drawing(
                run, style, .init(scale: viewport.scale, units: units, selected: selection))
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for item in drawing.items { context.draw(item.shape, viewport) }
                }
                .accessibilityHidden(true)
                ForEach(KitchenElevation.boxes(run, style), id: \.position) { box in
                    let corner = viewport.toScreen([box.x.lowerBound, -box.heights.upperBound])
                    let end = viewport.toScreen([box.x.upperBound, -box.heights.lowerBound])
                    Button {
                        selection = selection == box.position ? nil : box.position
                    } label: {
                        Color.clear.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .frame(width: end.x - corner.x, height: end.y - corner.y)
                    .accessibilityLabel(
                        Text("\(Text(box.unit.kind.title)), \(units.smallLength(box.unit.width))")
                    )
                    .accessibilityAddTraits(selection == box.position ? .isSelected : [])
                    .offset(x: corner.x, y: corner.y)
                }
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
    }

    /// Short rows don't become taller than long ones.
    private var ratio: Double {
        let size = KitchenElevation.size(run, style)
        return max(size.x / max(size.y, 0.1), 1.25)
    }

    private func viewport(_ size: CGSize) -> PlanViewport {
        var viewport = PlanViewport()
        let row = KitchenElevation.size(run, style)
        viewport.fit(
            ([0, -row.y], [row.x, 0]), in: PlanPoint(x: size.width, y: size.height),
            margins: KitchenElevation.margins)
        return viewport
    }
}

/// The room from above, with a button on every wall that cabinets can stand along.
public struct KitchenWalls: View {
    private let floor: Floor
    private let items: [PlacedItem]
    private let walls: [Wall]
    private let onTap: (Room.Edge) -> Void
    @Environment(\.units) private var units

    public struct Wall: Identifiable {
        public let edge: Room.Edge
        public let middle: PlanPoint
        public let isUsed: Bool
        public let title: LocalizedStringKey
        public var id: Room.Edge { edge }

        public init(edge: Room.Edge, middle: PlanPoint, isUsed: Bool, title: LocalizedStringKey) {
            self.edge = edge
            self.middle = middle
            self.isUsed = isUsed
            self.title = title
        }
    }

    /// - Parameter floor: with nothing but the kitchen's room.
    public init(
        _ floor: Floor, items: [PlacedItem], walls: [Wall], onTap: @escaping (Room.Edge) -> Void
    ) {
        self.floor = floor
        self.items = items
        self.walls = walls
        self.onTap = onTap
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            Canvas { context, _ in
                for item in drawing(viewport.scale).items { context.draw(item.shape, viewport) }
            }
            .accessibilityHidden(true)
            ForEach(walls) { wall in
                let place = viewport.toScreen(wall.middle)
                Button {
                    onTap(wall.edge)
                } label: {
                    Image(systemName: wall.isUsed ? "checkmark.circle.fill" : "plus.circle")
                        .font(.title2)
                        .foregroundStyle(wall.isUsed ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                        .background(wall.isUsed ? Color.accentColor : Color(.systemBackground), in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Wall, \(Text(wall.title))"))
                .accessibilityAddTraits(wall.isUsed ? .isSelected : [])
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
