import Foundation
import SDCore
import SDParametric

/// Reads binary glTF files, the most common format for free 3D models.
///
/// It takes what a piece of furniture needs: shapes, where they are, and the colours on them.
public enum GLBReader {
    /// - Parameter picture: reads a JPEG or PNG picture. Nil when it can't be read.
    public static func read(_ data: Data, picture: @escaping (Data) -> ModelPicture?) throws -> RawModel {
        let bytes = [UInt8](data)
        guard bytes.count > 20, number(bytes, 0) == 0x4654_6c67, number(bytes, 4) == 2 else {
            throw RawModel.ReadError.unreadable
        }
        var (json, buffer): (Data?, [UInt8]) = (nil, [])
        var place = 12
        while place + 8 <= bytes.count {
            let (length, kind) = (Int(number(bytes, place)), number(bytes, place + 4))
            guard length <= bytes.count - place - 8 else { throw RawModel.ReadError.unreadable }
            let chunk = bytes[place + 8..<place + 8 + length]
            if kind == 0x4e4f_534a, json == nil { json = Data(chunk) }
            if kind == 0x004e_4942, buffer.isEmpty { buffer = Array(chunk) }
            place += 8 + length
        }
        guard let json, let file = try? JSONDecoder().decode(File.self, from: json) else {
            throw RawModel.ReadError.unreadable
        }
        let packing = (file.extensionsRequired ?? []).first {
            $0.contains("draco") || $0.contains("meshopt") || $0.contains("quantization")
        }
        if let packing { throw RawModel.ReadError.packed(packing) }
        let model = Reader(file: file, buffer: buffer, picture: picture).model()
        guard model.triangleCount > 0 else { throw RawModel.ReadError.empty }
        return model
    }

    private static func number(_ bytes: [UInt8], _ place: Int) -> UInt32 {
        let low = UInt32(bytes[place]) | UInt32(bytes[place + 1]) << 8
        return low | UInt32(bytes[place + 2]) << 16 | UInt32(bytes[place + 3]) << 24
    }

    // MARK: The file's description

    private struct File: Decodable {
        struct Scene: Decodable { var nodes: [Int]? }
        struct Node: Decodable {
            var children: [Int]?
            var mesh: Int?
            var matrix: [Double]?
            var translation: [Double]?
            var rotation: [Double]?
            var scale: [Double]?
        }
        struct Mesh: Decodable {
            struct Primitive: Decodable {
                var attributes: [String: Int]
                var indices: Int?
                var material: Int?
                var mode: Int?
            }
            var primitives: [Primitive]
        }
        struct Material: Decodable {
            struct Surface: Decodable {
                struct Picture: Decodable {
                    var index: Int
                    var texCoord: Int?
                    var extensions: Extensions?

                    struct Extensions: Decodable {
                        var move: Move?
                        enum CodingKeys: String, CodingKey { case move = "KHR_texture_transform" }
                    }

                    /// How a picture repeats.
                    struct Move: Decodable {
                        var offset: [Float]?
                        var rotation: Float?
                        var scale: [Float]?
                        var texCoord: Int?

                        func callAsFunction(_ place: SIMD2<Float>) -> SIMD2<Float> {
                            var place = place
                            if let scale, scale.count == 2 { place *= SIMD2(scale[0], scale[1]) }
                            if let rotation {
                                let (c, s) = (cos(rotation), sin(rotation))
                                place = SIMD2(place.x * c + place.y * s, place.y * c - place.x * s)
                            }
                            if let offset, offset.count == 2 { place += SIMD2(offset[0], offset[1]) }
                            return place
                        }
                    }
                }
                var baseColorFactor: [Double]?
                var baseColorTexture: Picture?
                var metallicFactor: Double?
                var metallicRoughnessTexture: Picture?
                var roughnessFactor: Double?
            }
            var name: String?
            var pbrMetallicRoughness: Surface?
            var alphaMode: String?
            var doubleSided: Bool?
        }
        struct Accessor: Decodable {
            var bufferView: Int?
            var byteOffset: Int?
            var componentType: Int
            var count: Int
            var type: String
        }
        struct View: Decodable {
            var byteOffset: Int?
            var byteLength: Int
            var byteStride: Int?
        }
        struct Texture: Decodable { var source: Int? }
        struct Image: Decodable { var bufferView: Int? }

        var scene: Int?
        var scenes: [Scene]?
        var nodes: [Node]?
        var meshes: [Mesh]?
        var materials: [Material]?
        var accessors: [Accessor]?
        var bufferViews: [View]?
        var textures: [Texture]?
        var images: [Image]?
        var extensionsRequired: [String]?
    }

    /// Three columns and a move.
    private struct Place {
        var x: SIMD3<Double> = [1, 0, 0]
        var y: SIMD3<Double> = [0, 1, 0]
        var z: SIMD3<Double> = [0, 0, 1]
        var origin = SIMD3<Double>.zero

        func turn(_ v: SIMD3<Double>) -> SIMD3<Double> { x * v.x + y * v.y + z * v.z }
        func callAsFunction(_ point: SIMD3<Double>) -> SIMD3<Double> { origin + turn(point) }

