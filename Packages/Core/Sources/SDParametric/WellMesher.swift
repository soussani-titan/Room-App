import Foundation
import SDCatalog
import SDCore

/// What surrounds an opening for stairs: the edge of the floor, and a railing where no wall is.
public enum WellMesher {
    /// How the names of its parts start.
    public static let prefix = "well-"
    /// Closer to a wall, nobody can fall.
    private static let gap = 0.25

    static func parts(_ well: StairWell, in floor: Floor) -> [ScenePart] {
        let id = prefix + well.item.id.uuidString
        let room = floor.room(at: well.exit + well.exitDirection * 0.3)?.id
        func part(_ id: String, _ finish: Finish, _ mesh: MeshData) -> ScenePart {
            ScenePart(
                id: id, floor: floor.id, role: .fitting(finish), mesh: mesh, outward: nil,
                owner: prefix + well.item.id.uuidString,
                room: nil, litIn: room)
        }
        var rim = MeshData()
        for edge in well.edges {
            let along = (edge.to - edge.from).normalized
            rim.addPolygon(
                [
                    [edge.from.x, well.ceiling, edge.from.y], [edge.to.x, well.ceiling, edge.to.y],
                    [edge.to.x, well.top, edge.to.y], [edge.from.x, well.top, edge.from.y],
                ], normal: [edge.inward.x, 0, edge.inward.y], uAxis: [along.x, 0, along.y], vAxis: [0, 1, 0])
        }
        let parts = [part(id, Finish(.lacquer, 0xF1F0EC), rim)]
        guard well.item.stairs?.railing != Stairs.Railing.none else { return parts }
        var shaper = Shaper()
        for run in open(well.edges.filter { !$0.isExit }, floor) { shaper.fence(run, height: well.top) }
        guard let rail = shaper.meshes.first?.mesh else { return parts }
        return parts + [part(id + "-rail", well.item.finish(.metal), rail)]
    }

    /// Stretches of edge that someone could fall over, a little beside the opening.
    private static func open(_ edges: [StairWell.Edge], _ floor: Floor) -> [[PlanPoint]] {
        edges.flatMap { edge -> [[PlanPoint]] in
            let way = edge.to - edge.from
            let count = max(Int((way.length / 0.05).rounded()), 1)
            func point(_ place: Double) -> PlanPoint { edge.from + way * (place / Double(count)) }
            var runs: [Range<Int>] = []
            for index in 0..<count where !isAtWall(point(Double(index) + 0.5), floor) {
                if let last = runs.last, last.upperBound == index {
                    runs[runs.count - 1] = last.lowerBound..<index + 1
                } else {
                    runs.append(index..<index + 1)
                }
            }
            let aside = edge.inward * -0.04
            return runs.compactMap { run -> [PlanPoint]? in
                let (from, to) = (point(Double(run.lowerBound)), point(Double(run.upperBound)))
                return (to - from).length > 0.2 ? [from + aside, to + aside] : nil
            }
        }
    }

    private static func isAtWall(_ point: PlanPoint, _ floor: Floor) -> Bool {
        floor.walls.contains { wall in
            guard wall.kind == .solid else { return false }
            let distance = PlanGeometry.distance(from: point, toSegment: wall.start, wall.end)
            return distance < wall.thickness / 2 + gap
        }
    }
}
