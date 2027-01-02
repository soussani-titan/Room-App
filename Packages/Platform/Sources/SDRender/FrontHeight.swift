import SDCore
import SwiftUI

extension View {
    /// Makes a front view as tall as it needs to be to fill the width of the screen.
    /// - Parameters:
    ///   - size: what is drawn, in metres.
    ///   - margins: points around it for its sizes.
    ///   - limits: how tall the piece itself may be, in points.
    func frontHeight(
        of size: PlanPoint, margins: (PlanPoint, PlanPoint), limits: ClosedRange<Double>
    ) -> some View {
        modifier(FrontHeight(size: size, margins: margins, limits: limits))
    }
}

private struct FrontHeight: ViewModifier {
    let size: PlanPoint
    let margins: (leading: PlanPoint, trailing: PlanPoint)
    let limits: ClosedRange<Double>
    @State private var width = 340.0

    private var height: Double {
        let free = width - margins.leading.x - margins.trailing.x
        let drawn = free / max(size.x, 0.1) * size.y
        return min(max(drawn, limits.lowerBound), limits.upperBound) + margins.leading.y
            + margins.trailing.y
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: {
                width = $0
            }
    }
}
