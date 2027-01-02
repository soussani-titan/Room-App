import Foundation
import SDCore
import SDParametric

/// Writes a home as binary glTF, for browsers and game engines.
public enum GLBWriter {
    public static func data(_ model: ExportModel) throws -> Data {
        var bytes = Data()
        var views: [[String: Any]] = []
        var accessors: [[String: Any]] = []

        func add(_ values: [Float], width: Int, bounds: Bool) -> Int {
            views.append([
                "buffer": 0, "byteOffset": bytes.count, "byteLength": values.count * 4, "target": 34962,
            ])
            for value in values { append(value.bitPattern, to: &bytes) }
            var accessor: [String: Any] = [
                "bufferView": views.count - 1, "componentType": 5126, "count": values.count / width,
                "type": width == 3 ? "VEC3" : "VEC2",
            ]
            if bounds {
                let columns = (0..<width).map { axis in
                    stride(from: axis, to: values.count, by: width).map { Double(values[$0]) }
                }
                accessor["min"] = columns.map { $0.min() ?? 0 }
                accessor["max"] = columns.map { $0.max() ?? 0 }
            }
            accessors.append(accessor)
            return accessors.count - 1
        }

        func add(indices: [UInt32]) -> Int {
            views.append([
                "buffer": 0, "byteOffset": bytes.count, "byteLength": indices.count * 4, "target": 34963,
            ])
            for index in indices { append(index, to: &bytes) }
            accessors.append([
                "bufferView": views.count - 1, "componentType": 5125, "count": indices.count,
                "type": "SCALAR",
            ])
            return accessors.count - 1
        }

        let looks = model.looks
        let numbers = Dictionary(uniqueKeysWithValues: looks.enumerated().map { ($1, $0) })
        var meshes: [[String: Any]] = []
        var nodes: [[String: Any]] = []
        for node in model.nodes where !node.pieces.isEmpty {
            let primitives = node.pieces.map { piece -> [String: Any] in
                let mesh = piece.mesh
                return [
                    "attributes": [
                        "POSITION": add(
                            mesh.positions.flatMap { [$0.x, $0.y, $0.z] }, width: 3, bounds: true),
                        "NORMAL": add(mesh.normals.flatMap { [$0.x, $0.y, $0.z] }, width: 3, bounds: false),
                        "TEXCOORD_0": add(
                            // Here pictures start at the top.
                            mesh.textureCoordinates.flatMap { [$0.x, 1 - $0.y] }, width: 2, bounds: false),
                    ], "indices": add(indices: mesh.indices), "material": numbers[piece.look] ?? 0,
                ]
            }
            meshes.append(["name": node.name, "primitives": primitives])
            let half = node.turn * .pi / 360
            nodes.append([
                "name": node.name, "mesh": meshes.count - 1,
                "translation": [node.position.x, node.position.y, node.position.z],
                "rotation": [0, sin(half), 0, cos(half)],
            ])
        }

        var images: [[String: Any]] = []
        let materials = looks.map { look -> [String: Any] in
            var color = look.tint.linear
            var surface: [String: Any] = [
                "metallicFactor": look.metallic, "roughnessFactor": look.roughness,
            ]
            if let texture = look.picture(model.pictureDetail) {
                color = [1, 1, 1]
                surface["baseColorTexture"] = ["index": images.count]
                images.append(["bufferView": views.count, "mimeType": "image/png"])
                views.append(["buffer": 0, "byteOffset": bytes.count, "byteLength": texture.count])
                bytes.append(texture)
                while bytes.count % 4 != 0 { bytes.append(0) }
            }
            surface["baseColorFactor"] = [color.x, color.y, color.z, look.opacity]
            var material: [String: Any] = ["pbrMetallicRoughness": surface, "doubleSided": true]
            if look.opacity < 1 { material["alphaMode"] = "BLEND" }
            if look.glows { material["emissiveFactor"] = [color.x, color.y, color.z] }
            return material
        }

        var root: [String: Any] = [
            "asset": ["version": "2.0", "generator": "SpaceDraft"], "scene": 0,
            "scenes": [["name": model.name, "nodes": Array(nodes.indices)]],
        ]
        if !nodes.isEmpty {
            root["nodes"] = nodes
            root["meshes"] = meshes
            root["materials"] = materials
            root["accessors"] = accessors
            root["bufferViews"] = views
            if !images.isEmpty {
                root["images"] = images
                root["samplers"] = [["wrapS": 10497, "wrapT": 10497, "magFilter": 9729, "minFilter": 9987]]
                root["textures"] = images.indices.map { ["source": $0, "sampler": 0] }
            }
            root["buffers"] = [["byteLength": bytes.count]]
        }
        var json = try JSONSerialization.data(withJSONObject: root, options: .sortedKeys)
        while json.count % 4 != 0 { json.append(0x20) }

        var file = Data()
        append(0x4654_6c67, to: &file)  // "glTF"
        append(2, to: &file)
        append(UInt32(12 + 8 + json.count + (bytes.isEmpty ? 0 : 8 + bytes.count)), to: &file)
        append(UInt32(json.count), to: &file)
        append(0x4e4f_534a, to: &file)  // "JSON"
        file.append(json)
        if !bytes.isEmpty {
            append(UInt32(bytes.count), to: &file)
            append(0x004e_4942, to: &file)  // "BIN"
            file.append(bytes)
        }
        return file
    }

    private static func append(_ value: UInt32, to data: inout Data) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
}
