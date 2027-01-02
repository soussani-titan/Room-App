import Foundation
import SDCore

/// One drawable piece of the home. Renderers redraw only the parts that changed.
public struct ScenePart: Sendable, Equatable, Identifiable {
    public enum Role: Sendable, Equatable {
        case exteriorWall, interiorWall, glass
        /// A door, which stands open for whoever walks through.
        case leaf(Finish)
        /// Frames, handles and boards of doors and windows.
        case fitting(Finish)
        case floor(RoomType)
        /// Only for views from inside.
        case ceiling
        /// An LED strip, and its light on the ceiling above. The light fades from 0 to 1 along the
        /// second texture coordinate.
        case strip(Tint)
        case shine(Tint)

        /// Seen from above, it would hide the room.
        var isOverhead: Bool {
            switch self {
            case .ceiling, .strip, .shine: true
            default: false
            }
        }
    }

    public let id: String
    public let floor: Floor.ID
    public let role: Role
    public let mesh: MeshData
    /// The outdoor direction, for exterior walls and what is set in them.
    public let outward: PlanPoint?
    /// What a design puts on it. Then the texture coordinates of the mesh count repeats of its picture.
    public var covering: Covering?
    /// Parts of the same wall share this.
    public var owner: String
    /// The wall or the room it belongs to.
    public var wall: Wall.ID?
    public var room: Room.ID?
    /// The room whose light falls on it. Nil outdoors, and where nobody asked for it.
    public var litIn: Room.ID?
}

