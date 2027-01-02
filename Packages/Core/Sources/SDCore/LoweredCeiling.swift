import Foundation

/// Part of a ceiling that will hang lower than the rest.
public struct LoweredCeiling: Codable, Sendable, Equatable {
    public enum Form: String, Codable, Sendable, CaseIterable {
        /// Along the walls, with the middle left high.
        case border
        /// In the middle, away from the walls.
        case panel
    }

    /// An LED strip that is hidden on top of the edge and lights the high part.
    public enum Strip: String, Codable, Sendable, CaseIterable {
        case warm, neutral

        public var tint: Tint {
            switch self {
            case .warm: Tint(0xFFD9A3)
            case .neutral: Tint(0xFFF1DE)
            }
        }
    }

    public var form: Form
    /// How much lower, in metres.
    public var drop: Double
    /// How wide the border is, or how far the panel stays away from the walls.
    public var width: Double
    /// The walls a border follows. Nil means all of them.
    public var edges: [Room.Edge]?
    public var strip: Strip?
    /// Nil looks like the rest of the ceiling.
    public var covering: Covering?

    public init(
        _ form: Form = .border, drop: Double = 0.15, width: Double = 0.5, edges: [Room.Edge]? = nil,
        strip: Strip? = .warm, covering: Covering? = nil
    ) {
        self.form = form
        self.drop = drop
        self.width = width
        self.edges = edges
        self.strip = strip
        self.covering = covering
    }

    public static let drops = 0.05...1.0
    public static let widths = 0.1...3.0

    /// Between its lower board and the ceiling, where the light comes out.
    public var slot: Double { strip == nil ? 0 : min(0.1, drop / 2) }
}

/// Where a lowered part is in its room.
public struct LoweredShape: Sendable, Equatable {
    public let room: Room.ID
    public let form: LoweredCeiling.Form
    /// Of the border, or of the gap around a panel. Less than asked for where a room is too narrow.
    public let width: Double
    /// Of the room, with the planned layers on.
    public let outline: [PlanPoint]
    /// Where low meets high. Its sides belong to those of the outline, in order.
    public let inner: [PlanPoint]
    /// Lower board and upper ceiling above the finished floor.
    public let low: Double
    public let high: Double

    /// Parts of the edge between low and high: which side, two corners and the direction to the high part.
    public var steps: [(side: Int, from: PlanPoint, to: PlanPoint, toHigh: PlanPoint)] {
        inner.indices.compactMap { index in
            let next = (index + 1) % inner.count
            guard !touches(index), (inner[next] - inner[index]).length > 1e-3 else { return nil }
            let inward = (outline[next] - outline[index]).normalized.perpendicular
            return (index, inner[index], inner[next], form == .border ? inward : -inward)
        }
    }

    /// A border doesn't follow this side of the room.
    public func touches(_ index: Int) -> Bool {
        let inward = (outline[(index + 1) % outline.count] - outline[index]).normalized.perpendicular
        return inward.dot(inner[index] - outline[index]) < 1e-3
    }

    /// Length of the edge, and so of the LED strip.
    public var edgeLength: Double { steps.reduce(0) { $0 + ($1.to - $1.from).length } }

    /// Of the lowered part, from below.
    public var area: Double {
        let middle = abs(PlanGeometry.signedArea(inner))
        return form == .panel ? middle : abs(PlanGeometry.signedArea(outline)) - middle
    }

    public func isLow(at point: PlanPoint) -> Bool {
        let isInMiddle = PlanGeometry.contains(inner, point)
        return form == .panel ? isInMiddle : !isInMiddle && PlanGeometry.contains(outline, point)
    }

    /// Some of a piece of furniture is below the lowered part. Touching its edge doesn't count.
    public func isAbove(_ item: PlacedItem) -> Bool {
        let shares = stride(from: -0.5, through: 0.5, by: 0.1)
        let size = PlanPoint(x: item.size.x, y: item.size.z) - [0.03, 0.03]
        return shares.contains { x in
            shares.contains { y in
                isLow(at: item.position + item.along * (x * size.x) + item.front * (y * size.y))
            }
        }
    }

    public func height(at point: PlanPoint) -> Double { isLow(at: point) ? low : high }
}

