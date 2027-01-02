import Foundation
import SDCore

/// Turns one scan pass into a closed outline of wall faces.
enum RoomOutliner {
    struct Edge: Equatable {
        var start: PlanPoint
        var end: PlanPoint
        /// Nil where the scan saw floor continue without a wall.
        var height: Double?

        var direction: PlanPoint { (end - start).normalized }
        var length: Double { (end - start).length }
        var middle: PlanPoint { (start + end) / 2 }
    }

    /// Floor edges shorter than this without a wall are taken as solid: pillars and niches.
    private static let shortestOpenEdge = 0.6
    /// Nobody fits through less. The scan just didn't see this bit of wall, often in a corner.
    private static let shortestGap = 0.4

    /// Edges in order, with the room on each edge's positive side. Nil when no room can be formed.
    static func outline(of room: ScannedRoom) -> [Edge]? {
        let walls = room.walls.filter { ($0.end - $0.start).length > 0.05 }
        guard !walls.isEmpty else { return nil }
        let shape = [room.floor, chain(walls), box(around: walls)].lazy.compactMap(cleaned).first
        guard let shape else { return nil }
        let roomHeight = ScannedRoom.Wall.medianHeight(walls)

        // Walls are more exact than the floor shape, so each floor edge takes its walls' line.
        struct Line {
            var point: PlanPoint
            var direction: PlanPoint
            var solid: [(range: ClosedRange<Double>, height: Double)]
        }
        let lines: [Line] = shape.indices.map { index in
            let start = shape[index]
            let end = shape[(index + 1) % shape.count]
            let direction = (end - start).normalized
            let length = (end - start).length
            let matches = walls.filter { wall in
                let wallDirection = (wall.end - wall.start).normalized
                let middle = (wall.start + wall.end) / 2
                guard abs(direction.cross(wallDirection)) < 0.17, abs(direction.cross(middle - start)) < 0.2
                else { return false }
                let a = direction.dot(wall.start - start)
                let b = direction.dot(wall.end - start)
                let overlap = min(max(a, b), length) - max(min(a, b), 0)
                return overlap > 0.5 * min(length, (wall.end - wall.start).length)
            }
            guard let longest = matches.max(by: { $0.length < $1.length }) else {
                let isSolid = length < shortestOpenEdge
                return Line(
                    point: start, direction: direction, solid: isSolid ? [(0...length, roomHeight)] : [])
            }
            var wallDirection = (longest.end - longest.start).normalized
            if wallDirection.dot(direction) < 0 { wallDirection = -wallDirection }
            let total = matches.reduce(0) { $0 + $1.length }
            let point = matches.reduce(PlanPoint.zero) { $0 + ($1.start + $1.end) / 2 * ($1.length / total) }
            let solid = matches.map { wall in
                let a = direction.dot(wall.start - start)
                let b = direction.dot(wall.end - start)
                return (range: min(a, b)...max(a, b), height: wall.top - wall.bottom)
            }
            return Line(point: point, direction: wallDirection, solid: solid)
        }

        let corners: [PlanPoint] = shape.indices.map { index in
            let before = lines[(index + shape.count - 1) % shape.count]
            let after = lines[index]
            guard abs(before.direction.cross(after.direction)) > 0.1,
                let corner = PlanGeometry.intersection(
                    before.point, before.direction, after.point, after.direction),
                (corner - shape[index]).length < 0.5
            else { return shape[index] }
            return corner
        }

        var edges: [Edge] = []
        for index in shape.indices {
            let start = corners[index]
            let end = corners[(index + 1) % corners.count]
            let length = (end - start).length
            guard length > 0.01 else { continue }
            let direction = (end - start) / length
            // Positions along the floor edge, measured again from the corrected corner.
            let offset = direction.dot(shape[index] - start)
            func add(_ from: Double, _ to: Double, _ height: Double?) {
                edges.append(
                    Edge(start: start + direction * from, end: start + direction * to, height: height))
            }
            var position = 0.0
            for (range, height) in lines[index].solid.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }
            ) {
                let from = max(range.lowerBound + offset, position)
                let to = min(range.upperBound + offset, length)
                guard to - from > 0.05 else { continue }
                let isGap = from - position > shortestGap
                if isGap { add(position, from, nil) }
                add(isGap ? from : position, to, height)
                position = to
            }
            if position == 0 {
                add(0, length, nil)
            } else if length - position > shortestGap {
                add(position, length, nil)
            } else if position < length {
                edges[edges.count - 1].end = end
            }
        }
        return edges.count > 2 ? edges : nil
    }

    /// One winding, no repeated or needless points. Nil when it isn't a usable room shape.
    private static func cleaned(_ polygon: [PlanPoint]) -> [PlanPoint]? {
        var points: [PlanPoint] = []
        for point in polygon where points.last.map({ ($0 - point).length > 0.02 }) ?? true {
            points.append(point)
        }
        if let first = points.first, let last = points.last, points.count > 1, (first - last).length <= 0.02 {
            points.removeLast()
        }
        // Drop points that bend the outline by less than a centimetre.
        var index = 0
        while points.count > 3, index < points.count {
            let previous = points[(index + points.count - 1) % points.count]
            let next = points[(index + 1) % points.count]
            if PlanGeometry.distance(from: points[index], toSegment: previous, next) < 0.01 {
                points.remove(at: index)
            } else {
                index += 1
            }
        }
        guard points.count > 2, abs(PlanGeometry.signedArea(points)) > 0.5, !crossesItself(points) else {
            return nil
        }
        return PlanGeometry.signedArea(points) > 0 ? points : points.reversed()
    }

    private static func crossesItself(_ points: [PlanPoint]) -> Bool {
        for i in points.indices {
            for j in points.indices where j > i + 1 && !(i == 0 && j == points.count - 1) {
                let (a, b) = (points[i], points[i + 1])
                let (c, d) = (points[j], points[(j + 1) % points.count])
                if (b - a).cross(c - a) * (b - a).cross(d - a) < 0,
                    (d - c).cross(a - c) * (d - c).cross(b - c) < 0
                {
                    return true
                }
            }
        }
        return false
    }

    /// Walks from wall end to nearest wall end. Used when the scan has no floor shape.
    private static func chain(_ walls: [ScannedRoom.Wall]) -> [PlanPoint] {
        var remaining = walls
        let first = remaining.removeFirst()
        var points = [first.start, first.end]
        while !remaining.isEmpty {
            let tail = points[points.count - 1]
            let next = remaining.indices.min {
                distance(tail, remaining[$0]) < distance(tail, remaining[$1])
            }
            guard let next else { break }
            let wall = remaining.remove(at: next)
            let isForward = (wall.start - tail).length <= (wall.end - tail).length
            points += isForward ? [wall.start, wall.end] : [wall.end, wall.start]
        }
        return points
    }

    /// The last resort for a few walls that don't make a shape: a rectangle along the longest one.
    private static func box(around walls: [ScannedRoom.Wall]) -> [PlanPoint] {
        guard let longest = walls.max(by: { $0.length < $1.length }) else { return [] }
        let along = (longest.end - longest.start).normalized
        let across = along.perpendicular
        let points = walls.flatMap { [$0.start, $0.end] }
        let (x, y) = (points.map(along.dot), points.map(across.dot))
        guard let left = x.min(), let right = x.max(), let low = y.min(), let high = y.max(),
            right - left > 0.7, high - low > 0.7
        else { return [] }
        return [[left, low], [right, low], [right, high], [left, high]].map { (corner: PlanPoint) in
            along * corner.x + across * corner.y
        }
    }

    private static func distance(_ point: PlanPoint, _ wall: ScannedRoom.Wall) -> Double {
        min((wall.start - point).length, (wall.end - point).length)
    }
}

extension ScannedRoom.Wall {
    var length: Double { (end - start).length }

    static func medianHeight(_ walls: [Self]) -> Double {
        let heights = walls.map { $0.top - $0.bottom }.sorted()
        return heights.isEmpty ? 2.7 : heights[heights.count / 2]
    }
}
