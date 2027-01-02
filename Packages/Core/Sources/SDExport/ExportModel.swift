import Foundation
import SDCatalog
import SDCore
import SDParametric

/// A home as named parts with plain materials, ready for any 3D format.
///
/// Metres, Y up, with the middle of the exported floors at zero.
public struct ExportModel: Sendable {
    public struct Look: Sendable, Hashable {
        public var tint: Tint
        public var roughness: Double
        public var metallic: Double
        public var opacity: Double
        public var glows: Bool
        /// For what shows a pattern. Nil for a single colour.
        public var covering: Covering?
    }

    public struct Piece: Sendable {
        public let look: Look
        public let mesh: MeshData
    }

    /// Something a person would pick up as one thing: a wall, a sofa.
    public struct Node: Sendable {
        public let name: String
        /// Floor and kind, for example "Ground Floor" and "Furniture".
        public let group: [String]
        public let position: SIMD3<Double>
        /// Degrees around Y, counter-clockwise from above.
        public let turn: Double
        public let pieces: [Piece]
        /// Its place in `floors`.
        var floor = 0
        /// The outdoor direction, for what stands in front of the rooms when seen from there.
        var outward: PlanPoint?
        /// Width, height and depth of a piece of furniture.
        var size: SIMD3<Double>?
    }

    public struct Selection: Sendable, Equatable {
        /// Nil for all.
        public var floors: Set<Floor.ID>?
        /// Nil for all. Walls come with the rooms they belong to.
        public var rooms: Set<Room.ID>?
        public var includesFurniture = true
        /// Without them one can look in from above.
        public var includesCeilings = false

        public init() {}
    }

    public let name: String
    public let nodes: [Node]
    /// What is in the model, where the plan has it.
    let floors: [Floor]
    /// From there to where the model has it.
    let shift: SIMD3<Double>
    /// Pixels along the longer side of each pattern. Nil for as many as it needs.
    var pictureDetail: Int?

    public init(_ project: Project, _ selection: Selection = Selection()) {
        name = project.name
        let floors = project.building.floors.compactMap { Self.cut($0, selection) }
        let points = floors.flatMap { floor in
            floor.rooms.flatMap { floor.outline(of: $0, .centerline) }
        }
        let bounds = PlanGeometry.bounds(points) ?? (.zero, .zero)
        let middle = (bounds.min + bounds.max) / 2
        let base = floors.map(\.elevation).min() ?? 0
        let shift = SIMD3<Double>(-middle.x, -base, -middle.y)

        let wells = StairWell.all(in: project.building, project.items)
        var nodes: [Node] = []
        for (index, floor) in floors.enumerated() {
            nodes += Self.shell(of: floor, project.surfaces, wells, shift, selection).map {
                var node = $0
                node.floor = index
                return node
            }
            guard selection.includesFurniture else { continue }
            let own = project.items.filter { $0.floor == floor.id }
            let outlines = floor.rooms.map { floor.outline(of: $0, .centerline) }
            for place in ItemScene.places(of: own, in: Building(floors: [floor])) {
                let item = place.item
                // Of a single room, only what is in it.
                if selection.rooms != nil,
                    !outlines.contains(where: { PlanGeometry.contains($0, item.position) })
                {
                    continue
                }
                nodes.append(
                    Node(
                        name: item.name,
                        group: [floor.name, item.isConnection ? "Connections" : "Furniture"],
                        position: place.base + shift,
                        turn: -item.angle * 180 / .pi,
                        pieces: FurnitureMesher.parts(item).filter { !$0.mesh.isEmpty }.map {
                            Piece(look: Look(item.finish($0.slot)), mesh: $0.mesh)
                        }, floor: index, outward: place.outward, size: item.size))
            }
        }
        self.nodes = nodes
        self.floors = floors
        self.shift = shift
    }

    /// A single piece, around the middle of its base.
    public init(_ item: CatalogItem) {
        name = item.name
        nodes = [
            Node(
                name: item.name, group: ["Home", "Furniture"], position: .zero, turn: 0,
                pieces: FurnitureMesher.parts(item.shape, size: item.size).filter { !$0.mesh.isEmpty }.map {
                    Piece(look: Look(item.finishes[$0.slot] ?? Finish(.lacquer, 0xc8c8c8)), mesh: $0.mesh)
                }, size: item.size)
        ]
        floors = []
        shift = .zero
    }

    /// The floor with only the chosen rooms and their walls.
    private static func cut(_ floor: Floor, _ selection: Selection) -> Floor? {
        if let floors = selection.floors, !floors.contains(floor.id) { return nil }
        guard let rooms = selection.rooms else { return floor.rooms.isEmpty ? nil : floor }
        return floor.keeping(rooms)
    }