extension PlanGeometry {
    /// Moves the sides of a polygon inwards, each by its own distance. Its corners stay in order.
    /// The room is on the positive side of every side. Nil when there isn't enough space.
    public static func inset(_ polygon: [PlanPoint], by distances: [Double]) -> [PlanPoint]? {
        guard polygon.count > 2, distances.count == polygon.count else { return nil }
        let lines = polygon.indices.map { index -> (point: PlanPoint, direction: PlanPoint) in
            let direction = (polygon[(index + 1) % polygon.count] - polygon[index]).normalized
            return (polygon[index] + direction.perpendicular * distances[index], direction)
        }
        var corners: [PlanPoint] = []
        for index in lines.indices {
            let before = lines[(index + lines.count - 1) % lines.count]
            corners.append(
                intersection(
                    before.point, before.direction, lines[index].point, lines[index].direction)
                    ?? lines[index].point)
        }
        // A side that has shrunk to nothing runs backwards.
        for index in corners.indices {
            let side = corners[(index + 1) % corners.count] - corners[index]
            guard side.dot(lines[index].direction) > 1e-3 else { return nil }
        }
        for a in corners.indices {
            for b in corners.indices where b > a + 1 && (b + 1) % corners.count != a {
                let (from, to) = (corners[a], corners[a + 1])
                let (start, end) = (corners[b], corners[(b + 1) % corners.count])
                if (to - from).cross(start - from) * (to - from).cross(end - from) < 0,
                    (end - start).cross(from - start) * (end - start).cross(to - start) < 0
                {
                    return nil
                }
            }
        }
        return corners
    }
}

extension Floor {
    /// The shape of a lowered ceiling. One that is too wide for the room gets as wide as there is space.
    public func shape(of ceiling: LoweredCeiling, in room: Room) -> LoweredShape? {
        let sides = sides(of: room, .finished)
        guard !room.type.isOutdoor, sides.count > 2 else { return nil }
        // A straight side can have walls of different thickness. Boards reach the one that is further
        // away, and their edge runs straight, at its distance from the closer one.
        let steps = sides.map { side -> (far: Double, near: Double) in
            let faces = side.edges.compactMap { edge -> Double? in
                guard let wall = wall(edge.wall) else { return nil }
                return side.inward.dot(wall.start + wall.faceShift(edge.side, finished: true) - side.start)
            }
            return (faces.min() ?? 0, faces.max() ?? 0)
        }
        let outline = sides.indices.map { index -> PlanPoint in
            let (side, last) = (sides[index], (index + sides.count - 1) % sides.count)
            let (start, before) = (side.start + side.inward * steps[index].far, sides[last])
            return PlanGeometry.intersection(
                before.start + before.inward * steps[last].far, before.direction, start, side.direction)
                ?? start
        }
        let isFollowed = sides.map { side in
            guard ceiling.form == .border, let edges = ceiling.edges else { return true }
            return side.edges.contains { edges.contains($0) }
        }
        guard isFollowed.contains(true) else { return nil }
        func inner(_ width: Double) -> [PlanPoint]? {
            PlanGeometry.inset(
                outline, by: zip(isFollowed, steps).map { $0 ? width + $1.near - $1.far : 0 })
        }
        var width = ceiling.width
        var found = inner(width)
        if found == nil {
            var (fits, tooWide) = (0.0, ceiling.width)
            while tooWide - fits > 0.005 {
                let middle = (fits + tooWide) / 2
                if let shape = inner(middle) {
                    (fits, width, found) = (middle, middle, shape)
                } else {
                    tooWide = middle
                }
            }
        }
        guard let found else { return nil }
        let high = room.finishedHeight
        return LoweredShape(
            room: room.id, form: ceiling.form, width: width, outline: outline, inner: found,
            low: max(high - ceiling.drop, 0.5), high: high)
    }

    /// Those of all rooms.
    public func loweredShapes(_ surfaces: [RoomSurfaces]) -> [LoweredShape] {
        rooms.compactMap { room in
            surfaces.first { $0.id == room.id }?.lowered.flatMap { shape(of: $0, in: room) }
        }
    }
}
