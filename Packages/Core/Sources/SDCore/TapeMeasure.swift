import Foundation

/// A distance measured by hand with a tape or laser, between the surfaces as they are today.
public struct TapeMeasure: Codable, Sendable, Equatable, Identifiable {
    public enum Target: Codable, Sendable, Hashable {
        /// One side of a room from corner to corner, named by any of its walls.
        case side(Wall.ID, Wall.Side)
        case thickness(Wall.ID)
    }

    public let id: UUID
    public var target: Target
    /// Metres.
    public var distance: Double

    public init(id: UUID = UUID(), target: Target, distance: Double) {
        self.id = id
        self.target = target
        self.distance = distance
    }
}

/// The part of a wall that fitting to measurements may change.
public struct WallPosition: Codable, Sendable, Equatable {
    public var start: PlanPoint
    public var end: PlanPoint
    public var thickness: Double
    public var shift: Double

    public init(_ wall: Wall) {
        start = wall.start
        end = wall.end
        thickness = wall.thickness
        shift = wall.shift
    }
}

/// One straight side of a room, made of one or more walls in a row.
public struct RoomSide: Sendable, Equatable {
    public let room: Room.ID
    public let edges: [Room.Edge]
    /// Corners, walking with the room on the positive side.
    public let start: PlanPoint
    public let end: PlanPoint
    public let direction: PlanPoint

    public var length: Double { direction.dot(end - start) }
    public var inward: PlanPoint { direction.perpendicular }
}

extension Floor {
    /// The sides of a room in order. Empty when a wall is missing.
    public func sides(of room: Room, _ surface: SurfaceState = .raw) -> [RoomSide] {
        let lines = faceLines(of: room, surface)
        guard lines.count > 2 else { return [] }
        func continues(_ index: Int) -> Bool {
            let previous = lines[(index + lines.count - 1) % lines.count]
            return previous.direction.dot(lines[index].direction) > 0
                && abs(previous.direction.cross(lines[index].direction)) < PlanGeometry.straight
        }
        guard let first = lines.indices.first(where: { !continues($0) }) else { return [] }
        var groups: [[Int]] = []
        for step in lines.indices {
            let index = (first + step) % lines.count
            if step > 0, continues(index) {
                groups[groups.count - 1].append(index)
            } else {
                groups.append([index])
            }
        }
        return groups.map { group in
            let (head, tail) = (group[0], group[group.count - 1])
            let before = lines[(head + lines.count - 1) % lines.count]
            let after = lines[(tail + 1) % lines.count]
            let longest = group.max { lines[$0].length < lines[$1].length }!
            return RoomSide(
                room: room.id, edges: group.map { room.boundary[$0] },
                start: lines[head].corner(with: before) ?? lines[head].start,
                end: lines[tail].corner(with: after) ?? lines[tail].end,
                direction: lines[longest].direction)
        }
    }

    public func side(_ wall: Wall.ID, _ side: Wall.Side, _ surface: SurfaceState = .raw) -> RoomSide? {
        let edge = Room.Edge(wall: wall, side: side)
        guard let room = rooms.first(where: { $0.boundary.contains(edge) }) else { return nil }
        return sides(of: room, surface).first { $0.edges.contains(edge) }
    }

    /// What the plan says about a measured distance. Nil when its wall is gone.
    public func distance(of target: TapeMeasure.Target) -> Double? {
        switch target {
        case .side(let wall, let side): self.side(wall, side)?.length
        case .thickness(let wall): self.wall(wall).flatMap { $0.kind == .solid ? $0.thickness : nil }
        }
    }

    public func measurement(ofSide side: RoomSide) -> TapeMeasure? {
        measurements.first {
            guard case .side(let wall, let face) = $0.target else { return false }
            return side.edges.contains(.init(wall: wall, side: face))
        }
    }

    public func measurement(ofThickness wall: Wall.ID) -> TapeMeasure? {
        measurements.first { $0.target == .thickness(wall) }
    }

    /// Adds a measurement, or replaces the one for the same side or wall.
    public mutating func record(_ measurement: TapeMeasure) {
        switch measurement.target {
        case .side(let wall, let face):
            if let side = side(wall, face), let old = self.measurement(ofSide: side) {
                measurements.removeAll { $0.id == old.id }
            }
        case .thickness: measurements.removeAll { $0.target == measurement.target }
        }
        measurements.append(measurement)
    }

    /// A room's walls as surface lines, each walked with the room on its positive side.
    func faceLines(of room: Room, _ surface: SurfaceState) -> [FaceLine] {
        let lines: [FaceLine] = room.boundary.compactMap { edge in
            guard let wall = wall(edge.wall), wall.length > PlanGeometry.tolerance else { return nil }
            let shift: PlanPoint =
                switch surface {
                case .raw: wall.faceShift(edge.side)
                case .finished: wall.faceShift(edge.side, finished: true)
                case .centerline: .zero
                }
            return edge.side == .positive
                ? FaceLine(start: wall.start + shift, end: wall.end + shift)
                : FaceLine(start: wall.end + shift, end: wall.start + shift)
        }
        return lines.count == room.boundary.count ? lines : []
    }
}

struct FaceLine {
    let start: PlanPoint
    let end: PlanPoint
    var direction: PlanPoint { (end - start).normalized }
    var length: Double { (end - start).length }

    func corner(with other: FaceLine) -> PlanPoint? {
        PlanGeometry.intersection(start, direction, other.start, other.direction)
    }
}
