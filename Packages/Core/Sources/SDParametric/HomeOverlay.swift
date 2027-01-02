import Foundation
import SDCore

/// What AR shows besides furniture.
public enum HomeOverlay {
    /// The walls as they stand today. Drawn invisibly, they hide furniture in other rooms.
    public static func bareWalls(of floor: Floor) -> [MeshData] {
        let footprints = WallFootprint.all(in: floor)
        return floor.walls.compactMap { wall in
            footprints[wall.id].map { WallMesher.mesh(wall, footprint: $0, elevation: floor.elevation) }
        }
    }

    /// Flat shapes just above the finished floor, to mark places in 3D. Seen from above only.
    public static func patches(_ shapes: [[PlanPoint]], on floor: Floor) -> MeshData {
        var mesh = MeshData()
        for shape in shapes where shape.count > 2 {
            let height = floor.elevation + (floor.room(at: shape[0])?.floorBuildUp ?? 0) + 0.03
            mesh.addTriangles(
                shape.map { [$0.x, height, $0.y] }, PlanGeometry.triangulate(shape), normal: [0, 1, 0],
                uAxis: [1, 0, 0], vAxis: [0, 0, 1])
        }
        return mesh
    }

    /// A thick slab on top of every room, for shadows. A ceiling alone is too thin: where it meets a
    /// wall, sunlight would get through.
    public static func slabs(of building: Building) -> MeshData {
        var mesh = MeshData()
        for floor in building.floors {
            for room in floor.rooms where !room.type.isOutdoor {
                let low = floor.elevation + room.floorBuildUp + room.finishedHeight + 0.01
                let above = building.floors.map(\.elevation).filter { $0 > floor.elevation + 0.5 }.min()
                let high = min(low + 0.25, (above ?? .infinity) - 0.02)
                guard high - low > 0.02 else { continue }
                let outline = floor.outline(of: room, .centerline)
                for (height, up) in [(low, -1.0), (high, 1)] {
                    mesh.addTriangles(
                        outline.map { [$0.x, height, $0.y] }, PlanGeometry.triangulate(outline),
                        normal: [0, up, 0], uAxis: [1, 0, 0], vAxis: [0, 0, 1])
                }
                for (start, end) in zip(outline, outline.dropFirst() + outline.prefix(1)) {
                    let side = (end - start).normalized
                    mesh.addPolygon(
                        [
                            [start.x, low, start.y], [end.x, low, end.y], [end.x, high, end.y],
                            [start.x, high, start.y],
                        ], normal: [side.y, 0, -side.x], uAxis: [side.x, 0, side.y], vAxis: [0, 1, 0])
                }
            }
        }
        return mesh
    }

    public static func bareFloors(of floor: Floor) -> [MeshData] {
        floor.rooms.map { room in
            let outline = floor.outline(of: room, .centerline)
            var mesh = MeshData()
            mesh.addTriangles(
                outline.map { [$0.x, floor.elevation, $0.y] }, PlanGeometry.triangulate(outline),
                normal: [0, 1, 0], uAxis: [1, 0, 0], vAxis: [0, 0, 1])
            return mesh
        }
    }

    /// What a design puts on walls, floors and ceilings, a little in front of the real ones. LiDAR sees
    /// those only roughly, so colours in the same place would show through in patches.
    public static func colors(_ parts: [ScenePart]) -> [ScenePart] {
        parts.compactMap { part in
            guard part.covering != nil else { return nil }
            let gap: Float =
                switch part.role {
                case .interiorWall, .ceiling: 0.03
                case .floor: 0.01
                default: 0
                }
            guard gap > 0 else { return nil }
            var mesh = part.mesh
            mesh.lift(by: gap)
            return ScenePart(
                id: part.id, floor: part.floor, role: part.role, mesh: mesh, outward: part.outward,
                covering: part.covering, owner: part.owner, wall: part.wall, room: part.room,
                litIn: part.litIn)
        }
    }

