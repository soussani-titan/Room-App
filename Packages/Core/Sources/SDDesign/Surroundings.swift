import Foundation
import SDCatalog
import SDCore

/// The walls and furniture around something that is being placed.
///
/// Furniture stands in the finished home, so walls include plaster and tiles still to come.
public struct Surroundings: Sendable {
    /// One side of a room, as a surface to stand against.
    public struct Face: Sendable, Equatable {
        public let room: Room.ID
        public let edge: Room.Edge
        public let start: PlanPoint
        public let direction: PlanPoint
        /// Where along the side there is a wall.
        public let range: ClosedRange<Double>
        /// Doors and windows, and where along the side they are.
        public let holes: [Hole]
        /// Points into the room.
        public var normal: PlanPoint { direction.perpendicular }

        public func distance(to point: PlanPoint) -> Double { normal.dot(point - start) }
        public func place(of point: PlanPoint) -> Double { direction.dot(point - start) }
        public func point(at place: Double) -> PlanPoint { start + direction * place }

        /// Where along this side a sliding door goes when it is open.
        func slide(of door: Hole, in wall: Wall, _ swing: Opening.Swing) -> ClosedRange<Double> {
            let isTowardsStart = (direction.dot(wall.direction) > 0) == swing.hingeAtStart
            let way = isTowardsStart ? -door.opening.width : door.opening.width
            return door.range.lowerBound + way...door.range.upperBound + way
        }

        /// The angle of an item with its back against this wall.
        public var angle: Double { atan2(-normal.x, normal.y) }
    }

    public struct Hole: Sendable, Equatable {
        public let opening: Opening
        public let wall: Wall.ID
        public let range: ClosedRange<Double>
        public var center: Double { (range.lowerBound + range.upperBound) / 2 }
    }

    struct Gap: Sendable, Equatable {
        let from: PlanPoint
        let to: PlanPoint
        var length: Double { (to - from).length }
    }

    public let floor: Floor
    public let faces: [Face]
    /// What stands on this floor and isn't being moved.
    public let items: [PlacedItem]
    /// Sockets, switches and pipes. They never stand in the way of furniture.
    public let connections: [PlacedItem]
    private let outlines: [(room: Room, outline: [PlanPoint])]

    public init(_ floor: Floor, _ items: [PlacedItem], without moving: Set<PlacedItem.ID> = []) {
        self.floor = floor
        let own = items.filter { $0.floor == floor.id && !$0.isHidden && !moving.contains($0.id) }
        self.items = own.furniture
        connections = own.connections
        outlines = floor.rooms.map { ($0, floor.outline(of: $0, .centerline)) }
        faces = floor.rooms.flatMap { room in
            floor.sides(of: room, .finished).compactMap { side in Self.face(side, of: room, in: floor) }
        }
    }

    private static func face(_ side: RoomSide, of room: Room, in floor: Floor) -> Face? {
        let solid = side.edges.filter { floor.wall($0.wall)?.kind == .solid }
        guard let edge = solid.first, side.length > 0.01 else { return nil }
        var (low, high) = (0.0, side.length)
        if solid.count < side.edges.count {
            let ends = solid.compactMap { floor.wall($0.wall) }.flatMap { wall in
                [wall.start, wall.end].map { side.direction.dot($0 - side.start) }
            }
            low = max(low, ends.min() ?? low)
            high = min(high, ends.max() ?? high)
            guard low < high else { return nil }
        }
        let holes = solid.compactMap { floor.wall($0.wall) }.flatMap { wall in
            wall.openings.compactMap { opening -> Hole? in
                let middle = side.direction.dot(wall.start + wall.direction * opening.center - side.start)
                // A long wall can have doors to other rooms.
                guard (low...high).contains(middle) else { return nil }
                return Hole(
                    opening: opening, wall: wall.id,
                    range: middle - opening.width / 2...middle + opening.width / 2)
            }
        }
        return Face(
            room: room.id, edge: edge, start: side.start, direction: side.direction, range: low...high,
            holes: holes)
    }

