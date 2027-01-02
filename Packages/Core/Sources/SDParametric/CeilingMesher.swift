import Foundation
import SDCore

/// The boards, LED strips and light of a lowered ceiling.
enum CeilingMesher {
    /// How far the strip is behind the edge, and how far its light reaches over the ceiling.
    private static let setback = 0.04
    private static let reach = 0.6

    static func parts(
        _ lowered: LoweredCeiling, _ shape: LoweredShape, of room: Room, in floor: Floor, covering: Covering?
    ) -> [ScenePart] {
        let ground = floor.elevation + room.floorBuildUp
        let (low, high) = (ground + shape.low, ground + shape.high)
        let owner = "ceiling-\(room.id)"
        func part(_ name: String, _ role: ScenePart.Role, _ mesh: MeshData, _ covering: Covering? = nil)
            -> ScenePart
        {
            ScenePart(
                id: "\(owner)-\(name)", floor: floor.id, role: role, mesh: mesh, outward: nil,
                covering: covering, owner: owner, room: room.id)
        }
        let down = SIMD3<Double>(0, -1, 0)
        var boards = MeshData()
        func addLevel(_ corners: [PlanPoint], _ triangles: [Int]) {
            boards.addTriangles(
                corners.map { [$0.x, low, $0.y] }, triangles, normal: down, uAxis: [1, 0, 0],
                vAxis: [0, 0, 1])
        }
        switch shape.form {
        case .panel: addLevel(shape.inner, PlanGeometry.triangulate(shape.inner))
        case .border:
            for (outer, inner) in Self.strips(shape.outline, shape.inner) {
                addLevel([outer.0, outer.1, inner.1, inner.0], [0, 1, 2, 0, 2, 3])
            }
        }
        if let covering { boards = HomeScene.laid(boards, covering, in: room, of: floor, at: low) }
        for step in shape.steps {
            let along = (step.to - step.from).normalized
            var edge = MeshData()
            edge.addPolygon(
                Self.wall(step.from, step.to, low, high - lowered.slot),
                normal: [step.toHigh.x, 0, step.toHigh.y],
                uAxis: [along.x, 0, along.y], vAxis: [0, 1, 0])
            if let covering {
                edge = edge.mapped(
                    from: [step.from.x, low, step.from.y], uAxis: [along.x, 0, along.y], vAxis: [0, 1, 0],
                    angle: covering.angle * .pi / 180, size: CoveringTexture.size(of: covering) ?? [1, 1])
            }
            boards.add(edge)
        }
        let result = [part("low", .ceiling, boards, covering)]
        guard let strip = lowered.strip else { return result }

        // Behind the edge, with closed corners.
        let away = shape.inner.indices.map {
            shape.touches($0) ? 0 : shape.form == .border ? -Self.setback : Self.setback
        }
        let behind = PlanGeometry.inset(shape.inner, by: away) ?? shape.inner
        var glow = MeshData()
        for step in shape.steps {
            let (from, to) = (behind[step.side], behind[(step.side + 1) % behind.count])
            glow.addPolygon(
                Self.wall(from, to, high - lowered.slot, high), normal: [step.toHigh.x, 0, step.toHigh.y],
                uAxis: [1, 0, 0], vAxis: [0, 1, 0])
        }
        return result + [
            part("strip", .strip(strip.tint), glow),
            part("shine", .shine(strip.tint), shine(shape, at: high - 0.004)),
        ]
    }

    /// Light on the high part. The second texture coordinate runs from the edge, where it is brightest,
    /// to where it ends.
    private static func shine(_ shape: LoweredShape, at height: Double) -> MeshData {
        let count = shape.inner.count
        let isLit = (0..<count).map { !shape.touches($0) }
        var far: [PlanPoint]?
        var reach = Self.reach
        switch shape.form {
        case .panel:
            // Outwards, up to the walls.
            let away = shape.outline.indices.map { index -> Double in
                let side = shape.outline[(index + 1) % count] - shape.outline[index]
                return side.normalized.perpendicular.dot(shape.inner[index] - shape.outline[index])
            }
            reach = min(reach, away.min() ?? 0)
            far = PlanGeometry.inset(shape.outline, by: away.map { $0 - reach })
        case .border:
            while far == nil, reach > 0.05 {
                far = PlanGeometry.inset(shape.inner, by: isLit.map { $0 ? reach : 0 })
                if far == nil { reach *= 0.8 }
            }
        }
        var mesh = MeshData()
        guard let far else { return mesh }
        for (index, (near, away)) in strips(shape.inner, far).enumerated() where isLit[index] {
            let end = reach / Self.reach
            mesh.addSmooth(
                zip([near.0, near.1, away.1, away.0], [0, 0, end, end]).map { point, v in
                    (point: [point.x, height, point.y], normal: [0, -1, 0], uv: [0.5, v])
                }, [0, 1, 2, 0, 2, 3])
        }
        return mesh
    }

    /// The space between two polygons with the same number of corners, side by side.
    private static func strips(
        _ outer: [PlanPoint], _ inner: [PlanPoint]
    ) -> [(outer: (PlanPoint, PlanPoint), inner: (PlanPoint, PlanPoint))] {
        outer.indices.map { index in
            let next = (index + 1) % outer.count
            return ((outer[index], outer[next]), (inner[index], inner[next]))
        }
    }

    private static func wall(_ a: PlanPoint, _ b: PlanPoint, _ low: Double, _ high: Double) -> [SIMD3<Double>]
    {
        [[a.x, low, a.y], [b.x, low, b.y], [b.x, high, b.y], [a.x, high, a.y]]
    }
}
