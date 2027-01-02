import Foundation

/// Stairs in a building: what they connect, and the opening they need in the floor above.
public struct StairWell: Sendable, Equatable {
    public struct Step: Sendable, Equatable {
        public let corners: [PlanPoint]
        /// Heights in the building.
        public let bottom: Double
        public let top: Double
    }

    /// An edge of the opening.
    public struct Edge: Sendable, Equatable {
        public let from: PlanPoint
        public let to: PlanPoint
        /// Towards the opening.
        public let inward: PlanPoint
        /// One comes up the stairs here.
        public let isExit: Bool
    }

    public let item: PlacedItem
    public let below: Floor.ID
    public let above: Floor.ID
    public let steps: [Step]
    /// Convex parts of the opening. Together they have `edges`.
    public let holes: [[PlanPoint]]
    public let edges: [Edge]
    /// The finished floors, and the ceiling between them.
    public let bottom: Double
    public let ceiling: Double
    public let top: Double
    /// Where one arrives on the upper floor.
    public let exit: PlanPoint
    public let exitDirection: PlanPoint

    /// - Returns: nil when nothing is above.
    public init?(_ item: PlacedItem, in building: Building) {
        guard let stairs = item.stairs, !item.isHidden,
            let floor = building.floors.first(where: { $0.id == item.floor }),
            let upper = building.floor(above: floor.id)
        else { return nil }
        self.item = item
        (below, above) = (floor.id, upper.id)
        let room = floor.room(at: item.position)
        bottom = floor.elevation + (room?.floorBuildUp ?? 0)
        let (middle, direction) = stairs.exit
        (exit, exitDirection) = (item.place(middle), item.turn(direction))
        top =
            upper.elevation
            + (upper.room(at: exit + exitDirection * 0.3)?.floorBuildUp ?? upper.rooms.first?.floorBuildUp
                ?? 0)
        let height = room?.finishedHeight ?? max(top - bottom - 0.3, 0)
        ceiling = bottom + height
        let ground = bottom
        steps = stairs.steps.map {
            Step(
                corners: item.corners($0.area),
                bottom: stairs.isOpen ? ground + $0.top - Stairs.boardThickness : ground,
                top: ground + $0.top)
        }
        let areas = stairs.openings(below: height)
        holes = areas.map(item.corners)
        edges = Self.outline(areas).flatMap { edge in
            Self.split(edge, at: middle, direction, half: stairs.width / 2).map { edge, isExit in
                Edge(
                    from: item.place(edge.from), to: item.place(edge.to), inward: item.turn(edge.inward),
                    isExit: isExit)
            }
        }
    }

    public static func all(in building: Building, _ items: [PlacedItem]) -> [StairWell] {
        items.compactMap { $0.stairs == nil ? nil : StairWell($0, in: building) }
    }

    public func isOpen(at point: PlanPoint) -> Bool {
        holes.contains { PlanGeometry.contains($0, point) }
    }

    // MARK: The outline

    private typealias Line = (from: PlanPoint, to: PlanPoint, inward: PlanPoint)

    /// The edges of rectangles that touch or overlap, without those between them.
    private static func outline(_ areas: [Stairs.Area]) -> [Line] {
        func stops(_ ranges: [ClosedRange<Double>]) -> [Double] {
            ranges.flatMap { [$0.lowerBound, $0.upperBound] }.sorted().reduce(into: []) { stops, next in
                if let last = stops.last, next - last < 1e-6 { return }
                stops.append(next)
            }
        }
        let (xs, zs) = (stops(areas.map(\.x)), stops(areas.map(\.z)))
        guard xs.count > 1, zs.count > 1 else { return [] }
        func isOpen(_ column: Int, _ row: Int) -> Bool {
            guard xs.indices.contains(column), xs.indices.contains(column + 1), zs.indices.contains(row),
                zs.indices.contains(row + 1)
            else { return false }
            let middle = PlanPoint(x: (xs[column] + xs[column + 1]) / 2, y: (zs[row] + zs[row + 1]) / 2)
            return areas.contains { $0.x.contains(middle.x) && $0.z.contains(middle.y) }
        }
        var lines: [Line] = []
        /// Joins what runs on.
        func add(_ from: PlanPoint, _ to: PlanPoint, _ inward: PlanPoint) {
            if let last = lines.last, last.inward == inward, (last.to - from).length < 1e-6 {
                lines[lines.count - 1].to = to
            } else {
                lines.append((from, to, inward))
            }
        }
        for row in zs.indices {
            for column in 0..<xs.count - 1 where isOpen(column, row) != isOpen(column, row - 1) {
                add([xs[column], zs[row]], [xs[column + 1], zs[row]], [0, isOpen(column, row) ? 1 : -1])
            }
        }
        for column in xs.indices {
            for row in 0..<zs.count - 1 where isOpen(column, row) != isOpen(column - 1, row) {
                add([xs[column], zs[row]], [xs[column], zs[row + 1]], [isOpen(column, row) ? 1 : -1, 0])
            }
        }
        return lines
    }