/// The home as it will be, with plaster, tiles and screed on.
public enum HomeScene {
    /// - Parameters:
    ///   - wells: stairs, which need openings in the floors above them.
    ///   - isLitByRoom: splits walls, so that every room can have light of its own.
    public static func parts(
        for building: Building, surfaces: [RoomSurfaces] = [], wells: [StairWell] = [],
        isLitByRoom: Bool = false
    ) -> [ScenePart] {
        let surfaces = Dictionary(surfaces.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        return building.floors.flatMap { floor in
            let parts = parts(for: floor, surfaces, wells, isSplit: isLitByRoom)
            return isLitByRoom ? lit(parts, in: floor) : parts
        }
    }

    /// Finds the room for everything that isn't one side of a wall.
    private static func lit(_ parts: [ScenePart], in floor: Floor) -> [ScenePart] {
        var inside: [Wall.ID: Room.ID] = [:]
        for room in floor.rooms {
            for edge in room.boundary where !room.type.isOutdoor || inside[edge.wall] == nil {
                inside[edge.wall] = room.id
            }
        }
        var owners: [String: Room.ID] = [:]
        for wall in floor.walls {
            owners["wall-\(wall.id)"] = inside[wall.id]
            for opening in wall.openings { owners["opening-\(opening.id)"] = inside[wall.id] }
        }
        let outdoors = Set(floor.rooms.filter(\.type.isOutdoor).map(\.id))
        return parts.map { part in
            var part = part
            let isSide = part.wall != nil && part.id != part.owner
            part.litIn = part.litIn ?? part.room ?? (isSide ? nil : owners[part.owner])
            if let room = part.litIn, outdoors.contains(room) { part.litIn = nil }
            return part
        }
    }

    private static func parts(
        for floor: Floor, _ surfaces: [Room.ID: RoomSurfaces], _ wells: [StairWell], isSplit: Bool
    ) -> [ScenePart] {
        let footprints = WallFootprint.all(in: floor, finished: true)
        let exterior = floor.facades()
        /// The coverings of every side of a wall, and where their patterns start.
        var sides: [Room.Edge: (covering: WallCovering, origin: SIMD3<Double>)] = [:]
        for room in floor.rooms {
            guard let chosen = surfaces[room.id] else { continue }
            // Where another wall joins from behind, a straight side has two walls, but tiles run on.
            for side in floor.sides(of: room, .finished) {
                for edge in side.edges where !chosen.covering(of: edge).isPlain {
                    sides[edge] = (
                        chosen.covering(of: edge),
                        [side.start.x, floor.elevation + room.floorBuildUp, side.start.y]
                    )
                }
            }
        }
        var parts: [ScenePart] = []
        for wall in floor.walls {
            guard let footprint = footprints[wall.id] else { continue }
            let outward = exterior[wall.id].map { wall.normal($0) }
            let (id, role) = ("wall-\(wall.id)", outward == nil ? ScenePart.Role.interiorWall : .exteriorWall)
            var zones: [(zone: WallMesher.Zone, covering: Covering?, origin: SIMD3<Double>)] = []
            for side in [Wall.Side.positive, .negative] {
                let edge = Room.Edge(wall: wall.id, side: side)
                guard let (covering, origin) = sides[edge] ?? (isSplit ? (WallCovering(), .zero) : nil)
                else { continue }
                let split =
                    covering.lower == nil
                    ? 0 : min(max(origin.y - floor.elevation + covering.height, 0), wall.height)
                if split > 0 {
                    zones.append((.init(side: side, heights: 0...split), covering.lower, origin))
                }
                if covering.upper != nil || isSplit, split < wall.height {
                    zones.append((.init(side: side, heights: split...wall.height), covering.upper, origin))
                }
            }
            let (body, covered) = WallMesher.meshes(
                wall, footprint: footprint, elevation: floor.elevation, finished: true,
                zones: zones.map(\.zone))
            parts.append(
                ScenePart(
                    id: id, floor: floor.id, role: role, mesh: body, outward: outward, owner: id,
                    wall: wall.id))
            for (index, (zone, covering, origin)) in zones.enumerated() where !covered[index].isEmpty {
                let right = toTheRight(along: wall.normal(zone.side))
                let edge = Room.Edge(wall: wall.id, side: zone.side)
                parts.append(
                    ScenePart(
                        id: "\(id)-\(index)", floor: floor.id, role: role,
                        mesh: covering.map {
                            covered[index].mapped(
                                for: $0, from: origin, uAxis: [right.x, 0, right.y], vAxis: [0, 1, 0])
                        } ?? covered[index], outward: outward, covering: covering, owner: id, wall: wall.id,
                        litIn: isSplit ? floor.rooms.first { $0.boundary.contains(edge) }?.id : nil))
            }
            for opening in wall.openings {
                parts += fittings(of: opening, in: wall, of: floor, outside: exterior[wall.id])
            }
        }
        let holes = (
            below: wells.filter { $0.above == floor.id }.flatMap(\.holes),
            above: wells.filter { $0.below == floor.id }.flatMap(\.holes)
        )
        for room in floor.rooms {
            let ground = floor.elevation + room.floorBuildUp
            let chosen = surfaces[room.id]
            parts.append(
                level(
                    "floor-\(room.id)", room, floor, role: .floor(room.type), height: ground,
                    covering: chosen?.floor, without: holes.below))
            guard !room.type.isOutdoor else { continue }
            parts.append(
                level(
                    "ceiling-\(room.id)", room, floor, role: .ceiling, height: ground + room.finishedHeight,
                    covering: chosen?.ceiling, without: holes.above))
            if let lowered = chosen?.lowered, let shape = floor.shape(of: lowered, in: room) {
                parts += CeilingMesher.parts(
                    lowered, shape, of: room, in: floor, covering: lowered.covering ?? chosen?.ceiling,
                    without: holes.above)
            }
        }
        for well in wells where well.above == floor.id { parts += WellMesher.parts(well, in: floor) }
        return parts
    }

    private static func fittings(
        of opening: Opening, in wall: Wall, of floor: Floor, outside: Wall.Side?
    ) -> [ScenePart] {
        let id = "opening-\(opening.id)"
        let parts = OpeningMesher.parts(opening, in: wall, of: floor, outside: outside)
        return parts.enumerated().map { index, part in
            let role: ScenePart.Role =
                part.isLeaf
                ? .leaf(part.finish) : part.finish.material == .glass ? .glass : .fitting(part.finish)
            return ScenePart(
                id: index == 0 ? id : "\(id)-\(index)", floor: floor.id, role: role, mesh: part.mesh,
                outward: outside.map { wall.normal($0) }, owner: id)
        }
    }

    /// For whoever looks at a wall that faces them.
    private static func toTheRight(along normal: PlanPoint) -> PlanPoint { [normal.y, -normal.x] }

    /// A floor or a ceiling.
    private static func level(
        _ id: String, _ room: Room, _ floor: Floor, role: ScenePart.Role, height: Double,
        covering: Covering?, without holes: [[PlanPoint]]
    ) -> ScenePart {
        // Centre lines, so floors meet under the doors without gaps.
        let outline = floor.outline(of: room, .centerline)
        var mesh = MeshData()
        mesh.addLevel(
            outline, PlanGeometry.triangulate(outline), height: height, isCeiling: role == .ceiling,
            without: holes)
        if let covering { mesh = laid(mesh, covering, in: room, of: floor, at: height) }
        return ScenePart(
            id: id, floor: floor.id, role: role, mesh: mesh, outward: nil, covering: covering, owner: id,
            room: room.id)
    }

    /// Lays the pattern of a level along the longest wall, starting in a corner.
    static func laid(
        _ mesh: MeshData, _ covering: Covering, in room: Room, of floor: Floor, at height: Double
    ) -> MeshData {
        let inside = floor.outline(of: room, .finished)
        let sides = zip(inside, inside.dropFirst() + inside.prefix(1)).map { $1 - $0 }
        var along = (sides.max { $0.length < $1.length } ?? [1, 0]).normalized
        if along.x < -1e-9 || (abs(along.x) < 1e-9 && along.y < 0) { along = -along }
        let across: PlanPoint = [along.y, -along.x]
        let low: Double = inside.map { $0.dot(along) }.min() ?? 0
        let near: Double = inside.map { $0.dot(across) }.min() ?? 0
        let corner = along * low + across * near
        return mesh.mapped(
            for: covering, from: [corner.x, height, corner.y], uAxis: [along.x, 0, along.y],
            vAxis: [across.x, 0, across.y])
    }

    /// Hides ceilings, and exterior walls that stand between the camera and the rooms.
    /// - Parameter towardCamera: plan direction from the home to the camera.
    public static func isCutAway(_ part: ScenePart, towardCamera: PlanPoint) -> Bool {
        if part.role.isOverhead { return true }
        return isInFront(part, towardCamera: towardCamera)
    }

    private static func isInFront(_ part: ScenePart, towardCamera: PlanPoint) -> Bool {
        guard let outward = part.outward else { return false }
        return outward.dot(towardCamera.normalized) > 0.1
    }

    /// The same for a camera below the home that looks up at the ceilings.
    public static func isCutAwayFromBelow(_ part: ScenePart, towardCamera: PlanPoint) -> Bool {
        if case .floor = part.role { return true }
        return isInFront(part, towardCamera: towardCamera)
    }

    /// The surface of a room along a line of sight.
    /// - Parameter parts: what is visible.
    public static func surface(along ray: Ray, _ parts: [ScenePart], in building: Building) -> RoomSurface? {
        var best: (distance: Double, part: ScenePart, normal: SIMD3<Double>)?
        for part in parts where part.role != .glass {
            if case .shine = part.role { continue }
            guard let hit = PointSnapper.surface(ray, part.mesh), hit.distance < best?.distance ?? .infinity
            else { continue }
            best = (hit.distance, part, hit.normal)
        }
        guard let (_, part, normal) = best, let floor = building.floors.first(where: { $0.id == part.floor })
        else { return nil }
        if let room = part.room { return .init(room: room, place: part.role.isOverhead ? .ceiling : .floor) }
        guard let wall = part.wall.flatMap(floor.wall) else { return nil }
        let facing = wall.normal(.positive).dot([normal.x, normal.z])
        // Not its top, nor the sides of a window.
        guard abs(facing) > 0.7 else { return nil }
        let edge = Room.Edge(wall: wall.id, side: facing > 0 ? .positive : .negative)
        return floor.rooms.first { $0.boundary.contains(edge) }.map { .init(room: $0.id, place: .wall(edge)) }
    }
}

extension MeshData {
    /// A level shape with holes in it.
    mutating func addLevel(
        _ corners: [PlanPoint], _ triangles: [Int], height: Double, isCeiling: Bool,
        without holes: [[PlanPoint]]
    ) {
        let normal: SIMD3<Double> = [0, isCeiling ? -1 : 1, 0]
        let (u, v) = (SIMD3<Double>(1, 0, 0), SIMD3<Double>(0, 0, 1))
        let whole = stride(from: 0, to: triangles.count, by: 3).map { start in
            triangles[start..<start + 3].map { corners[$0] }
        }
        let pieces = holes.reduce(whole) { PlanGeometry.subtract($1, from: $0) }
        guard pieces != whole else {
            return addTriangles(
                corners.map { [$0.x, height, $0.y] }, triangles, normal: normal, uAxis: u, vAxis: v)
        }
        for piece in pieces {
            addPolygon(piece.map { [$0.x, height, $0.y] }, normal: normal, uAxis: u, vAxis: v)
        }
    }

    fileprivate func mapped(
        for covering: Covering, from origin: SIMD3<Double>, uAxis: SIMD3<Double>, vAxis: SIMD3<Double>
    ) -> MeshData {
        mapped(
            from: origin, uAxis: uAxis, vAxis: vAxis, angle: covering.angle * .pi / 180,
            size: CoveringTexture.size(of: covering) ?? [1, 1])
    }
}
