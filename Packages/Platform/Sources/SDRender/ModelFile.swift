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
        case "glb": return try GLBReader.read(Data(contentsOf: url), average: average)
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
        for case let mesh as MDLMesh in asset.childObjects(of: MDLMesh.self) {
            let place = MDLTransform.globalTransform(with: mesh, atTime: 0)
            guard let points = points(of: mesh, place, liesDown: liesDown) else { continue }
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
                parts.append(
                    .init(finish: finish(of: submesh.material), points: points, triangles: triangles))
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
        if let color = material.property(with: .baseColor) {
            if let picture = color.textureSamplerValue?.texture?.imageFromTexture()?.takeUnretainedValue(),
                let mean = average(picture)
            {
                tint = mean
            } else if let plain = plain(color) {
                tint = plain
            }
        }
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

    /// The mean colour of a picture file.
    private static func average(_ file: Data) -> Tint? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 64,
        ]
        guard let source = CGImageSourceCreateWithData(file as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return average(image)
    }

    private static func average(_ image: CGImage) -> Tint? {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let isDrawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                    bytesPerRow: side * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { return nil }
        var sum = SIMD4<Double>.zero
        for start in stride(from: 0, to: pixels.count, by: 4) {
            for channel in 0..<4 { sum[channel] += Double(pixels[start + channel]) }
        }
        // Empty parts of the picture don't count.
        guard sum.w > 0 else { return nil }
        return Tint(red: sum.x / sum.w, green: sum.y / sum.w, blue: sum.z / sum.w)
    }
}
