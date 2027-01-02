import Foundation
import SDCore

/// One drawable piece of the home. Renderers redraw only the parts that changed.
public struct ScenePart: Sendable, Equatable, Identifiable {
    public enum Role: Sendable, Equatable {
        case exteriorWall, interiorWall, door, glass
        case floor(RoomType)
        /// Only for views from inside.
        case ceiling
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
}

/// The home as it will be, with plaster, tiles and screed on.
public enum HomeScene {
    public static func parts(for building: Building, surfaces: [RoomSurfaces] = []) -> [ScenePart] {
        let surfaces = Dictionary(surfaces.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        return building.floors.flatMap { parts(for: $0, surfaces) }
    }

    private static func parts(for floor: Floor, _ surfaces: [Room.ID: RoomSurfaces]) -> [ScenePart] {
        let footprints = WallFootprint.all(in: floor, finished: true)
        let exterior = floor.facades()
        /// The coverings of every side of a wall, and where their patterns start.
        var sides: [Room.Edge: (covering: WallCovering, origin: SIMD3<Double>)] = [:]
        for room in floor.rooms {
            guard let chosen = surfaces[room.id] else { continue }
            let corners = patternCorners(of: room, floor, footprints)
            for edge in room.boundary where !chosen.covering(of: edge).isPlain {
                guard let corner = corners[edge] else { continue }
                sides[edge] = (
                    chosen.covering(of: edge), [corner.x, floor.elevation + room.floorBuildUp, corner.y]
                )
            }
        }
        var parts: [ScenePart] = []
        for wall in floor.walls {
            guard let footprint = footprints[wall.id] else { continue }
            let outward = exterior[wall.id].map { wall.normal($0) }
            let (id, role) = ("wall-\(wall.id)", outward == nil ? ScenePart.Role.interiorWall : .exteriorWall)
            var zones: [(zone: WallMesher.Zone, covering: Covering, origin: SIMD3<Double>)] = []
            for side in [Wall.Side.positive, .negative] {
                guard let (covering, origin) = sides[.init(wall: wall.id, side: side)] else { continue }
                let split =
                    covering.lower == nil
                    ? 0 : min(max(origin.y - floor.elevation + covering.height, 0), wall.height)
                if let lower = covering.lower, split > 0 {
                    zones.append((.init(side: side, heights: 0...split), lower, origin))
                }
                if let upper = covering.upper, split < wall.height {
                    zones.append((.init(side: side, heights: split...wall.height), upper, origin))
                }
            }
            let (body, covered) = WallMesher.meshes(
                wall, footprint: footprint, elevation: floor.elevation, finished: true,
                zones: zones.map(\.zone))
            parts.append(
                ScenePart(id: id, floor: floor.id, role: role, mesh: body, outward: outward, owner: id))
            for (index, (zone, covering, origin)) in zones.enumerated() where !covered[index].isEmpty {
                let right = toTheRight(along: wall.normal(zone.side))
                parts.append(
                    ScenePart(
                        id: "\(id)-\(index)", floor: floor.id, role: role,
                        mesh: covered[index].mapped(
                            for: covering, from: origin,
                            uAxis: [right.x, 0, right.y], vAxis: [0, 1, 0]), outward: outward,
                        covering: covering, owner: id))
            }
            for opening in wall.openings where opening.kind != .passage {
                let isDoor = opening.kind == .door
                let id = "opening-\(opening.id)"
                parts.append(
                    ScenePart(
                        id: id, floor: floor.id, role: isDoor ? .door : .glass,
                        mesh: WallMesher.panel(
                            opening, in: wall, thickness: isDoor ? 0.04 : 0.02, elevation: floor.elevation),
                        outward: outward, owner: id))
            }
        }
        for room in floor.rooms {
            let ground = floor.elevation + room.floorBuildUp
            let chosen = surfaces[room.id]
            parts.append(
                level(
                    "floor-\(room.id)", room, floor, role: .floor(room.type), height: ground,
                    covering: chosen?.floor))
            guard !room.type.isOutdoor else { continue }
            parts.append(
                level(
                    "ceiling-\(room.id)", room, floor, role: .ceiling, height: ground + room.finishedHeight,
                    covering: chosen?.ceiling))
        }
        return parts
    }

    /// For whoever looks at a wall that faces them.
    private static func toTheRight(along normal: PlanPoint) -> PlanPoint { [normal.y, -normal.x] }

    /// The left end of every wall face. Where another wall joins from behind, a straight wall is made of
    /// two, but tiles run on across both.
    private static func patternCorners(
        of room: Room, _ floor: Floor, _ footprints: [Wall.ID: WallFootprint]
    ) -> [Room.Edge: PlanPoint] {
        struct Face {
            let edges: [Room.Edge]
            let normal: PlanPoint
            let left: PlanPoint

            func continues(_ other: Face) -> Bool {
                normal.dot(other.normal) > 0.99999 && abs((left - other.left).dot(normal)) < 0.002
            }
            func joined(_ other: Face) -> Face {
                let right = HomeScene.toTheRight(along: normal)
                return Face(
                    edges: edges + other.edges, normal: normal,
                    left: left.dot(right) < other.left.dot(right) ? left : other.left)
            }
        }
        var faces: [Face] = []
        for edge in room.boundary {
            guard let wall = floor.wall(edge.wall), let footprint = footprints[edge.wall] else { continue }
            let normal = wall.normal(edge.side)
            let right = toTheRight(along: normal)
            let ends =
                edge.side == .positive
                ? [footprint.start.positive, footprint.end.positive]
                : [footprint.start.negative, footprint.end.negative]
            let face = Face(
                edges: [edge], normal: normal,
                left: ends[0].dot(right) < ends[1].dot(right) ? ends[0] : ends[1])
            if let last = faces.last, last.continues(face) {
                faces[faces.count - 1] = last.joined(face)
            } else {
                faces.append(face)
            }
        }
        // The boundary is a circle.
        if faces.count > 1, let last = faces.last, last.continues(faces[0]) {
            faces[0] = faces[0].joined(last)
            faces.removeLast()
        }
        return faces.reduce(into: [:]) { corners, face in
            for edge in face.edges { corners[edge] = face.left }
        }
    }

    /// A floor or a ceiling.
    private static func level(
        _ id: String, _ room: Room, _ floor: Floor, role: ScenePart.Role, height: Double, covering: Covering?
    ) -> ScenePart {
        // Centre lines, so floors meet under the doors without gaps.
        let outline = floor.outline(of: room, .centerline)
        var mesh = MeshData()
        mesh.addTriangles(
            outline.map { [$0.x, height, $0.y] }, PlanGeometry.triangulate(outline),
            normal: [0, role == .ceiling ? -1 : 1, 0], uAxis: [1, 0, 0], vAxis: [0, 0, 1])
        if let covering {
            // Along the longest wall, starting in a corner.
            let inside = floor.outline(of: room, .finished)
            let sides = zip(inside, inside.dropFirst() + inside.prefix(1)).map { $1 - $0 }
            var along = (sides.max { $0.length < $1.length } ?? [1, 0]).normalized
            if along.x < -1e-9 || (abs(along.x) < 1e-9 && along.y < 0) { along = -along }
            let across: PlanPoint = [along.y, -along.x]
            let corner =
                along * (inside.map { $0.dot(along) }.min() ?? 0)
                + across * (inside.map { $0.dot(across) }.min() ?? 0)
            mesh = mesh.mapped(
                for: covering, from: [corner.x, height, corner.y], uAxis: [along.x, 0, along.y],
                vAxis: [across.x, 0, across.y])
        }
        return ScenePart(
            id: id, floor: floor.id, role: role, mesh: mesh, outward: nil, covering: covering, owner: id)
    }

    /// Hides ceilings, and exterior walls that stand between the camera and the rooms.
    /// - Parameter towardCamera: plan direction from the home to the camera.
    public static func isCutAway(_ part: ScenePart, towardCamera: PlanPoint) -> Bool {
        if part.role == .ceiling { return true }
        guard let outward = part.outward else { return false }
        return outward.dot(towardCamera.normalized) > 0.1
    }
}

extension MeshData {
    fileprivate func mapped(
        for covering: Covering, from origin: SIMD3<Double>, uAxis: SIMD3<Double>, vAxis: SIMD3<Double>
    ) -> MeshData {
        mapped(
            from: origin, uAxis: uAxis, vAxis: vAxis, angle: covering.angle * .pi / 180,
            size: CoveringTexture.size(of: covering) ?? [1, 1])
    }
}
