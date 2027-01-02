import Foundation
import SDCore
import SDSolve

/// Changes to walls, rooms and openings.
///
/// Every function leaves the floor untouched and returns false when the change is not possible.
extension Floor {
    /// The shortest wall an edit may leave behind.
    static let shortestWall = 0.1

    // MARK: Walls

    /// Moves a wall sideways, together with the walls in line with it.
    /// - Parameter distance: metres towards the wall's positive side.
    @discardableResult
    public mutating func moveWall(_ id: Wall.ID, by distance: Double) -> Bool {
        guard distance.isFinite, let index = walls.firstIndex(where: { $0.id == id }) else { return false }
        let lines = WallLines(self)
        let move = walls[index].normal(.positive) * distance
        let points = lines.moved { line, node in
            (line == lines.line[index] ? node + move : node, lines.directions[line])
        }
        return change(keepingMeasurements: false) {
            $0.moveNodes(lines, to: points, openings: .stay)
            return $0.removeVanishedWalls()
        }
    }

    /// Two walls that now stand in line leave nothing of the piece that was between them.
    private mutating func removeVanishedWalls() -> Bool {
        let vanished = walls.filter { $0.length < 1e-6 }
        guard vanished.allSatisfy(\.openings.isEmpty) else { return false }
        let ids = Set(vanished.map(\.id))
        walls.removeAll { ids.contains($0.id) }
        for room in rooms.indices { rooms[room].boundary.removeAll { ids.contains($0.wall) } }
        return true
    }

    /// Moves the corner at `point`. Every wall that ends there follows.
    @discardableResult
    public mutating func moveCorner(at point: PlanPoint, to target: PlanPoint) -> Bool {
        let lines = WallLines(self)
        guard target.x.isFinite, target.y.isFinite,
            let node = lines.nodes.firstIndex(where: { ($0.point - point).length < 1e-3 })
        else { return false }
        var points = lines.nodes.map(\.point)
        points[node] = target
        return change(keepingMeasurements: false) {
            $0.moveNodes(lines, to: points, openings: .stretch)
            return true
        }
    }

    /// Takes over new wall positions, for example from straightening.
    @discardableResult
    public mutating func replaceWallPositions(with other: Floor) -> Bool {
        change(keepingMeasurements: false) {
            $0 = other
            return true
        }
    }

    /// An open boundary marks where one zone ends and the next begins, without a wall.
    @discardableResult
    public mutating func setOpen(_ id: Wall.ID, _ isOpen: Bool, thickness: Double = 0.12) -> Bool {
        change(keepingMeasurements: false) { floor in
            guard let index = floor.walls.firstIndex(where: { $0.id == id }) else { return false }
            floor.walls[index].kind = isOpen ? .open : .solid
            floor.walls[index].thickness = isOpen ? 0 : thickness
            floor.walls[index].shift = 0
            floor.walls[index].provenance = .manual
            if isOpen {
                floor.walls[index].openings = []
                floor.walls[index].buildUp = [:]
            }
            return true
        }
    }

    // MARK: Rooms

    /// Puts a wall, or an open line, across the middle of a room. Returns the new room.
    /// - Parameter thickness: nil for a line with no wall.
    public mutating func divide(_ id: Room.ID, name: String, thickness: Double? = 0.12) -> Room.ID? {
        guard let room = rooms.first(where: { $0.id == id }) else { return nil }
        let outline = outline(of: room, .centerline)
        guard let bounds = PlanGeometry.bounds(outline),
            let longest = sides(of: room, .centerline).max(by: { $0.length < $1.length })
        else { return nil }
        let reach = (bounds.max - bounds.min).length
        // Start in the middle and step outwards until the wall misses every door and window.
        for step in 0..<40 {
            let offset = Double((step + 1) / 2) * 0.1 * (step % 2 == 0 ? 1 : -1)
            let middle = (longest.start + longest.end) / 2 + longest.direction * offset
            guard abs(offset) < longest.length / 2 - 0.3 else { break }
            let from = middle - longest.inward * reach
            var copy = self
            if let new = copy.divide(
                room, along: from, longest.inward, entering: middle, name: name, thickness: thickness)
            {
                self = copy
                return new
            }
        }
        return nil
    }

