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
}

/// The home as it will be, with plaster, tiles and screed on.
public enum HomeScene {
    public static func parts(for building: Building) -> [ScenePart] { building.floors.flatMap(parts) }

    private static func parts(for floor: Floor) -> [ScenePart] {
        let footprints = WallFootprint.all(in: floor, finished: true)
        let exterior = floor.facades()
        var parts: [ScenePart] = []
        for wall in floor.walls {
            guard let footprint = footprints[wall.id] else { continue }
            let outward = exterior[wall.id].map { wall.normal($0) }
            parts.append(
                ScenePart(
                    id: "wall-\(wall.id)", floor: floor.id,
                    role: outward == nil ? .interiorWall : .exteriorWall,
                    mesh: WallMesher.mesh(
                        wall, footprint: footprint, elevation: floor.elevation, finished: true),
                    outward: outward))
            for opening in wall.openings where opening.kind != .passage {
                let isDoor = opening.kind == .door
                parts.append(
                    ScenePart(
                        id: "opening-\(opening.id)", floor: floor.id, role: isDoor ? .door : .glass,
                        mesh: WallMesher.panel(
                            opening, in: wall, thickness: isDoor ? 0.04 : 0.02, elevation: floor.elevation),
                        outward: outward))
            }
        }
        for room in floor.rooms {
            // Centre lines, so floors meet under the doors without gaps.
            let outline = floor.outline(of: room, .centerline)
            let ground = floor.elevation + room.floorBuildUp
            var mesh = MeshData()
            mesh.addTriangles(
                outline.map { [$0.x, ground, $0.y] }, PlanGeometry.triangulate(outline),
                normal: [0, 1, 0], uAxis: [1, 0, 0], vAxis: [0, 0, 1])
            parts.append(
                ScenePart(
                    id: "floor-\(room.id)", floor: floor.id, role: .floor(room.type), mesh: mesh,
                    outward: nil))
            guard !room.type.isOutdoor else { continue }
            let height = ground + room.finishedHeight
            var ceiling = MeshData()
            ceiling.addTriangles(
                outline.map { [$0.x, height, $0.y] }, PlanGeometry.triangulate(outline),
                normal: [0, -1, 0], uAxis: [1, 0, 0], vAxis: [0, 0, 1])
            parts.append(
                ScenePart(
                    id: "ceiling-\(room.id)", floor: floor.id, role: .ceiling, mesh: ceiling, outward: nil))
        }
        return parts
    }

    /// Hides ceilings, and exterior walls that stand between the camera and the rooms.
    /// - Parameter towardCamera: plan direction from the home to the camera.
    public static func isCutAway(_ part: ScenePart, towardCamera: PlanPoint) -> Bool {
        if part.role == .ceiling { return true }
        guard let outward = part.outward else { return false }
        return outward.dot(towardCamera.normalized) > 0.1
    }
}