        func then(_ inner: Place) -> Place {
            Place(x: turn(inner.x), y: turn(inner.y), z: turn(inner.z), origin: self(inner.origin))
        }

        /// Mirrored models have their triangles the wrong way around.
        var isMirrored: Bool {
            let side: SIMD3<Double> = [
                x.y * y.z - x.z * y.y, x.z * y.x - x.x * y.z, x.x * y.y - x.y * y.x,
            ]
            return (side * z).sum() < 0
        }

        init() {}

        init(x: SIMD3<Double>, y: SIMD3<Double>, z: SIMD3<Double>, origin: SIMD3<Double>) {
            (self.x, self.y, self.z, self.origin) = (x, y, z, origin)
        }

        init(_ node: File.Node) {
            if let m = node.matrix, m.count == 16 {
                self.init(
                    x: [m[0], m[1], m[2]], y: [m[4], m[5], m[6]], z: [m[8], m[9], m[10]],
                    origin: [m[12], m[13], m[14]])
                return
            }
            self.init()
            if let q = node.rotation, q.count == 4 {
                let v: SIMD3<Double> = [q[0], q[1], q[2]]
                func turn(_ p: SIMD3<Double>) -> SIMD3<Double> {
                    func across(_ b: SIMD3<Double>) -> SIMD3<Double> {
                        [v.y * b.z - v.z * b.y, v.z * b.x - v.x * b.z, v.x * b.y - v.y * b.x]
                    }
                    let side = across(p) * 2
                    return p + side * q[3] + across(side)
                }
                (x, y, z) = (turn(x), turn(y), turn(z))
            }
            if let s = node.scale, s.count == 3 { (x, y, z) = (x * s[0], y * s[1], z * s[2]) }
            if let t = node.translation, t.count == 3 { origin = [t[0], t[1], t[2]] }
        }
    }

    // MARK: Reading

    private struct Reader {
        let file: File
        let buffer: [UInt8]
        let picture: (Data) -> ModelPicture?

        private struct Surface {
            var finish = Finish(.plastic, 0xcccccc)
            var picture: ModelPicture?
            /// Which of several ways to wrap the picture counts.
            var wrapping = 0
            var move: File.Material.Surface.Picture.Move?
        }

        func model() -> RawModel {
            let nodes = file.nodes ?? []
            let surfaces = surfaces()
            let scene = (file.scenes ?? []).at(file.scene ?? 0)
            var parts: [RawModel.Part] = []
            // Deeper than this is a circle in a damaged file.
            func visit(_ index: Int, _ outer: Place, depth: Int) {
                guard let node = nodes.at(index), depth < 64 else { return }
                let place = outer.then(Place(node))
                if let mesh = node.mesh.flatMap({ (file.meshes ?? []).at($0) }) {
                    for primitive in mesh.primitives {
                        parts += self.parts(primitive, place, surfaces)
                    }
                }
                for child in node.children ?? [] { visit(child, place, depth: depth + 1) }
            }
            for index in scene?.nodes ?? Array(nodes.indices) { visit(index, Place(), depth: 0) }
            return RawModel(parts: parts)
        }

        private func parts(
            _ primitive: File.Mesh.Primitive, _ place: Place, _ surfaces: [Surface]
        ) -> [RawModel.Part] {
            guard let points = primitive.attributes["POSITION"].flatMap(points) else { return [] }
            var corners = (0..<UInt32(points.count)).map { $0 }
            if let index = primitive.indices {
                guard let indices = indices(index) else { return [] }
                corners = indices
            }
            guard corners.allSatisfy({ $0 < points.count }) else { return [] }
            var triangles: [UInt32] = []
            switch primitive.mode ?? 4 {
            case 4: triangles = Array(corners.prefix(corners.count / 3 * 3))
            case 5 where corners.count > 2:
                for start in 0..<corners.count - 2 {
                    let (a, b) = start.isMultiple(of: 2) ? (start, start + 1) : (start + 1, start)
                    triangles += [corners[a], corners[b], corners[start + 2]]
                }
            case 6 where corners.count > 2:
                for start in 1..<corners.count - 1 {
                    triangles += [corners[0], corners[start], corners[start + 1]]
                }
            default: return []  // Points and lines.
            }
            if place.isMirrored {
                for start in stride(from: 0, to: triangles.count, by: 3) {
                    triangles.swapAt(start + 1, start + 2)
                }
            }
            let surface = primitive.material.flatMap { surfaces.at($0) } ?? Surface()
            let part = RawModel.Part(
                finish: surface.finish, points: points.map { place($0) }, triangles: triangles)
            guard let picture = surface.picture else { return [part] }
            var places = primitive.attributes["TEXCOORD_\(surface.wrapping)"].flatMap(wrap) ?? []
            if let move = surface.move { places = places.map { move($0) } }
            return part.divided(by: picture, at: places, tint: surface.finish.tint)
        }