    private mutating func divide(
        _ room: Room, along origin: PlanPoint, _ direction: PlanPoint, entering middle: PlanPoint,
        name: String, thickness: Double?
    ) -> Room.ID? {
        // Where the line crosses the room's walls, nearest first from where it enters.
        var crossings: [(edge: Room.Edge, along: Double, distance: Double)] = []
        for edge in room.boundary {
            guard let wall = wall(edge.wall),
                let point = PlanGeometry.intersection(origin, direction, wall.start, wall.direction)
            else { continue }
            let along = wall.direction.dot(point - wall.start)
            guard along > -1e-6, along < wall.length + 1e-6 else { continue }
            crossings.append((edge, along, direction.dot(point - middle)))
        }
        guard let first = crossings.min(by: { abs($0.distance) < abs($1.distance) }),
            abs(first.distance) < 0.05,
            let second = crossings.filter({ $0.distance > first.distance + 0.5 })
                .min(by: { $0.distance < $1.distance }),
            first.edge.wall != second.edge.wall
        else { return nil }
        for crossing in [first, second] {
            let wall = wall(crossing.edge.wall)!
            let cut = (crossing.along - 0.1)...(crossing.along + 0.1)
            guard crossing.along > Self.shortestWall, crossing.along < wall.length - Self.shortestWall,
                !wall.openings.contains(where: { $0.range.overlaps(cut) })
            else { return nil }
        }
        let ends = [first, second].map { crossing in
            let wall = wall(crossing.edge.wall)!
            return wall.start + wall.direction * crossing.along
        }
        let new = Room(name: name, type: .other, boundary: [], ceilingHeight: room.ceilingHeight)
        return cut(room.id, from: ends[0], to: ends[1], thickness: thickness, new: new) ? new.id : nil
    }

    /// Cuts a room in two along a straight line between two points on the middle of its walls.
    /// - Parameters:
    ///   - thickness: of the new wall. Nil for an open line with no wall.
    ///   - new: the smaller part. It takes over the room's heights.
    mutating func cut(
        _ id: Room.ID, from a: PlanPoint, to b: PlanPoint, thickness: Double?, new: Room
    ) -> Bool {
        change(keepingMeasurements: false) { floor in
            guard let index = floor.rooms.firstIndex(where: { $0.id == id }) else { return false }
            var height = 0.0
            for point in [a, b] {
                let walls = floor.rooms[index].boundary.compactMap { floor.wall($0.wall) }
                guard
                    let wall = walls.min(by: {
                        PlanGeometry.distance(from: point, toSegment: $0.start, $0.end)
                            < PlanGeometry.distance(from: point, toSegment: $1.start, $1.end)
                    })
                else { return false }
                height = max(height, wall.height)
                let along = wall.direction.dot(point - wall.start)
                if along > 1e-3, along < wall.length - 1e-3 { floor.splitWall(wall.id, at: along) }
            }
            let room = floor.rooms[index]
            let boundary = room.boundary
            func startsAt(_ edge: Room.Edge, _ point: PlanPoint) -> Bool {
                guard let wall = floor.wall(edge.wall) else { return false }
                return ((edge.side == .positive ? wall.start : wall.end) - point).length < 2e-3
            }
            guard let i = boundary.firstIndex(where: { startsAt($0, a) }),
                let j = boundary.firstIndex(where: { startsAt($0, b) }), i != j
            else { return false }
            func start(_ edge: Room.Edge) -> PlanPoint {
                let wall = floor.wall(edge.wall)!
                return edge.side == .positive ? wall.start : wall.end
            }
            let wall = Wall(
                kind: thickness == nil ? .open : .solid, start: start(boundary[j]), end: start(boundary[i]),
                thickness: thickness ?? 0, height: height, provenance: .manual)
            func walk(from: Int, to: Int) -> [Room.Edge] {
                from < to
                    ? Array(boundary[from..<to]) : Array(boundary[from...]) + Array(boundary[..<to])
            }
            let near = walk(from: i, to: j) + [.init(wall: wall.id, side: .positive)]
            let far = walk(from: j, to: i) + [.init(wall: wall.id, side: .negative)]
            guard near.count > 2, far.count > 2 else { return false }
            floor.walls.append(wall)
            var new = new
            new.boundary = far
            new.ceilingHeight = room.ceilingHeight
            new.ceilingProvenance = room.ceilingProvenance
            new.floorBuildUp = room.floorBuildUp
            new.ceilingBuildUp = room.ceilingBuildUp
            floor.rooms[index].boundary = near
            // The larger part stays the room it was.
            if floor.area(of: new) > floor.area(of: floor.rooms[index]) {
                swap(&new.boundary, &floor.rooms[index].boundary)
            }
            floor.rooms.insert(new, at: index + 1)
            return true
        }
    }

