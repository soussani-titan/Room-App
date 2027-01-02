import Foundation
import SDCore
import SDParametric

/// Writes a home as USDZ, which iPhones, Macs and most 3D programs open directly.
public enum USDWriter {
    public static func write(_ model: ExportModel, to url: URL) throws {
        let zip = try ZipWriter(url: url, alignment: 64)
        // The first file in the package is the one that opens.
        try zip.add("model.usda", data: Data(text(model).utf8))
        for (index, look) in model.looks.enumerated() {
            if let texture = look.picture(model.pictureDetail) {
                try zip.add("textures/\(name(index)).png", data: texture)
            }
        }
        try zip.finish()
    }

    private static func name(_ index: Int) -> String { "Material_\(index + 1)" }

    static func text(_ model: ExportModel) -> String {
        var lines = [
            "#usda 1.0", "(", "    customLayerData = { string creator = \"SpaceDraft\" }",
            "    defaultPrim = \"Home\"", "    metersPerUnit = 1", "    upAxis = \"Y\"", ")", "",
            "def Xform \"Home\" (", "    kind = \"component\"", ")", "{",
        ]
        let looks = model.looks
        let materials = Dictionary(
            uniqueKeysWithValues: looks.enumerated().map { ($1, name($0)) })
        lines.append("    def Scope \"Materials\"\n    {")
        for look in looks { lines += material(look, materials[look] ?? "") }
        lines.append("    }")

        var groups = UniqueNames(allowing: UniqueNames.isPlain)
        _ = groups.next("Materials")
        for floor in ordered(model.nodes.map { $0.group.first ?? "" }) {
            lines.append("    def Xform \"\(groups.next(floor))\"\n    {")
            let onFloor = model.nodes.filter { $0.group.first == floor }
            var kinds = UniqueNames(allowing: UniqueNames.isPlain)
            for kind in ordered(onFloor.map { $0.group.last ?? "" }) {
                lines.append("        def Xform \"\(kinds.next(kind))\"\n        {")
                var names = UniqueNames(allowing: UniqueNames.isPlain)
                for node in onFloor where node.group.last == kind {
                    lines += self.node(node, names.next(node.name), materials)
                }
                lines.append("        }")
            }
            lines.append("    }")
        }
        lines += ["}", ""]
        return lines.joined(separator: "\n")
    }

    private static func ordered(_ names: [String]) -> [String] {
        var seen: Set<String> = []
        return names.filter { seen.insert($0).inserted }
    }

    private static func material(_ look: ExportModel.Look, _ name: String) -> [String] {
        func color(_ value: SIMD3<Double>) -> String {
            "(\(short(value.x)), \(short(value.y)), \(short(value.z)))"
        }
        let tint = look.tint.linear
        let path = "/Home/Materials/\(name)"
        let hasPicture = look.covering != nil
        let picture =
            !hasPicture
            ? []
            : [
                "            def Shader \"Place\"", "            {",
                "                uniform token info:id = \"UsdPrimvarReader_float2\"",
                "                string inputs:varname = \"st\"",
                "                float2 outputs:result", "            }",
                "            def Shader \"Picture\"", "            {",
                "                uniform token info:id = \"UsdUVTexture\"",
                "                asset inputs:file = @textures/\(name).png@",
                "                token inputs:sourceColorSpace = \"sRGB\"",
                "                float2 inputs:st.connect = <\(path)/Place.outputs:result>",
                "                token inputs:wrapS = \"repeat\"",
                "                token inputs:wrapT = \"repeat\"",
                "                float3 outputs:rgb", "            }",
            ]
        return [
            "        def Material \"\(name)\"", "        {",
            "            token outputs:surface.connect = <\(path)/Surface.outputs:surface>",
            "            def Shader \"Surface\"", "            {",
            "                uniform token info:id = \"UsdPreviewSurface\"",
            hasPicture
                ? "                color3f inputs:diffuseColor.connect = <\(path)/Picture.outputs:rgb>"
                : "                color3f inputs:diffuseColor = \(color(look.glows ? .zero : tint))",
            "                color3f inputs:emissiveColor = \(color(look.glows ? tint : .zero))",
            "                float inputs:roughness = \(short(look.roughness))",
            "                float inputs:metallic = \(short(look.metallic))",
            "                float inputs:opacity = \(short(look.opacity))",
            "                token outputs:surface", "            }",
        ] + picture + ["        }"]
    }

    private static func node(
        _ node: ExportModel.Node, _ name: String, _ materials: [ExportModel.Look: String]
    ) -> [String] {
        let pad = "            "
        var lines = [
            "\(pad)def Xform \"\(name)\"", "\(pad){",
            "\(pad)    double3 xformOp:translate = (\(short(node.position.x)), \(short(node.position.y)), \(short(node.position.z)))",
        ]
        if node.turn != 0 {
            lines += [
                "\(pad)    float xformOp:rotateY = \(short(node.turn))",
                "\(pad)    uniform token[] xformOpOrder = [\"xformOp:translate\", \"xformOp:rotateY\"]",
            ]
        } else {
            lines.append("\(pad)    uniform token[] xformOpOrder = [\"xformOp:translate\"]")
        }
        for (index, piece) in node.pieces.enumerated() {
            let mesh = piece.mesh
            func list(_ values: [SIMD3<Float>]) -> String {
                values.map {
                    "(\(short(Double($0.x))), \(short(Double($0.y))), \(short(Double($0.z))))"
                }.joined(separator: ", ")
            }
            let low = mesh.positions.reduce(mesh.positions.first ?? .zero) { pointwiseMin($0, $1) }
            let high = mesh.positions.reduce(mesh.positions.first ?? .zero) { pointwiseMax($0, $1) }
            lines += [
                "\(pad)    def Mesh \"Part_\(index + 1)\" (",
                "\(pad)        prepend apiSchemas = [\"MaterialBindingAPI\"]", "\(pad)    )", "\(pad)    {",
                "\(pad)        uniform bool doubleSided = 1",
                "\(pad)        float3[] extent = [\(list([low, high]))]",
                "\(pad)        int[] faceVertexCounts = [\(Array(repeating: "3", count: mesh.triangleCount).joined(separator: ", "))]",
                "\(pad)        int[] faceVertexIndices = [\(mesh.indices.map(String.init).joined(separator: ", "))]",
                "\(pad)        rel material:binding = </Home/Materials/\(materials[piece.look] ?? "")>",
                "\(pad)        normal3f[] normals = [\(list(mesh.normals))] (",
                "\(pad)            interpolation = \"vertex\"",
                "\(pad)        )", "\(pad)        point3f[] points = [\(list(mesh.positions))]",
                "\(pad)        uniform token subdivisionScheme = \"none\"",
            ]
            if piece.look.covering != nil {
                let places = mesh.textureCoordinates.map {
                    "(\(short(Double($0.x))), \(short(Double($0.y))))"
                }
                lines += [
                    "\(pad)        texCoord2f[] primvars:st = [\(places.joined(separator: ", "))] (",
                    "\(pad)            interpolation = \"vertex\"", "\(pad)        )",
                ]
            }
            lines.append("\(pad)    }")
        }
        lines.append("\(pad)}")
        return lines
    }
}
