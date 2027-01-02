import CoreGraphics
import RealityKit
import SDCore
import UIKit

/// The light of an LED strip on the ceiling above it, strongest at the edge.
@MainActor
enum StripLight {
    private static var fading: TextureResource?

    /// - Parameter isReady: gets the material when it has been made, if it isn't there yet.
    static func material(
        _ tint: Tint, isReady: @escaping @MainActor (any RealityKit.Material) -> Void
    ) -> any RealityKit.Material {
        if let fading { return material(tint, fading) }
        Task {
            guard let image,
                let texture = try? await TextureResource(
                    image: image, withName: nil, options: .init(semantic: .raw))
            else { return }
            fading = texture
            isReady(material(tint, texture))
        }
        var clear = UnlitMaterial(color: UIColor(tint))
        clear.blending = .transparent(opacity: 0.0)
        return clear
    }

    private static func material(_ tint: Tint, _ fading: TextureResource) -> UnlitMaterial {
        var material = UnlitMaterial(color: UIColor(tint))
        material.blending = .transparent(opacity: .init(texture: .init(fading)))
        return material
    }

    /// Grey from bright to black, the way light falls off.
    private static let image: CGImage? = {
        let (width, height) = (4, 128)
        let bytes = (0..<height).flatMap { y -> [UInt8] in
            // Pictures begin at the top, where the second texture coordinate is 1.
            let way = 1 - (Double(y) + 0.5) / Double(height)
            let light = UInt8((0.8 * pow(1 - way, 2.2) * 255).rounded())
            return Array(repeating: [light, light, light, 255], count: width).flatMap(\.self)
        }
        guard let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }()
}