    /// The room on the other side of a wall, if both sides have one.
    public func roomsBeside(_ id: Wall.ID) -> (positive: Room?, negative: Room?) {
        func room(_ side: Wall.Side) -> Room? {
            rooms.first { $0.boundary.contains(.init(wall: id, side: side)) }
        }
        return (room(.positive), room(.negative))
    }

    /// Takes out the wall between two rooms and makes them one. The larger room's name stays.
    @discardableResult
    public mutating func joinRooms(across id: Wall.ID) -> Bool {
        let beside = roomsBeside(id)
        guard let a = beside.positive, let b = beside.negative, a.id != b.id else { return false }
        let (kept, gone) = area(of: a) >= area(of: b) ? (a, b) : (b, a)
        let theirs = Set(gone.boundary.map(\.wall))
        /// The boundary without the shared walls, starting after them. Nil if they are not in one row.
        func rest(_ room: Room, shared: Set<Wall.ID>) -> [Room.Edge]? {
            let count = room.boundary.count
            let starts = room.boundary.indices.filter {
                !shared.contains(room.boundary[$0].wall)
                    && shared.contains(room.boundary[($0 + count - 1) % count].wall)
            }
            guard starts.count == 1 else { return nil }
            let turned = Array(room.boundary[starts[0]...]) + Array(room.boundary[..<starts[0]])
            return turned.filter { !shared.contains($0.wall) }
        }
        let shared = theirs.intersection(kept.boundary.map(\.wall))
        guard let first = rest(kept, shared: shared), let second = rest(gone, shared: shared) else {
            return false
        }
        return change(keepingMeasurements: false) { floor in
            guard let index = floor.rooms.firstIndex(where: { $0.id == kept.id }) else { return false }
            floor.rooms[index].boundary = first + second
            floor.rooms.removeAll { $0.id == gone.id }
            floor.walls.removeAll { shared.contains($0.id) }
            return true
        }
    }

    /// Adds a room drawn by hand.
    /// - Parameters:
    ///   - outline: the corners of its floor, in order.
    ///   - height: of the ceiling. For a balcony, of the railing.
    public mutating func addRoom(
        _ outline: [PlanPoint], name: String, type: RoomType, height: Double
    ) throws(RoomInserter.Failure) -> Room.ID {
        var inserter = RoomInserter()
        inserter.thickness = type.isOutdoor ? Self.railing : isEmpty ? 0.3 : 0.12
        let room = Room(name: name, type: type, boundary: [], ceilingHeight: height)
        let sides = outline.indices.map {
            RoomInserter.Side(
                start: outline[$0], end: outline[($0 + 1) % outline.count], height: height)
        }
        var copy = try inserter.insert(room, sides: sides, into: self)
        copy.unfittedWalls = nil
        self = copy
        return room.id
    }

    private static let railing = 0.08
    private var isEmpty: Bool { rooms.isEmpty }

    /// Takes a room out, with the walls that only it had.
    @discardableResult
    public mutating func deleteRoom(_ id: Room.ID) -> Bool {
        guard rooms.contains(where: { $0.id == id }) else { return false }
        return change(keepingMeasurements: false) {
            $0.removeRoom(id)
            return true
        }
    }

