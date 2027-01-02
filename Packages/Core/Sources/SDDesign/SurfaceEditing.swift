import SDCore

/// Which surfaces a change is for.
public enum SurfaceChoice: Sendable, Hashable {
    /// Those without a covering of their own.
    case allWalls
    /// A straight side of the room.
    case wall([Room.Edge])
    case floor, ceiling

    public var isWall: Bool {
        switch self {
        case .allWalls, .wall: true
        case .floor, .ceiling: false
        }
    }
}

extension RoomSurfaces {
    /// - Parameter below: the lower part of a divided wall, or of a ceiling.
    public func covering(_ choice: SurfaceChoice, below: Bool = false) -> Covering? {
        switch choice {
        case .floor: return floor
        case .ceiling: return below ? lowered?.covering ?? ceiling : ceiling
        case .allWalls, .wall:
            let wall = walls(choice)
            return below ? wall.lower : wall.upper
        }
    }

    /// Nil takes the covering away.
    public mutating func cover(_ choice: SurfaceChoice, with covering: Covering?, below: Bool = false) {
        switch choice {
        case .floor: floor = covering
        case .ceiling: if below { lowered?.covering = covering } else { ceiling = covering }
        case .allWalls, .wall:
            change(choice) { if below { $0.lower = covering } else { $0.upper = covering } }
        }
    }

    /// Of the lower part. Nil when the wall isn't divided.
    public func dividedHeight(_ choice: SurfaceChoice) -> Double? {
        guard choice.isWall else { return nil }
        let wall = walls(choice)
        return wall.lower == nil ? nil : wall.height
    }

    /// - Parameter height: nil gives the whole wall one covering again.
    public mutating func divide(_ choice: SurfaceChoice, at height: Double?) {
        guard choice.isWall else { return }
        change(choice) { wall in
            if let height {
                wall.height = height
                wall.lower = wall.lower ?? wall.upper ?? Covering(.paint, 0xFAFAF7)
            } else {
                wall.lower = nil
            }
        }
    }

    public func hasOwnCovering(_ choice: SurfaceChoice) -> Bool {
        guard case .wall(let edges) = choice else { return false }
        return accents.contains { edges.contains($0.edge) }
    }

    private func walls(_ choice: SurfaceChoice) -> WallCovering {
        if case .wall(let edges) = choice, let first = edges.first { covering(of: first) } else { walls }
    }

    private mutating func change(_ choice: SurfaceChoice, _ change: (inout WallCovering) -> Void) {
        var wall = walls(choice)
        change(&wall)
        if case .wall(let edges) = choice { set(wall, of: edges) } else { walls = wall }
    }
}

/// Coverings being chosen, with their own history until they are saved.
public struct SurfacesDraft: Sendable, Equatable {
    private let start: [RoomSurfaces]
    public private(set) var all: [RoomSurfaces]
    private var history: [[RoomSurfaces]] = []
    private var topic: String?

    public init(_ project: Project) {
        start = project.surfaces
        all = project.surfaces
    }

    public func surfaces(of room: Room.ID) -> RoomSurfaces {
        all.first { $0.id == room } ?? RoomSurfaces(id: room)
    }

    /// - Parameter topic: changes about the same thing in a row are undone together, such as all those
    ///   that come while a colour is being mixed.
    public mutating func edit(
        _ room: Room.ID, about topic: String? = nil, _ change: (inout RoomSurfaces) -> Void
    ) {
        let old = surfaces(of: room)
        var new = old
        change(&new)
        guard new != old else { return }
        if topic == nil || topic != self.topic { history.append(all) }
        self.topic = topic
        all.removeAll { $0.id == room }
        if !new.isPlain { all.append(new) }
    }

    public var canUndo: Bool { !history.isEmpty }

    public mutating func undo() {
        if let last = history.popLast() { all = last }
        topic = nil
    }

    /// What brings the home from where it was to this.
    public var edits: [Edit] {
        let rooms = (start + all).map(\.id)
        return rooms.indices.filter { rooms.firstIndex(of: rooms[$0]) == $0 }.map { rooms[$0] }.compactMap {
            id in
            let new = all.first { $0.id == id }
            return new == start.first { $0.id == id } ? nil : .setSurfaces(id, new)
        }
    }
}

