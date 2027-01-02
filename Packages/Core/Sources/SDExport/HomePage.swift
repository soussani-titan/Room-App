import Foundation
import SDCatalog
import SDCore
import SDDesign
import SDParametric
import SDPlan2D

/// Writes a home as one web page: a 3D view to turn and walk through, and the plans. The page loads
/// nothing from anywhere, so it works offline and nobody learns who opens it.
///
/// Where a browser runs no scripts, as in the preview of a file on an iPhone, the plans remain.
enum HomePage {
    static func html(_ project: Project, _ plan: ExportPlan, pictureDetail: Int = 512) throws -> String {
        var selection = ExportModel.Selection()
        selection.includesCeilings = true
        var model = ExportModel(project, selection)
        model.pictureDetail = pictureDetail
        var geometry = Geometry()
        let scene = scene(of: model, project, plan, &geometry)
        let shapes = Data(Deflate.compress([UInt8](geometry.shapes)))
        let json = try JSONSerialization.data(
            withJSONObject: scene.merging([
                "shapes": [shapes.count, geometry.shapes.count], "pictures": geometry.pictures.map(\.count),
            ]) { $1 }, options: .sortedKeys)
        let bytes = geometry.pictures.reduce(shapes, +)

        let plans = model.floors.map { floor in
            // The names of layers would be there once for every floor.
            let svg = SVGWriter.svg(drawing(of: floor, project, plan), scale: 60)
                .replacingOccurrences(of: "<g id=", with: "<g class=")
            return "<figure><figcaption>\(escaped(floor.name))</figcaption>\(svg)</figure>"
        }
        return template.replacing([
            "TITLE": escaped(project.name), "PLANS": plans.joined(separator: "\n"),
            // Nothing in here may end the script.
            "SCENE": String(decoding: json, as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c"),
            "BYTES": bytes.base64EncodedString(),
        ])
    }

    private static func drawing(of floor: Floor, _ project: Project, _ plan: ExportPlan) -> Drawing {
        var options = FloorPlan.Options(
            scale: 60, units: plan.units, finished: plan.finished, showsDimensions: plan.showsDimensions)
        options.items = project.items.furniture
        options.lowered = floor.loweredShapes(project.surfaces)
        options.wells = StairWell.all(in: project.building, project.items)
        return FloorPlan.drawing(of: floor, options)
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: Scene

    private static func scene(
        of model: ExportModel, _ project: Project, _ plan: ExportPlan, _ geometry: inout Geometry
    ) -> [String: Any] {
        let looks = model.looks
        let numbers = Dictionary(uniqueKeysWithValues: looks.enumerated().map { ($1, $0) })
        var nodes: [[String: Any]] = []
        for node in model.nodes where !node.pieces.isEmpty {
            var entry: [String: Any] = [
                "name": node.name, "kind": node.group.last ?? "", "floor": node.floor,
                "at": [node.position.x, node.position.y, node.position.z].map { exact($0) },
                "turn": exact(node.turn * .pi / 180),
                "pieces": node.pieces.map { piece in
                    [
                        geometry.add(piece.mesh, hasPicture: piece.look.covering != nil),
                        numbers[piece.look] ?? 0,
                    ]
                },
            ]
            if let outward = node.outward { entry["outward"] = [exact(outward.x), exact(outward.y)] }
            if let size = node.size {
                let sides = [size.x, size.z, size.y].map { plan.units.smallLength($0) }
                entry["size"] = sides.joined(separator: " × ")
            }
            nodes.append(entry)
        }
        let materials = looks.map { look -> [String: Any] in
            let color = look.tint.linear
            var material: [String: Any] = [
                "color": [color.x, color.y, color.z, look.opacity].map { exact($0) },
                "surface": [look.roughness, look.metallic, look.glows ? 1 : 0],
            ]
            if let picture = look.picture(model.pictureDetail) {
                material["picture"] = geometry.pictures.count
                geometry.pictures.append(picture)
            }
            return material
        }
        return [
            "units": plan.units == .metric ? "metric" : "imperial", "nodes": nodes, "looks": materials,
            "meshes": geometry.meshes,
            "floors": model.floors.map { entry(for: $0, model.shift, project, plan) },
        ]
    }

    private static func entry(
        for floor: Floor, _ shift: SIMD3<Double>, _ project: Project, _ plan: ExportPlan
    ) -> [String: Any] {
        func place(_ point: PlanPoint) -> [Any] { [exact(point.x + shift.x), exact(point.y + shift.z)] }
        let rooms = floor.rooms.compactMap { room -> [String: Any]? in
            let outline = floor.outline(of: room, .centerline)
            guard outline.count > 2, let alone = floor.keeping([room.id]) else { return nil }
            var walker = Walker()
            walker.enter(alone, of: project.building, among: project.items)
            let area = floor.area(of: room, plan.finished ? .finished : .raw)
            return [
                "name": room.name, "area": plan.units.area(area), "size": exact(area),
                "base": exact(floor.elevation + room.floorBuildUp + shift.y), "outline": outline.map(place),
                "middle": place(PlanGeometry.labelPoint(in: outline)), "start": place(walker.position),
                "heading": exact(walker.heading),
            ]
        }
        return [
            "name": floor.name, "base": exact(floor.elevation + shift.y), "rooms": rooms,
            "walls": Walker.walls(of: floor).map { wall in
                place(wall.start) + place(wall.end) + [exact(wall.halfThickness)]
            },
        ]
    }

    /// A tenth of a millimetre is plenty, and the file stays small.
    private static func exact(_ value: Double) -> Any {
        let rounded = (value * 10_000).rounded() / 10_000
        return NSDecimalNumber(string: short(rounded.isFinite ? rounded : 0))
    }

    /// Shapes and pictures as bytes. What is there several times, like chairs, is stored once.
    private struct Geometry {
        var shapes = Data()
        var pictures: [Data] = []
        /// Corners, indices, whether there is a picture on it, middle and half its longest side.
        private(set) var meshes: [[Any]] = []
        private var known: [Data: Int] = [:]

        mutating func add(_ mesh: MeshData, hasPicture: Bool) -> Int {
            let low = mesh.positions.reduce(mesh.positions.first ?? .zero) { pointwiseMin($0, $1) }
            let high = mesh.positions.reduce(mesh.positions.first ?? .zero) { pointwiseMax($0, $1) }
            let middle = (low + high) / 2
            let reach = max((high - low).max() / 2, 1e-4)
            var bytes = Data()
            func append<Value: FixedWidthInteger>(_ value: Value) {
                withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
            }
            for index in mesh.positions.indices {
                let point = (mesh.positions[index] - middle) / reach * 32767
                for axis in 0..<3 { append(Int16(min(max(point[axis].rounded(), -32767), 32767))) }
                append(Int16(0))
                let normal = mesh.normals[index] * 127
                for axis in 0..<3 { append(Int8(min(max(normal[axis].rounded(), -127), 127))) }
                append(Int8(0))
                guard hasPicture else { continue }
                // Here pictures start at the top.
                append(mesh.textureCoordinates[index].x.bitPattern)
                append((1 - mesh.textureCoordinates[index].y).bitPattern)
            }
            if mesh.positions.count <= 65536 {
                for index in mesh.indices { append(UInt16(index)) }
                if !mesh.indices.count.isMultiple(of: 2) { append(UInt16(0)) }
            } else {
                for index in mesh.indices { append(index) }
            }
            let entry: [Any] =
                [mesh.positions.count, mesh.indices.count, hasPicture ? 1 : 0]
                + [middle.x, middle.y, middle.z, reach].map { exact(Double($0)) }
            // Places and sizes are not in the bytes.
            let key = Data("\(entry)".utf8) + bytes
            if let number = known[key] { return number }
            known[key] = meshes.count
            meshes.append(entry)
            shapes.append(bytes)
            return meshes.count - 1
        }
    }
}

extension String {
    /// Puts text where the template says `{{NAME}}`, in one go, so nobody's text is taken for a name.
    fileprivate func replacing(_ values: [String: String]) -> String {
        var result = ""
        var rest = self[...]
        while let start = rest.range(of: "{{"), let end = rest[start.upperBound...].range(of: "}}") {
            result += rest[..<start.lowerBound]
            let name = String(rest[start.upperBound..<end.lowerBound])
            result += values[name] ?? ""
            rest = rest[end.upperBound...]
        }
        return result + rest
    }
}