    /// Lines along every edge of the bare rooms, to compare with the real ones.
    public static func edges(of floor: Floor, thickness: Double = 0.008) -> MeshData {
        var mesh = MeshData()
        func line(_ a: PlanPoint, _ low: Double, _ b: PlanPoint, _ high: Double) {
            mesh.addBar(
                from: [a.x, floor.elevation + low, a.y], to: [b.x, floor.elevation + high, b.y],
                thickness: thickness)
        }
        for room in floor.rooms {
            let outline = PlanGeometry.removingStraightPoints(floor.outline(of: room))
            for (index, corner) in outline.enumerated() {
                let next = outline[(index + 1) % outline.count]
                line(corner, 0, next, 0)
                guard !room.type.isOutdoor else { continue }
                line(corner, room.ceilingHeight, next, room.ceilingHeight)
                line(corner, 0, corner, room.ceilingHeight)
            }
            for edge in room.boundary {
                guard let wall = floor.wall(edge.wall), wall.kind == .solid else { continue }
                let face = wall.faceShift(edge.side, finished: false)
                for opening in wall.openings {
                    let (from, to) = (opening.range.lowerBound, opening.range.upperBound)
                    let (a, b) = (
                        wall.start + wall.direction * from + face, wall.start + wall.direction * to + face
                    )
                    let (low, high) = (opening.sill, opening.sill + opening.height)
                    line(a, low, a, high)
                    line(b, low, b, high)
                    line(a, high, b, high)
                    if low > 0 { line(a, low, b, low) }
                }
            }
        }
        return mesh
    }

    /// A frame around a surface of a room, to show that it is chosen.
    public static func frame(
        _ place: RoomSurface.Place, of room: Room, in floor: Floor, thickness: Double = 0.025
    ) -> MeshData {
        var mesh = MeshData()
        let sides = floor.sides(of: room, .finished)
        let low = floor.elevation + room.floorBuildUp + thickness / 2
        let high = floor.elevation + room.ceilingHeight - room.ceilingBuildUp - thickness / 2
        func line(_ a: PlanPoint, _ from: Double, _ b: PlanPoint, _ to: Double) {
            mesh.addBar(from: [a.x, from, a.y], to: [b.x, to, b.y], thickness: thickness)
        }
        func wall(_ side: RoomSide, _ heights: [Double]) {
            let inward = side.inward * (thickness / 2)
            let along = side.direction * (thickness / 2)
            let (a, b) = (side.start + inward + along, side.end + inward - along)
            for height in heights { line(a, height, b, height) }
            guard heights.count > 1 else { return }
            line(a, low, a, high)
            line(b, low, b, high)
        }
        switch place {
        case .wall(let edge):
            if let side = sides.first(where: { $0.edges.contains(edge) }) { wall(side, [low, high]) }
        case .floor: for side in sides { wall(side, [low]) }
        case .ceiling: for side in sides { wall(side, [high]) }
        }
        return mesh
    }

    /// A measured line with a dot at each end.
    public static func ruler(from start: SIMD3<Double>, to end: SIMD3<Double>) -> MeshData {
        var mesh = MeshData()
        mesh.addBar(from: start, to: end, thickness: 0.006)
        for point in [start, end] {
            mesh.addBar(from: point - [0, 0.01, 0], to: point + [0, 0.01, 0], thickness: 0.02)
        }
        return mesh
    }
}

extension MeshData {
    /// A square rod between two points.
    mutating func addBar(from start: SIMD3<Double>, to end: SIMD3<Double>, thickness: Double) {
        let way = end - start
        guard length(way) > 1e-6 else { return }
        let along = unit(way)
        let side = unit(cross(along, abs(along.y) > 0.9 ? [1, 0, 0] : [0, 1, 0]))
        let up = cross(side, along)
        let half = thickness / 2
        for (normal, across) in [(side, up), (-side, up), (up, side), (-up, side)] {
            let middle = normal * half
            addPolygon(
                [
                    start + middle - across * half, end + middle - across * half,
                    end + middle + across * half, start + middle + across * half,
                ], normal: normal, uAxis: along, vAxis: across)
        }
        for (point, normal) in [(start, -along), (end, along)] {
            addPolygon(
                [
                    point - side * half - up * half, point + side * half - up * half,
                    point + side * half + up * half, point - side * half + up * half,
                ], normal: normal, uAxis: side, vAxis: up)
        }
    }
}