    public func room(at point: PlanPoint) -> Room? {
        outlines.first { PlanGeometry.contains($0.outline, point) }?.room
    }

    func faces(of room: Room.ID?) -> [Face] { faces.filter { $0.room == room } }

    /// The wall surface closest to a point, looking at the room around it first.
    func nearestFace(to point: PlanPoint, within reach: Double = .infinity) -> Face? {
        func away(_ face: Face) -> Double {
            PlanGeometry.distance(
                from: point, toSegment: face.point(at: face.range.lowerBound),
                face.point(at: face.range.upperBound))
        }
        let own = faces(of: room(at: point)?.id)
        return (own.isEmpty ? faces : own).filter { away($0) <= reach }.min { away($0) < away($1) }
    }

    /// Free space between each side of an item and the walls.
    func gaps(around item: PlacedItem) -> [Gap] {
        let own = faces(of: room(at: item.position)?.id)
        return [item.along, -item.along, item.front, -item.front].compactMap { direction in
            let from = item.position + direction * item.reach(along: direction)
            let hits = own.compactMap { face -> Double? in
                let speed = -face.normal.dot(direction)
                guard speed > 0.1 else { return nil }
                let distance = face.distance(to: from) / speed
                let place = face.place(of: from + direction * distance)
                guard distance > -1e-3, face.range.contains(place) else { return nil }
                return distance
            }
            guard let distance = hits.min(), distance > 0.005 else { return nil }
            return Gap(from: from, to: from + direction * distance)
        }
    }

    /// Floor that doors need to open and people to pass.
    var passages: [PlacedItem] {
        faces.flatMap { face in
            face.holes.filter { $0.opening.kind != .window }.map { hole in
                let depth = hole.opening.kind == .door ? max(hole.opening.width, 0.8) : 0.8
                return PlacedItem(
                    catalogID: "", floor: floor.id,
                    position: face.point(at: hole.center) + face.normal * (depth / 2), angle: face.angle,
                    size: [hole.opening.width, 2, depth])
            }
        }
    }

    // MARK: Heights

    /// The highest surface below a point that something can stand on.
    public func support(at point: PlanPoint) -> PlacedItem? {
        // What is higher than this hangs on the wall or is out of sight.
        items.filter { $0.catalogItem?.carries == true && $0.contains(point) && $0.heights.upperBound <= 1.3 }
            .max { $0.heights.upperBound < $1.heights.upperBound }
    }

    /// Gives an item the height it has at its position.
    public func settled(_ item: PlacedItem) -> PlacedItem {
        var item = item
        let room = room(at: item.position)
        let ceiling = room.map { $0.type.isOutdoor ? .infinity : $0.finishedHeight } ?? .infinity
        switch item.mount {
        case .floor: break
        case .wall: item.elevation = max(min(item.elevation, ceiling - item.size.y), 0)
        case .ceiling: item.elevation = max((ceiling.isFinite ? ceiling : 2.5) - item.size.y, 0)
        case .surface:
            if item.catalogItem?.isBuiltIn != true {
                item.elevation = support(at: item.position)?.heights.upperBound ?? 0
            }
        }
        return item
    }
}

extension [PlacedItem] {
    /// Small things standing on the given items. They move along.
    public func standing(on ids: Set<PlacedItem.ID>) -> Set<PlacedItem.ID> {
        let carriers = filter { ids.contains($0.id) && $0.catalogItem?.carries == true }
        return Set(
            filter { item in
                item.mount == .surface && !ids.contains(item.id)
                    && carriers.contains {
                        $0.floor == item.floor && $0.contains(item.position)
                            && (abs($0.heights.upperBound - item.elevation) < 0.01
                                || item.catalogItem?.isBuiltIn == true)
                    }
            }.map(\.id))
    }
}
