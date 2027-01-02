import Metal
import RealityKit
import SDCore
import SDParametric
import UIKit

/// The pictures of coverings on the graphics chip. Every 3D view shares them.
@MainActor
final class CoveringTextures {
    static let shared = CoveringTextures()

    private var ready: [Covering: TextureResource] = [:]
    private var waiting: [Covering: Task<TextureResource?, Never>] = [:]
    /// The one used last is at the end.
    private var order: [Covering] = []
    /// Each takes up to 6 MB. More than this many are never in one home's view.
    private static let limit = 24

    /// Without waiting. Nil when it has to be drawn first.
    func existing(_ covering: Covering) -> TextureResource? {
        guard let texture = ready[covering] else { return nil }
        order.removeAll { $0 == covering }
        order.append(covering)
        return texture
    }

    func texture(_ covering: Covering) async -> TextureResource? {
        if let texture = existing(covering) { return texture }
        if let task = waiting[covering] { return await task.value }
        let task = Task { () -> TextureResource? in
            let drawing = Task.detached(priority: .userInitiated) { CoveringTexture(covering)?.picture.image }
            guard let image = await drawing.value else { return nil }
            return try? await TextureResource(
                image: image, withName: nil,
                options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
        }
        waiting[covering] = task
        let texture = await task.value
        waiting[covering] = nil
        guard let texture else { return nil }
        ready[covering] = texture
        order.removeAll { $0 == covering }
        order.append(covering)
        if order.count > Self.limit { ready[order.removeFirst()] = nil }
        return texture
    }
}

extension Covering {
    /// - Parameter texture: nil for a single colour, and until the picture is ready.
    @MainActor func rendered(_ texture: TextureResource?) -> any RealityKit.Material {
        var result = PhysicallyBasedMaterial()
        result.roughness = .init(floatLiteral: Float(surface.roughness))
        result.metallic = .init(floatLiteral: Float(surface.metallic))
        guard let texture else {
            result.baseColor = .init(
                tint: UIColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: 1))
            return result
        }
        let sampling = MTLSamplerDescriptor()
        sampling.sAddressMode = .repeat
        sampling.tAddressMode = .repeat
        sampling.minFilter = .linear
        sampling.magFilter = .linear
        sampling.mipFilter = .linear
        // Floors are seen at a low angle, where lines would blur otherwise.
        sampling.maxAnisotropy = 8
        result.baseColor = .init(
            tint: .white, texture: .init(texture, sampler: MaterialParameters.Texture.Sampler(sampling)))
        return result
    }
}