        private func surfaces() -> [Surface] {
            var known: [Int: ModelPicture] = [:]
            return (file.materials ?? []).map { material in
                var surface = Surface(finish: finish(material))
                guard let color = material.pbrMetallicRoughness?.baseColorTexture,
                    let source = (file.textures ?? []).at(color.index)?.source,
                    let view = (file.images ?? []).at(source)?.bufferView, let bytes = bytes(view)
                else { return surface }
                surface.move = color.extensions?.move
                surface.wrapping = surface.move?.texCoord ?? color.texCoord ?? 0
                surface.picture = known[view] ?? picture(Data(bytes))
                known[view] = surface.picture
                return surface
            }
        }

        private func finish(_ material: File.Material) -> Finish {
            let surface = material.pbrMetallicRoughness
            let factor = surface?.baseColorFactor ?? [1, 1, 1, 1]
            var tint = Tint(red: 1, green: 1, blue: 1)
            if factor.count == 4 {
                tint = Tint(
                    red: Self.display(factor[0]), green: Self.display(factor[1]),
                    blue: Self.display(factor[2]))
            }
            let hasPicture = surface?.metallicRoughnessTexture != nil
            let kind = Finish.Material.guess(
                name: material.name ?? "",
                // Files that leave it out mean metal by the rules, and hardly ever in fact.
                metallic: hasPicture ? nil : surface?.metallicFactor,
                roughness: hasPicture ? nil : surface?.roughnessFactor,
                opacity: material.alphaMode == "BLEND" && factor.count == 4 ? factor[3] : 1)
            return Finish(kind, tint.hex)
        }

        /// From light to what a screen is told.
        private static func display(_ light: Double) -> Double {
            light <= 0.003_130_8 ? max(light, 0) * 12.92 : 1.055 * pow(min(light, 1), 1 / 2.4) - 0.055
        }

        private func bytes(_ view: Int) -> ArraySlice<UInt8>? {
            guard let view = (file.bufferViews ?? []).at(view) else { return nil }
            let start = view.byteOffset ?? 0
            guard start >= 0, view.byteLength >= 0, view.byteLength <= buffer.count - start else {
                return nil
            }
            return buffer[start..<start + view.byteLength]
        }

        /// Where each element of a list starts, if all of them are there.
        private func starts(_ accessor: File.Accessor, width: Int) -> [Int]? {
            guard let index = accessor.bufferView, let view = (file.bufferViews ?? []).at(index),
                let bytes = bytes(index), accessor.count >= 0, accessor.count <= bytes.count
            else { return nil }
            let stride = view.byteStride ?? width
            let offset = accessor.byteOffset ?? 0
            guard stride >= width, stride < 1024, offset >= 0 else { return nil }
            guard accessor.count == 0 || offset + (accessor.count - 1) * stride + width <= bytes.count
            else { return nil }
            return (0..<accessor.count).map { bytes.startIndex + offset + $0 * stride }
        }

        private func points(_ index: Int) -> [SIMD3<Double>]? {
            guard let accessor = (file.accessors ?? []).at(index), accessor.type == "VEC3",
                accessor.componentType == 5126, let starts = starts(accessor, width: 12)
            else { return nil }
            return starts.map { start in
                var point = SIMD3<Double>.zero
                for axis in 0..<3 {
                    let value = Float(bitPattern: number(buffer, start + axis * 4))
                    point[axis] = value.isFinite ? Double(value) : 0
                }
                return point
            }
        }

        /// Where points are in a picture.
        private func wrap(_ index: Int) -> [SIMD2<Float>]? {
            guard let accessor = (file.accessors ?? []).at(index), accessor.type == "VEC2" else {
                return nil
            }
            func short(_ start: Int) -> Float {
                Float(UInt16(buffer[start]) | UInt16(buffer[start + 1]) << 8) / 65535
            }
            switch accessor.componentType {
            case 5121:
                return starts(accessor, width: 2)?.map {
                    SIMD2(Float(buffer[$0]) / 255, Float(buffer[$0 + 1]) / 255)
                }
            case 5123: return starts(accessor, width: 4)?.map { SIMD2(short($0), short($0 + 2)) }
            case 5126:
                return starts(accessor, width: 8)?.map {
                    SIMD2(
                        Float(bitPattern: number(buffer, $0)), Float(bitPattern: number(buffer, $0 + 4)))
                }
            default: return nil
            }
        }

        private func indices(_ index: Int) -> [UInt32]? {
            guard let accessor = (file.accessors ?? []).at(index), accessor.type == "SCALAR" else {
                return nil
            }
            switch accessor.componentType {
            case 5121: return starts(accessor, width: 1)?.map { UInt32(buffer[$0]) }
            case 5123:
                return starts(accessor, width: 2)?.map { UInt32(buffer[$0]) | UInt32(buffer[$0 + 1]) << 8 }
            case 5125: return starts(accessor, width: 4)?.map { number(buffer, $0) }
            default: return nil
            }
        }
    }
}

extension Array {
    /// Nil where a damaged file points to something that isn't there.
    fileprivate func at(_ index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
