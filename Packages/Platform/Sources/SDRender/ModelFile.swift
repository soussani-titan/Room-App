import CoreGraphics
import Foundation
import ImageIO
import ModelIO
import SDCore
import SDExport
import SDParametric
import simd

/// Reads 3D models from files: USDZ, OBJ, STL and PLY with Apple's Model I/O, GLB with our own reader.
public enum ModelFile {
    /// - Parameter url: somewhere this app may read.
    public static func read(_ url: URL) throws -> RawModel {
        switch url.pathExtension.lowercased() {
        case "glb": return try GLBReader.read(Data(contentsOf: url), picture: picture)
        case "gltf": throw RawModel.ReadError.packed("gltf")
        case let ending:
            guard MDLAsset.canImportFileExtension(ending) else { throw RawModel.ReadError.unreadable }
            return try read(MDLAsset(url: url))
        }
    }

    private static func read(_ asset: MDLAsset) throws -> RawModel {
        asset.loadTextures()
        let liesDown = abs(asset.upAxis.z) > 0.5
        var parts: [RawModel.Part] = []
        var pictures: [ObjectIdentifier: ModelPicture] = [:]
        for case let mesh as MDLMesh in asset.childObjects(of: MDLMesh.self) {
            let place = MDLTransform.globalTransform(with: mesh, atTime: 0)
            guard let points = points(of: mesh, place, liesDown: liesDown) else { continue }
            let places = places(of: mesh)
            let isMirrored = place.determinant < 0
            for submesh in (mesh.submeshes as? [MDLSubmesh]) ?? [] {
                // Also cuts shapes with more corners into triangles.
                guard
                    let cut = submesh.geometryType == .triangles
                        ? submesh
                        : MDLSubmesh(mdlSubmesh: submesh, indexType: .uInt32, geometryType: .triangles)
                else { continue }
                var triangles = indices(of: cut)
                guard triangles.allSatisfy({ $0 < points.count }) else { continue }
                if isMirrored {
                    for start in stride(from: 0, to: triangles.count - 2, by: 3) {
                        triangles.swapAt(start + 1, start + 2)
                    }
                }
                let part = RawModel.Part(
                    finish: finish(of: submesh.material), points: points, triangles: triangles)
                if let texture = texture(of: submesh.material) {
                    let known = pictures[ObjectIdentifier(texture)] ?? picture(texture)
                    pictures[ObjectIdentifier(texture)] = known
                    if let known {
                        parts += part.divided(by: known, at: places)
                        continue
                    }
                }
                parts.append(part)
            }
        }
        guard !parts.isEmpty else { throw RawModel.ReadError.empty }
        return RawModel(parts: parts)
    }

    private static func points(
        of mesh: MDLMesh, _ place: simd_float4x4, liesDown: Bool
    ) -> [SIMD3<Double>]? {
        guard let data = mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributePosition, as: .float3)
        else { return nil }
        return (0..<mesh.vertexCount).map { index in
            // Packed: a SIMD3 would be read four bytes too far.
            let start = data.dataStart.advanced(by: index * data.stride)
            let x = start.loadUnaligned(as: Float.self)
            let y = start.loadUnaligned(fromByteOffset: 4, as: Float.self)
            let z = start.loadUnaligned(fromByteOffset: 8, as: Float.self)
            let world = place * SIMD4<Float>(x, y, z, 1)
            let point = SIMD3(Double(world.x), Double(world.y), Double(world.z))
            return liesDown ? [point.x, point.z, -point.y] : point
        }
    }

    /// Where each point is in the picture, from the top left. Empty when the file doesn't say it.
    private static func places(of mesh: MDLMesh) -> [SIMD2<Float>] {
        guard
            let data = mesh.vertexAttributeData(
                forAttributeNamed: MDLVertexAttributeTextureCoordinate, as: .float2)
        else { return [] }
        return (0..<mesh.vertexCount).map { index in
            let start = data.dataStart.advanced(by: index * data.stride)
            let across = start.loadUnaligned(as: Float.self)
            // USD, OBJ and PLY count from the bottom.
            return SIMD2(across, 1 - start.loadUnaligned(fromByteOffset: 4, as: Float.self))
        }
    }

    private static func indices(of submesh: MDLSubmesh) -> [UInt32] {
        let count = submesh.indexCount / 3 * 3
        let buffer = submesh.indexBuffer(asIndexType: .uInt32)
        guard buffer.length >= count * 4 else { return [] }
        let start = buffer.map().bytes
        return (0..<count).map { start.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }
    }

    // MARK: Colours

    private static func finish(of material: MDLMaterial?) -> Finish {
        guard let material else { return Finish(.plastic, 0xcccccc) }
        var tint = Tint(0xcccccc)
        if let color = material.property(with: .baseColor), let plain = plain(color) { tint = plain }
        func number(_ meaning: MDLMaterialSemantic) -> Double? {
            guard let property = material.property(with: meaning), property.type == .float else { return nil }
            return Double(property.floatValue)
        }
        let kind = Finish.Material.guess(
            name: material.name, metallic: number(.metallic), roughness: number(.roughness),
            opacity: number(.opacity) ?? 1)
        return Finish(kind, tint.hex)
    }

    private static func plain(_ property: MDLMaterialProperty) -> Tint? {
        switch property.type {
        // USD files give amounts of light.
        case .float3:
            let light = property.float3Value
            return Tint(red: display(light.x), green: display(light.y), blue: display(light.z))
        case .float4:
            let light = property.float4Value
            return Tint(red: display(light.x), green: display(light.y), blue: display(light.z))
        case .color:
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let color = property.color?.converted(to: space, intent: .defaultIntent, options: nil),
                let values = color.components, values.count > 2
            else { return nil }
            return Tint(red: Double(values[0]), green: Double(values[1]), blue: Double(values[2]))
        default: return nil
        }
    }

    private static func display(_ light: Float) -> Double {
        let light = min(max(Double(light), 0), 1)
        return light <= 0.003_130_8 ? light * 12.92 : 1.055 * pow(light, 1 / 2.4) - 0.055
    }

    // MARK: Pictures

    /// Enough to see what colour every part has.
    private static let side = 1024

    private static func texture(of material: MDLMaterial?) -> MDLTexture? {
        material?.property(with: .baseColor)?.textureSamplerValue?.texture
    }

    private static func picture(_ texture: MDLTexture) -> ModelPicture? {
        texture.imageFromTexture().flatMap { picture($0.takeUnretainedValue()) }
    }

    /// Reads a JPEG or PNG.
    private static func picture(_ file: Data) -> ModelPicture? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        guard let source = CGImageSourceCreateWithData(file as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return picture(image)
    }

    private static func picture(_ image: CGImage) -> ModelPicture? {
        let (width, height) = (min(image.width, side), min(image.height, side))
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return isDrawn ? ModelPicture(width: width, height: height, rgba: pixels) : nil
    }
}
