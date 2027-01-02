import SDCore
import SDDesign
import SDPlan2D
import SDUIKit
import SwiftUI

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
