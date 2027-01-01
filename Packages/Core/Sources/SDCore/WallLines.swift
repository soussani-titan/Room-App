import Foundation

/// Walls grouped into straight lines, and the points where they meet.
///
/// Moving a wall means moving its whole line: the walls that touch it grow or shrink, and no
/// corner can come apart.
public struct WallLines: Sendable {
    public struct Node: Sendable {
        public var point: PlanPoint
        public var lines: Set<Int> = []
    }

    /// The line of each wall, by position in `floor.walls`.
    public let line: [Int]
    public let count: Int
    /// Unit direction of each line.
    public let directions: [PlanPoint]
    public private(set) var nodes: [Node] = []
    /// Start and end node of each wall.
    public let ends: [(start: Int, end: Int)]

    public init(_ floor: Floor) {
        var nodes: [Node] = []
        func node(at point: PlanPoint) -> Int {
            if let index = nodes.firstIndex(where: { ($0.point - point).length < 1e-3 }) { return index }
            nodes.append(Node(point: point))
            return nodes.count - 1
        }
        let ends = floor.walls.map { (start: node(at: $0.start), end: node(at: $0.end)) }

        var parent = Array(floor.walls.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index { index = parent[index] }
            return index
        }
        for a in floor.walls.indices {
            for b in floor.walls.indices where b > a {
                let touches =
                    ends[a].start == ends[b].start || ends[a].start == ends[b].end
                    || ends[a].end == ends[b].start || ends[a].end == ends[b].end
                let cross = floor.walls[a].direction.cross(floor.walls[b].direction)
                if touches, abs(cross) < PlanGeometry.straight { parent[root(b)] = root(a) }
            }
        }
        var numbers: [Int: Int] = [:]
        let line = floor.walls.indices.map { index -> Int in
            let root = root(index)
            if let number = numbers[root] { return number }
            numbers[root] = numbers.count
            return numbers.count - 1
        }
        directions = (0..<numbers.count).map { number in
            let walls = floor.walls.indices.filter { line[$0] == number }.map { floor.walls[$0] }
            let longest = walls.max { $0.length < $1.length }!.direction
            return walls.reduce(PlanPoint.zero) { sum, wall in
                sum + wall.direction * (wall.length * (wall.direction.dot(longest) < 0 ? -1 : 1))
            }.normalized
        }
        for (index, wall) in ends.enumerated() {
            nodes[wall.start].lines.insert(line[index])
            nodes[wall.end].lines.insert(line[index])
        }
        self.line = line
        self.ends = ends
        self.nodes = nodes
        count = numbers.count
    }

    /// Where each node goes when its lines are replaced.
    /// - Parameter place: a point on the new line and the new line's direction.
    public func moved(_ place: (_ line: Int, _ node: PlanPoint) -> (point: PlanPoint, direction: PlanPoint))
        -> [PlanPoint]
    {
        nodes.map { node in
            // The closest point to all lines. For two lines that is where they cross; for one line
            // the tiny extra weight picks the nearest point on it.
            var (xx, xy, yy, right) = (1e-9, 0.0, 1e-9, PlanPoint.zero)
            for line in node.lines.sorted() {
                let (point, direction) = place(line, node.point)
                let normal = direction.perpendicular
                xx += normal.x * normal.x
                xy += normal.x * normal.y
                yy += normal.y * normal.y
                right += normal * normal.dot(point - node.point)
            }
            let determinant = xx * yy - xy * xy
            return node.point
                + [
                    (yy * right.x - xy * right.y) / determinant, (xx * right.y - xy * right.x) / determinant,
                ]
        }
    }
}

extension Floor {
    public enum OpeningRule: Sendable {
        /// Doors and windows keep their place in the home.
        case stay
        /// They keep their relative place in the wall.
        case stretch
    }

    /// Moves the points where walls meet. `points` follows `lines.nodes`.
    public mutating func moveNodes(_ lines: WallLines, to points: [PlanPoint], openings rule: OpeningRule) {
        for index in walls.indices {
            let old = walls[index]
            walls[index].start = points[lines.ends[index].start]
            walls[index].end = points[lines.ends[index].end]
            let new = walls[index]
            guard new.start != old.start || new.end != old.end, old.length > 0 else { continue }
            for opening in old.openings.indices {
                let center = old.openings[opening].center
                walls[index].openings[opening].center =
                    switch rule {
                    case .stretch: center * new.length / old.length
                    case .stay: new.direction.dot(old.start + old.direction * center - new.start)
                    }
            }
        }
    }
}
