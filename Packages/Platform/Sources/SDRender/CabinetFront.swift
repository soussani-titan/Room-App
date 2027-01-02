import SDCore
import SDPlan2D
import SDUIKit
import SwiftUI

/// A cabinet from the front. Its compartments can be tapped.
public struct CabinetFront: View {
    private let cabinet: Cabinet
    private let size: SIMD3<Double>
    @Binding private var selection: Cabinet.Cell?
    @Environment(\.units) private var units

    public init(_ cabinet: Cabinet, size: SIMD3<Double>, selection: Binding<Cabinet.Cell?>) {
        self.cabinet = cabinet
        self.size = size
        _selection = selection
    }

    public var body: some View {
        GeometryReader { geometry in
            let viewport = viewport(geometry.size)
            let drawing = CabinetElevation.drawing(
                cabinet, width: size.x, height: size.y,
                .init(scale: viewport.scale, units: units, selected: selection))
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for item in drawing.items { context.draw(item.shape, viewport) }
                }
                .accessibilityHidden(true)
                ForEach(CabinetElevation.boxes(cabinet, width: size.x, height: size.y), id: \.cell) { box in
                    let corner = viewport.toScreen([box.x.lowerBound, -box.heights.upperBound])
                    let end = viewport.toScreen([box.x.upperBound, -box.heights.lowerBound])
                    Button {
                        selection = selection == box.cell ? nil : box.cell
                    } label: {
                        Color.clear.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(end.x - corner.x, 1), height: max(end.y - corner.y, 1))
                    .accessibilityLabel(
                        Text(
                            "\(Text(box.fill.title)), \(units.smallLength(box.heights.upperBound - box.heights.lowerBound)) high"
                        )
                    )
                    .accessibilityAddTraits(selection == box.cell ? .isSelected : [])
                    .offset(x: corner.x, y: corner.y)
                }
            }
        }
        .frontHeight(
            of: [size.x, size.y], margins: CabinetElevation.margins, limits: 110...280)
    }

    private func viewport(_ area: CGSize) -> PlanViewport {
        var viewport = PlanViewport()
        viewport.fit(
            ([0, -size.y], [size.x, 0]), in: PlanPoint(x: area.width, y: area.height),
            margins: CabinetElevation.margins)
        return viewport
    }
}
