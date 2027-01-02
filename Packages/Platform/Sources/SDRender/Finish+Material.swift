import RealityKit
import SDCore
import SDParametric
import UIKit

extension Finish {
    /// The same look as in exports.
    var rendered: any RealityKit.Material {
        let color = UIColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: 1)
        if material == .glow { return UnlitMaterial(color: color) }
        let surface = material.surface
        var result = PhysicallyBasedMaterial()
        result.baseColor = .init(tint: color)
        result.roughness = .init(floatLiteral: Float(surface.roughness))
        result.metallic = .init(floatLiteral: Float(surface.metallic))
        if surface.opacity < 1 {
            result.blending = .transparent(opacity: .init(floatLiteral: Float(surface.opacity)))
        }
        return result
    }
}
