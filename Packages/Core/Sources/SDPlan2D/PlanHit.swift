import SDCore

/// What is under a finger on the plan.
public enum PlanHit: Sendable, Hashable {
    case opening(Opening.ID)
    case wall(Wall.ID)
    case room(Room.ID)

    /// - Parameter reach: how far off a finger may be, in metres.
    public static func find(at point: PlanPoint, in floor: Floor, reach: Double) -> PlanHit? {
        var best: (hit: PlanHit, distance: Double)?
        func consider(_ hit: PlanHit, _ distance: Double) {
            if distance <= reach, distance < best?.distance ?? .infinity { best = (hit, distance) }
        }
        for wall in floor.walls {
            let middle = wall.normal(.positive) * wall.shift
            func away(from: Double, to: Double) -> Double {
                let distance = PlanGeometry.distance(
                    from: point, toSegment: wall.start + middle + wall.direction * from,
                    wall.start + middle + wall.direction * to)
                return max(distance - wall.thickness / 2, 0)
            }
            // Openings are inside walls, so they win a tie.
            for opening in wall.openings {
                consider(
                    .opening(opening.id),
                    away(from: opening.range.lowerBound, to: opening.range.upperBound) - 1e-3)
            }
            consider(.wall(wall.id), away(from: 0, to: wall.length))
        }
        if let best { return best.hit }
        return floor.rooms.first { PlanGeometry.contains(floor.outline(of: $0, .centerline), point) }
            .map { .room($0.id) }
    }
}

/// Finds the exact point someone means when they tap near a corner or a wall.
public struct PlanSnapper: Sendable {
    public enum Kind: Sendable, Equatable { case corner, surface, free }

    private let corners: [PlanPoint]
    private let segments: [(PlanPoint, PlanPoint)]

    public init(_ floor: Floor, _ surface: SurfaceState) {
        var corners: [PlanPoint] = []
        var segments: [(PlanPoint, PlanPoint)] = []
        for room in floor.rooms {
            let outline = floor.outline(of: room, surface)
            corners += outline
            for index in outline.indices {
                segments.append((outline[index], outline[(index + 1) % outline.count]))
            }
        }
        let inside = segments
        /// Where a wall behind it is attached, a surface runs on without a visible corner.
        func isVisible(_ corner: PlanPoint) -> Bool {
            !inside.contains { a, b in
                PlanGeometry.distance(from: corner, toSegment: a, b) < 1e-3 && (corner - a).length > 1e-3
                    && (corner - b).length > 1e-3
            }
        }
        // Outside corners and the edges of doors and windows.
        for (id, footprint) in WallFootprint.all(in: floor, finished: surface == .finished) {
            guard let wall = floor.wall(id) else { continue }
            for side in Wall.Side.allCases {
                let (a, b) =
                    side == .positive
                    ? (footprint.start.positive, footprint.end.positive)
                    : (footprint.start.negative, footprint.end.negative)
                corners += [a, b].filter(isVisible)
                segments.append((a, b))
                let shift = wall.faceShift(side, finished: surface == .finished)
                for opening in wall.openings {
                    for end in [opening.range.lowerBound, opening.range.upperBound] {
                        corners.append(wall.start + wall.direction * end + shift)
                    }
                }
            }
        }
        self.corners = corners
        self.segments = segments
    }

    /// - Parameter origin: the other end of the line. The result then prefers the point straight across.
    public func snap(_ point: PlanPoint, from origin: PlanPoint? = nil, reach: Double) -> (
        point: PlanPoint, kind: Kind
    ) {
        var best: (point: PlanPoint, distance: Double)?
        var nearest = reach
        for (a, b) in segments where (b - a).length > PlanGeometry.tolerance {
            let direction = (b - a).normalized
            func onSegment(_ p: PlanPoint) -> PlanPoint {
                a + direction * min(max(direction.dot(p - a), 0), (b - a).length)
            }
            var candidate = onSegment(point)
            nearest = min(nearest, (candidate - point).length)
            if let origin {
                let across = onSegment(origin)
                if (across - point).length < reach { candidate = across }
            }
            let distance = (candidate - point).length
            if distance < reach, distance < best?.distance ?? .infinity { best = (candidate, distance) }
        }
        // A corner wins from a little further away, because people rarely aim next to one.
        if let corner = corners.min(by: { ($0 - point).length < ($1 - point).length }),
            (corner - point).length < min(reach, nearest + reach / 2)
        {
            return (corner, .corner)
        }
        return best.map { ($0.point, .surface) } ?? (point, .free)
    }
}
