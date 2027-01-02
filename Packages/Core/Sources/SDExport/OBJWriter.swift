import Foundation
import SDCore
import SDParametric

/// Writes a home as OBJ with its materials, for Blender, SketchUp and others.
public enum OBJWriter {
    /// A zip with the model, its materials and a note about units.
    public static func write(_ model: ExportModel, to url: URL) throws {
        let (obj, materials) = texts(model)
        let zip = try ZipWriter(url: url)
        try zip.add("home.obj", data: Data(obj.utf8))
        try zip.add("home.mtl", data: Data(materials.utf8))
        for (index, look) in model.looks.enumerated() {
            if let texture = look.picture(model.pictureDetail) {
                try zip.add("\(name(index)).png", data: texture)
            }
        }
        try zip.finish()
    }

    private static func name(_ index: Int) -> String { "material_\(index + 1)" }

    static func texts(_ model: ExportModel) -> (obj: String, materials: String) {
        let looks = model.looks
        let names = Dictionary(uniqueKeysWithValues: looks.enumerated().map { ($1, name($0)) })
        var materials = ["# SpaceDraft"]
        for look in looks {
            // Programs show these colors as they are, unlike those in USD and glTF.
            let text =
                look.covering == nil
                ? "\(short(look.tint.red)) \(short(look.tint.green)) \(short(look.tint.blue))" : "1 1 1"
            materials += ["", "newmtl \(names[look] ?? "")", "Kd \(text)", "Ks 0.04 0.04 0.04"]
            if look.covering != nil { materials.append("map_Kd \(names[look] ?? "").png") }
            if look.glows { materials.append("Ke \(text)") }
            materials += [
                // The older format knows a highlight's size, newer programs read the last two.
                "Ns \(short(pow(1 - look.roughness, 2) * 1000))", "d \(short(look.opacity))", "illum 2",
                "Pr \(short(look.roughness))", "Pm \(short(look.metallic))",
            ]
        }

        var lines = ["# SpaceDraft", "# Units: metres, Y up", "mtllib home.mtl"]
        var unique = UniqueNames { UniqueNames.isPlain($0) || $0 == "-" }
        var base = 1
        for node in model.nodes {
            lines.append("o \(unique.next((node.group + [node.name]).joined(separator: "-")))")
            let turn = node.turn * .pi / 180
            func turned(_ v: SIMD3<Float>) -> SIMD3<Double> {
                let (x, z) = (Double(v.x), Double(v.z))
                return [x * cos(turn) + z * sin(turn), Double(v.y), -x * sin(turn) + z * cos(turn)]
            }
            for piece in node.pieces {
                let mesh = piece.mesh
                for position in mesh.positions {
                    let p = turned(position) + node.position
                    lines.append("v \(short(p.x)) \(short(p.y)) \(short(p.z))")
                }
                for uv in mesh.textureCoordinates {
                    lines.append("vt \(short(Double(uv.x))) \(short(Double(uv.y)))")
                }
                for normal in mesh.normals {
                    let n = turned(normal)
                    lines.append("vn \(short(n.x)) \(short(n.y)) \(short(n.z))")
                }
                lines.append("usemtl \(names[piece.look] ?? "")")
                for start in stride(from: 0, to: mesh.indices.count, by: 3) {
                    let corners = (0..<3).map { offset in
                        let index = base + Int(mesh.indices[start + offset])
                        return "\(index)/\(index)/\(index)"
                    }
                    lines.append("f " + corners.joined(separator: " "))
                }
                base += mesh.positions.count
            }
        }
        return (lines.joined(separator: "\n") + "\n", materials.joined(separator: "\n") + "\n")
    }
}