    /// Cuts the way out of an edge.
    private static func split(
        _ line: Line, at middle: PlanPoint, _ direction: PlanPoint, half: Double
    ) -> [(Line, isExit: Bool)] {
        let along = (line.to - line.from).normalized
        guard line.inward.dot(direction) < -0.9, abs((middle - line.from).dot(direction)) < 1e-6 else {
            return [(line, false)]
        }
        let length = (line.to - line.from).length
        let place = along.dot(middle - line.from)
        let (low, high) = (min(max(place - half, 0), length), min(max(place + half, 0), length))
        return [(0, low, false), (low, high, true), (high, length, false)].compactMap { from, to, isExit in
            guard to - from > 1e-6 else { return nil }
            return ((line.from + along * from, line.from + along * to, line.inward), isExit)
        }
    }
}

extension Stairs {
    /// Of a step without anything below it.
    public static let boardThickness = 0.045
}

extension Building {
    /// The next floor up that has rooms.
    public func floor(above id: Floor.ID) -> Floor? {
        guard let floor = floors.first(where: { $0.id == id }) else { return nil }
        return floors.filter { $0.elevation > floor.elevation + 1 && !$0.rooms.isEmpty }
            .min { $0.elevation < $1.elevation }
    }

    /// How far it is up from a room's finished floor to the finished floor above a place in it.
    public func rise(from room: Room, on floor: Floor.ID, at place: PlanPoint) -> Double? {
        guard let lower = floors.first(where: { $0.id == floor }), let upper = self.floor(above: floor) else {
            return nil
        }
        let above = upper.room(at: place) ?? upper.rooms.first
        return upper.elevation + (above?.floorBuildUp ?? 0) - lower.elevation - room.floorBuildUp
    }
}

extension PlanGeometry {
    /// What is left of convex shapes outside another one.
    public static func subtract(_ hole: [PlanPoint], from shapes: [[PlanPoint]]) -> [[PlanPoint]] {
        guard hole.count > 2, let bounds = bounds(hole) else { return shapes }
        let hole = signedArea(hole) < 0 ? hole.reversed() : hole
        return shapes.flatMap { shape -> [[PlanPoint]] in
            guard let own = self.bounds(shape), own.min.x < bounds.max.x, own.min.y < bounds.max.y,
                own.max.x > bounds.min.x, own.max.y > bounds.min.y
            else { return [shape] }
            var (inside, outside) = (shape, [[PlanPoint]]())
            for (a, b) in zip(hole, hole.dropFirst() + hole.prefix(1)) {
                // Inside is to the side of `perpendicular`.
                let normal = (b - a).normalized.perpendicular
                outside.append(clip(inside, from: a, towards: -normal))
                inside = clip(inside, from: a, towards: normal)
                if inside.isEmpty { return [shape] }  // They don't meet after all.
            }
            return outside.filter { $0.count > 2 && abs(signedArea($0)) > 1e-7 }
        }
    }

    /// The part of a convex shape on one side of a line.
    private static func clip(
        _ shape: [PlanPoint], from point: PlanPoint, towards normal: PlanPoint
    ) -> [PlanPoint] {
        var kept: [PlanPoint] = []
        for (a, b) in zip(shape, shape.dropFirst() + shape.prefix(1)) {
            let (from, to) = (normal.dot(a - point), normal.dot(b - point))
            if from >= -1e-9 { kept.append(a) }
            if (from > 1e-9 && to < -1e-9) || (from < -1e-9 && to > 1e-9) {
                kept.append(a + (b - a) * (from / (from - to)))
            }
        }
        return kept.count > 2 && abs(signedArea(kept)) > 1e-9 ? kept : []
    }
}