extension Project {
    /// What keeps the coverings of every design where they were after the home changed: rooms that were
    /// divided look alike, and so do both parts of a wall that was cut.
    public func surfacesFollowing(_ old: Building) -> [Edit] {
        let oldWalls = Set(old.floors.flatMap(\.walls).map(\.id))
        let oldRooms = Set(old.floors.flatMap(\.rooms).map(\.id))
        let isNew = building.floors.contains { floor in
            floor.walls.contains { !oldWalls.contains($0.id) }
                || floor.rooms.contains { !oldRooms.contains($0.id) }
        }
        guard isNew else { return [] }
        let changed = designs.map { design in
            var design = design
            let surfaces = Self.follow(design.surfaces ?? [], from: old, to: building)
            design.surfaces = surfaces.isEmpty ? nil : surfaces
            return design
        }
        guard changed != designs else { return [] }
        let othersStay = zip(changed, designs).allSatisfy { $0 == $1 || $0.id == activeDesign }
        guard othersStay, let new = changed.first(where: { $0.id == activeDesign })?.surfaces else {
            return [.replaceDesigns(changed, active: activeDesign)]
        }
        return new.filter { $0 != surfaces(of: $0.id) }.map { .setSurfaces($0.id, $0) }
    }

    private static func follow(
        _ surfaces: [RoomSurfaces], from old: Building, to new: Building
    ) -> [RoomSurfaces] {
        guard !surfaces.isEmpty else { return [] }
        var result = surfaces
        for floor in new.floors {
            guard let before = old.floors.first(where: { $0.id == floor.id }) else { continue }
            let known = Set(before.walls.map(\.id))
            for room in floor.rooms {
                let source: RoomSurfaces?
                if before.rooms.contains(where: { $0.id == room.id }) {
                    source = surfaces.first { $0.id == room.id }
                } else {
                    let middle = PlanGeometry.labelPoint(in: floor.outline(of: room, .centerline))
                    source = before.room(at: middle).flatMap { old in surfaces.first { $0.id == old.id } }
                }
                guard let source else { continue }
                var own = RoomSurfaces(
                    id: room.id, walls: source.walls, accents: source.accents, floor: source.floor,
                    ceiling: source.ceiling, lowered: source.lowered)
                if source.id != room.id {
                    own.accents.removeAll { !room.boundary.contains($0.edge) }
                    own.lowered?.edges?.removeAll { !room.boundary.contains($0) }
                    if own.lowered?.edges?.isEmpty == true { own.lowered = nil }
                }
                for edge in room.boundary where !known.contains(edge.wall) {
                    guard let wall = floor.wall(edge.wall) else { continue }
                    let middle = (wall.start + wall.end) / 2
                    let cut = source.accents.first { accent in
                        guard let whole = before.wall(accent.edge.wall) else { return false }
                        let along = whole.direction.dot(middle - whole.start)
                        return wall.normal(edge.side).dot(whole.normal(accent.edge.side)) > 0.99
                            && abs(whole.direction.cross(middle - whole.start)) < 0.05
                            && along > 0 && along < whole.length
                    }
                    if let cut { own.set(cut.covering, of: [edge]) }
                }
                if let index = result.firstIndex(where: { $0.id == room.id }) {
                    result[index] = own
                } else if !own.isPlain {
                    result.append(own)
                }
            }
        }
        return result
    }
}

extension Project {
    /// What keeps lamps hanging from the ceiling after part of it was lowered or raised, or after they
    /// were moved below another part. Lamps that someone hung elsewhere stay.
    public func lampsFollowing(_ old: Project) -> Edit? {
        guard old.activeDesign == activeDesign, old.surfaces != surfaces || old.items != items else {
            return nil
        }
        let moved = building.floors.flatMap { floor -> [PlacedItem] in
            let hanging = items.filter { $0.floor == floor.id && $0.mount == .ceiling }
            guard !hanging.isEmpty else { return [] }
            let (now, before) = (floor.loweredShapes(surfaces), floor.loweredShapes(old.surfaces))
            return hanging.compactMap { item in
                guard let room = floor.room(at: item.position), !room.type.isOutdoor else { return nil }
                let shape = now.first { $0.room == room.id }
                let known =
                    [room.finishedHeight] + [shape, before.first { $0.room == room.id }].compactMap(\.?.low)
                guard known.contains(where: { abs($0 - item.heights.upperBound) < 0.02 }) else { return nil }
                var item = item
                let height = shape?.height(at: item.position) ?? room.finishedHeight
                let elevation = max(height - item.size.y, 0)
                guard abs(elevation - item.elevation) > 1e-6 else { return nil }
                item.elevation = elevation
                return item
            }
        }
        return moved.isEmpty ? nil : .changeItems(moved, removed: [])
    }
}

extension Floor {
    /// Where to start when nobody chose a room.
    public var largestRoom: Room.ID? { rooms.max { area(of: $0) < area(of: $1) }?.id }
}