    private static func shell(
        of floor: Floor, _ surfaces: [RoomSurfaces], _ wells: [StairWell], _ shift: SIMD3<Double>,
        _ selection: Selection
    ) -> [Node] {
        let rooms = Dictionary(floor.rooms.map { ("\($0.id)", $0.name) }, uniquingKeysWith: { $1 })
        var counts: [String: Int] = [:]
        // Light on a ceiling is for screens, not a thing.
        let parts = HomeScene.parts(for: Building(floors: [floor]), surfaces: surfaces, wells: wells).filter {
            if case .shine = $0.role { false } else { true }
        }
        let owned = Dictionary(grouping: parts.filter { !$0.mesh.isEmpty }, by: \.owner)
        return parts.filter { $0.id == $0.owner }.compactMap { part in
            let kind: (name: String, group: String)
            let room = part.id.split(separator: "-", maxSplits: 1).last.flatMap { rooms[String($0)] }
            switch part.role {
            case .exteriorWall: kind = ("Outside Wall", "Walls")
            case .interiorWall: kind = ("Inside Wall", "Walls")
            case .leaf: kind = ("Door", "Doors and Windows")
            case .fitting where part.id.hasPrefix(WellMesher.prefix): kind = ("Stair Opening", "Floors")
            case .fitting: kind = ("Doorway", "Doors and Windows")
            case .glass: kind = ("Window", "Doors and Windows")
            case .floor: kind = ("\(room ?? "Room") Floor", "Floors")
            case .ceiling, .strip, .shine:
                guard selection.includesCeilings else { return nil }
                kind = ("\(room ?? "Room") Ceiling", "Ceilings")
            }
            counts[kind.name, default: 0] += 1
            let isNumbered = room == nil
            return Node(
                name: isNumbered ? "\(kind.name) \(counts[kind.name] ?? 1)" : kind.name,
                group: [floor.name, kind.group], position: shift, turn: 0,
                pieces: (owned[part.id] ?? []).map { piece in
                    Piece(look: piece.covering.map { Look($0) } ?? Look(piece.role.finish), mesh: piece.mesh)
                }, outward: part.outward)
        }
    }

    public var triangleCount: Int {
        nodes.reduce(0) { $0 + $1.pieces.reduce(0) { $0 + $1.mesh.triangleCount } }
    }

    /// All materials, in a fixed order.
    var looks: [Look] {
        var seen: Set<Look> = []
        return nodes.flatMap(\.pieces).map(\.look).filter { seen.insert($0).inserted }
    }
}

extension ExportModel.Look {
    init(_ finish: Finish) {
        let surface = finish.material.surface
        tint = finish.tint
        roughness = surface.roughness
        metallic = surface.metallic
        opacity = surface.opacity
        glows = finish.material == .glow
    }

    init(_ covering: Covering) {
        let surface = covering.surface
        tint = covering.tint
        roughness = surface.roughness
        metallic = surface.metallic
        opacity = surface.opacity
        glows = false
        self.covering = CoveringTexture.size(of: covering) == nil ? nil : covering
    }

    /// The picture as a file.
    func picture(_ detail: Int?) -> Data? {
        covering.flatMap { CoveringTexture($0, detail: detail) }.map {
            PNGWriter.write(width: $0.picture.width, height: $0.picture.height, pixels: $0.picture.pixels)
        }
    }
}

/// Gives every name once, in the characters a format allows.
struct UniqueNames {
    private var used: Set<String> = []
    private let isAllowed: (Character) -> Bool

    init(allowing isAllowed: @escaping (Character) -> Bool) { self.isAllowed = isAllowed }

    static func isPlain(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber) || character == "_"
    }

    mutating func next(_ name: String) -> String {
        var base = String(name.map { isAllowed($0) ? $0 : "_" })
        if base.isEmpty || base.first?.isNumber == true { base = "_" + base }
        var result = base
        var number = 2
        while !used.insert(result).inserted {
            result = "\(base)_\(number)"
            number += 1
        }
        return result
    }
}

/// Short, exact numbers, the same in every language.
func short(_ value: Double, digits: Double = 10_000) -> String {
    let rounded = (value * digits).rounded() / digits
    if rounded == 0 { return "0" }
    return rounded == rounded.rounded() && abs(rounded) < 1e9 ? "\(Int(rounded))" : "\(rounded)"
}

extension Tint {
    /// Without the sRGB curve, as 3D formats want it.
    var linear: SIMD3<Double> {
        func line(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return [line(red), line(green), line(blue)]
    }
}
