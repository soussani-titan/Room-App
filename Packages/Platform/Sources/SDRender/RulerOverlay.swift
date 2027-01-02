import RealityKit
import SDParametric
import UIKit

/// The tape measure as a line with two ends.
@MainActor
package final class RulerOverlay {
    package let root = ModelEntity()

    package init() {}

    package func show(from start: SIMD3<Double>?, to end: SIMD3<Double>?) {
        guard let start, let end, start != end,
            let mesh = try? HomeRenderer.resource(HomeOverlay.ruler(from: start, to: end), name: "ruler")
        else {
            root.model = nil
            return
        }
        root.model = ModelComponent(mesh: mesh, materials: [UnlitMaterial(color: .systemYellow)])
    }
}
