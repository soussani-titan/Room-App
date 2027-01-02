import SDCatalog
import SDCore
import SDPlan2D

/// Everything a home needs to have installed, room by room, with the sizes to find each place.
public struct ConnectionList: Sendable {
    /// How far something is from a wall of its room.
    public struct Distance: Sendable, Equatable {
        /// As on the wall views.
        public let wall: String
        public let length: Double
    }

    public struct Entry: Sendable, Equatable, Identifiable {
        public let number: Int
        public let item: PlacedItem
        public let kind: Connection
        public let room: Room.ID?
        /// The wall it is on. Nil on floors and ceilings.
        public let wall: String?
        /// From the left corner of its wall, seen from the room, and from the right one.
        public let fromLeft: Double?
        public let fromRight: Double?
        /// From left to right along its wall.
        let direction: PlanPoint?
        /// On floors and ceilings: from the closest wall, and from the closest one across to it.
        public let distances: [Distance]
        public var id: PlacedItem.ID { item.id }

        /// The same one with its middle this far from the left corner.
        public func moved(fromLeft length: Double) -> PlacedItem {
            guard let fromLeft, let fromRight, let direction else { return item }
            var item = item
            let half = min(item.size.x, fromLeft + fromRight) / 2
            item.position += direction * (min(max(length, half), fromLeft + fromRight - half) - fromLeft)
            return item
        }

        public func moved(fromRight length: Double) -> PlacedItem {
            guard let fromLeft, let fromRight else { return item }
            return moved(fromLeft: fromLeft + fromRight - length)
        }
    }

    /// In the order of the rooms, walls and places along them. Numbered through each floor.
    public let entries: [Entry]

    public init(_ building: Building, _ items: [PlacedItem]) {
        entries = building.floors.flatMap { Self.entries(on: $0, items) }
    }

    /// Of the connections on one floor.
    public func numbers(on floor: Floor.ID) -> [PlacedItem.ID: Int] {
        Dictionary(
            entries.filter { $0.item.floor == floor }.map { ($0.id, $0.number) },
            uniquingKeysWith: { first, _ in first })
    }

    private static func entries(on floor: Floor, _ items: [PlacedItem]) -> [Entry] {
        let own = items.connections.filter { $0.floor == floor.id && !$0.isHidden }
        guard !own.isEmpty else { return [] }
        let places = own.map { floor.room(at: $0.position)?.id }
        var entries: [Entry] = []
        for room in floor.rooms {
            let here = zip(own, places).filter { $0.1 == room.id }.map(\.0)
            let sides = floor.lettered(room, .finished)
            for (letter, side) in sides {
                for item in here.on(side) where !entries.contains(where: { $0.id == item.id }) {
                    let along = side.direction.dot(item.position - side.start)
                    entries.append(
                        entry(
                            entries.count + 1, item, room.id, wall: letter, left: along,
                            right: side.length - along, direction: side.direction))
                }
            }
            for item in here where !entries.contains(where: { $0.id == item.id }) {
                entries.append(
                    entry(entries.count + 1, item, room.id, away: distances(from: item.position, sides)))
            }
        }
        for item in own where !entries.contains(where: { $0.id == item.id }) {
            entries.append(entry(entries.count + 1, item, nil))
        }
        return entries
    }

    private static func entry(
        _ number: Int, _ item: PlacedItem, _ room: Room.ID?, wall: String? = nil, left: Double? = nil,
        right: Double? = nil, direction: PlanPoint? = nil, away: [Distance] = []
    ) -> Entry {
        Entry(
            number: number, item: item, kind: item.connection ?? .socket, room: room, wall: wall,
            fromLeft: left, fromRight: right, direction: direction, distances: away)
    }

    /// From the closest wall, and the closest of those at an angle to it.
    private static func distances(
        from point: PlanPoint, _ sides: [(letter: String, side: RoomSide)]
    ) -> [Distance] {
        let near = sides.compactMap { letter, side -> (letter: String, side: RoomSide, away: Double)? in
            let along = side.direction.dot(point - side.start)
            let away = side.inward.dot(point - side.start)
            return away > 0 && along >= 0 && along <= side.length ? (letter, side, away) : nil
        }.sorted { $0.away < $1.away }
        guard let first = near.first else { return [] }
        let second = near.first { abs($0.side.direction.cross(first.side.direction)) > 0.5 }
        return [first, second].compactMap { $0 }.map { Distance(wall: $0.letter, length: $0.away) }
    }
}

extension Floor {
    /// The sides of a room that have a wall, with the letters they have on drawings.
    public func lettered(_ room: Room, _ surface: SurfaceState) -> [(letter: String, side: RoomSide)] {
        let sides = sides(of: room, surface).filter { side in
            side.edges.contains { wall($0.wall)?.kind == .solid }
        }
        return sides.enumerated().map { index, side in
            let letter = String(UnicodeScalar(UInt8(65 + index % 26)))
            return (index < 26 ? letter : "\(letter)\(index / 26 + 1)", side)
        }
    }
}