    /// Sets a room's height. Its walls follow, as far as higher rooms next door allow.
    @discardableResult
    public mutating func setCeilingHeight(
        _ id: Room.ID, _ height: Double, provenance: Provenance = .measured
    ) -> Bool {
        change { floor in
            guard let index = floor.rooms.firstIndex(where: { $0.id == id }),
                (floor.rooms[index].type.isOutdoor ? 0.1...20 : 1...20).contains(height)
            else { return false }
            floor.rooms[index].ceilingHeight = height
            floor.rooms[index].ceilingProvenance = provenance
            for edge in floor.rooms[index].boundary {
                guard let wall = floor.walls.firstIndex(where: { $0.id == edge.wall }) else { continue }
                floor.walls[wall].height =
                    floor.rooms.filter { $0.boundary.contains { $0.wall == edge.wall } }
                    .map(\.ceilingHeight).max() ?? height
            }
            return true
        }
    }

    /// Sets what is still to be added to all walls of a room, on the room's side.
    public mutating func setWallBuildUp(_ id: Room.ID, _ thickness: Double) {
        guard let room = rooms.first(where: { $0.id == id }) else { return }
        for edge in room.boundary { setBuildUp(edge.wall, edge.side, thickness) }
    }

    public mutating func setBuildUp(_ id: Wall.ID, _ side: Wall.Side, _ thickness: Double) {
        guard let index = walls.firstIndex(where: { $0.id == id }), walls[index].kind == .solid else {
            return
        }
        walls[index].buildUp[side] = thickness > 0 ? min(thickness, 0.5) : nil
    }

    /// The layer on all of a room's walls. Nil when they differ.
    public func wallBuildUp(of room: Room) -> Double? {
        let all = Set(
            room.boundary.compactMap { edge in
                wall(edge.wall).flatMap { $0.kind == .solid ? $0.buildUp[edge.side] ?? 0 : nil }
            })
        return all.count > 1 ? nil : all.first ?? 0
    }

    // MARK: Checks

    /// Applies a change, and takes it back when it breaks the floor.
    ///
    /// Measurements that no longer match are dropped when walls were moved on purpose: the
    /// newest decision wins, and undo brings them back.
    private mutating func change(keepingMeasurements: Bool = true, _ body: (inout Floor) -> Bool) -> Bool {
        var copy = self
        guard body(&copy), copy.isSound(after: self) else { return false }
        if !keepingMeasurements {
            copy.unfittedWalls = nil
            let changed = copy
            copy.measurements.removeAll { measurement in
                guard let now = changed.distance(of: measurement.target),
                    let before = distance(of: measurement.target)
                else { return true }
                return abs(now - before) > 1e-3
            }
        }
        self = copy
        return true
    }

    private func isSound(after old: Floor) -> Bool {
        let before = Dictionary(uniqueKeysWithValues: old.walls.map { ($0.id, $0) })
        for wall in walls {
            if let was = before[wall.id], was.start == wall.start, was.end == wall.end { continue }
            guard wall.length >= Self.shortestWall else { return false }
            // A wall that turned around was dragged past its neighbour.
            if let was = before[wall.id], was.direction.dot(wall.direction) <= 0 { return false }
            // Openings must still be inside their wall.
            guard Self.overhang(wall) <= max(0.01, before[wall.id].map(Self.overhang) ?? 0) else {
                return false
            }
        }
        for room in rooms {
            let outline = outline(of: room, .centerline)
            guard outline.count > 2, PlanGeometry.signedArea(outline) > 0.25 else { return false }
            if room != old.rooms.first(where: { $0.id == room.id }) || walls != old.walls {
                guard !Self.crossesItself(outline) else { return false }
            }
        }
        return true
    }

    /// How far openings stick out past the ends of their wall.
    private static func overhang(_ wall: Wall) -> Double {
        wall.openings.map { max(-$0.range.lowerBound, $0.range.upperBound - wall.length) }.max() ?? 0
    }

    private static func crossesItself(_ outline: [PlanPoint]) -> Bool {
        let count = outline.count
        for i in 0..<count {
            for j in (i + 2)..<max(count, i + 2) where (j + 1) % count != i {
                let (a, b) = (outline[i], outline[(i + 1) % count])
                let (c, d) = (outline[j], outline[(j + 1) % count])
                if (b - a).cross(c - a) * (b - a).cross(d - a) < 0,
                    (d - c).cross(a - c) * (d - c).cross(b - c) < 0
                {
                    return true
                }
            }
        }
        return false
    }
}
