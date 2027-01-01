import Foundation
import SDCore

/// Puts a room into a floor that already has rooms, sharing walls with the ones around it.
///
/// Nothing else on the floor changes, so edits and measurements elsewhere survive. This serves
/// both rooms drawn by hand and rooms scanned later.
public struct RoomInserter: Sendable {
    /// One side of the new room, as its inner surface. The room is on the positive side.
    public struct Side: Sendable, Equatable {
        public var start: PlanPoint
        public var end: PlanPoint
        /// Nil where there is no wall.
        public var height: Double?

        public init(start: PlanPoint, end: PlanPoint, height: Double?) {
            self.start = start
            self.end = end
            self.height = height
        }

        var length: Double { (end - start).length }
    }

    public enum Failure: Error, Sendable, Equatable {
        case tooSmall
        /// The new room would cover part of another one.
        case overlaps(Room.ID)
        /// No clean joint with the walls around it, for example in the middle of a window.
        case doesNotFit
    }

    /// For walls that don't exist yet.
    public var thickness = 0.3
    /// The sides were measured, so the thickness of a shared wall follows from them.
    public var measuresSharedWalls = false
    public var provenance = Provenance.manual

    static let thickestWall = 0.6
    /// Joints this close to an existing one use it. Covers the thickness of a crossing wall.
    private static let jointReach = 0.35
    /// The shortest stretch of an existing wall worth sharing, or to leave over when cutting one.
    private static let shortest = 0.1

    public init() {}

    /// Adds `room`, whose boundary is filled in here.
    public func insert(_ room: Room, sides: [Side], into floor: Floor, at position: Int? = nil)
        throws(Failure) -> Floor
    {
        var runs = try Self.runs(sides)
        var floor = floor
        for index in runs.indices { attach(&runs[index], in: &floor) }
        placeFreeLines(&runs, in: &floor)
        guard let corners = Self.corners(of: runs) else { throw .doesNotFit }

        var room = room
        room.boundary = []
        for index in runs.indices {
            let start = corners[index]
            let end = corners[(index + 1) % corners.count]
            room.boundary += try build(runs[index], from: start, to: end, in: &floor)
        }
        floor.rooms.insert(room, at: min(position ?? floor.rooms.count, floor.rooms.count))

        let outline = floor.outline(of: room)
        guard outline.count > 2, PlanGeometry.signedArea(outline) > 0.25 else { throw .tooSmall }
        for other in floor.rooms where other.id != room.id {
            if Self.overlap(outline, floor.outline(of: other)) { throw .overlaps(other.id) }
        }
        return floor
    }

    // MARK: Straight runs

    private struct Line {
        var point: PlanPoint
        var direction: PlanPoint
    }

    /// A straight stretch of the new room's outline.
    private struct Run {
        var start: PlanPoint
        var end: PlanPoint
        var direction: PlanPoint
        var sides: [Side]
        /// The reference line at the start and at the end. They differ when walls to share bend a
        /// little where they meet. Nil until placed.
        var lines: (start: Line, end: Line)?
        /// Existing walls to share, in order, with the side that faces the room.
        var shared: [Room.Edge] = []
        var inward: PlanPoint { direction.perpendicular }
        var length: Double { (end - start).length }
        var longestSide: Side { sides.max { $0.length < $1.length }! }

        /// How far the surface beside `point` is from it, towards the room.
        func surface(beside point: PlanPoint) -> Double {
            let nearest = side(beside: point)
            return inward.dot((nearest.start + nearest.end) / 2 - point)
        }

        func side(beside point: PlanPoint) -> Side {
            func distance(_ side: Side) -> Double {
                let (a, b) = (direction.dot(side.start - point), direction.dot(side.end - point))
                return max(a, -b, 0)
            }
            return sides.min { distance($0) < distance($1) }!
        }
    }

    private static func runs(_ sides: [Side]) throws(Failure) -> [Run] {
        var sides = sides.filter { ($0.end - $0.start).length > 0.01 }
        guard sides.count > 2 else { throw .tooSmall }
        let area = PlanGeometry.signedArea(sides.map(\.start))
        guard abs(area) > 0.25 else { throw .tooSmall }
        if area < 0 {
            sides = sides.reversed().map { Side(start: $0.end, end: $0.start, height: $0.height) }
        }
        func direction(_ side: Side) -> PlanPoint { (side.end - side.start).normalized }
        func continues(_ index: Int) -> Bool {
            let (a, b) = (direction(sides[(index + sides.count - 1) % sides.count]), direction(sides[index]))
            return a.dot(b) > 0 && abs(a.cross(b)) < PlanGeometry.straight
        }
        guard let first = sides.indices.first(where: { !continues($0) }) else { throw .tooSmall }
        var runs: [Run] = []
        for step in sides.indices {
            let index = (first + step) % sides.count
            if step > 0, continues(index) {
                runs[runs.count - 1].sides.append(sides[index])
                runs[runs.count - 1].end = sides[index].end
            } else {
                let side = sides[index]
                runs.append(
                    Run(start: side.start, end: side.end, direction: direction(side), sides: [side]))
            }
        }
        joinSmallSteps(&runs)
        for index in runs.indices {
            let longest = runs[index].longestSide
            runs[index].direction = (longest.end - longest.start).normalized
        }
        return runs
    }

    /// A step of a few centimetres, for example where a wall ends at an open side, is the same wall
    /// with its surface further in or out.
    private static func joinSmallSteps(_ runs: inout [Run]) {
        var index = 0
        while index < runs.count, runs.count > 4 {
            let before = (index + runs.count - 1) % runs.count
            let after = (index + 1) % runs.count
            guard runs[index].length < SharedLines.step,
                runs[before].direction.dot(runs[after].direction) > 0,
                abs(runs[before].direction.cross(runs[after].direction)) < PlanGeometry.straight
            else {
                index += 1
                continue
            }
            runs[before].sides += runs[after].sides
            runs[before].end = runs[after].end
            for gone in [index, after].sorted(by: >) { runs.remove(at: gone) }
            index = 0
        }
    }

    // MARK: Sharing walls

    /// Finds the walls behind a run and takes over their reference line.
    private func attach(_ run: inout Run, in floor: inout Floor) {
        let taken = Set(floor.rooms.flatMap(\.boundary))
        var found: [(edge: Room.Edge, overlap: Double)] = []
        for wall in floor.walls {
            guard abs(wall.direction.cross(run.direction)) < SharedLines.parallel else { continue }
            let side: Wall.Side = wall.direction.dot(run.direction) > 0 ? .positive : .negative
            guard !taken.contains(.init(wall: wall.id, side: side)) else { continue }
            let (a, b) = Self.range(of: wall, along: run.direction, from: run.start)
            let overlap = min(b, run.length) - max(a, 0)
            guard overlap > Self.shortest else { continue }
            // Compare where both are, not at far ends.
            let middle = run.start + run.direction * ((max(a, 0) + min(b, run.length)) / 2)
            let back: Wall.Side = side == .positive ? .negative : .positive
            let surface = wall.start + wall.faceShift(back)
            let gap = run.inward.dot(middle - surface) + run.surface(beside: middle)
            let isNear =
                wall.kind == .open
                ? gap > -0.15 && gap < Self.thickestWall : gap > -0.05 && gap < Self.thickestWall
            if isNear { found.append((.init(wall: wall.id, side: side), overlap)) }
        }
        found.sort { Self.entry($0.edge, run, floor) < Self.entry($1.edge, run, floor) }
        for (edge, overlap) in found {
            guard let wall = floor.wall(edge.wall) else { continue }
            if let last = run.shared.last, let before = floor.wall(last.wall) {
                let end = last.side == .positive ? before.end : before.start
                let start = edge.side == .positive ? wall.start : wall.end
                let isJoined =
                    (end - start).length < 1e-6 || floor.putWall(edge.wall, onLine: end, before.direction)
                if !isJoined {
                    // Two walls that can't become one: the longer one is the better neighbour.
                    guard overlap > found.first(where: { $0.edge == last })?.overlap ?? 0 else { continue }
                    run.shared.removeLast()
                }
            }
            run.shared.append(edge)
        }
        let walls = run.shared.compactMap { floor.wall($0.wall) }
        guard let first = walls.first, let last = walls.last else { return }
        run.lines = (
            .init(point: first.start, direction: first.direction),
            .init(point: last.start, direction: last.direction)
        )
    }

    private static func entry(_ edge: Room.Edge, _ run: Run, _ floor: Floor) -> Double {
        floor.wall(edge.wall).map { range(of: $0, along: run.direction, from: run.start).0 } ?? 0
    }

    private static func range(of wall: Wall, along direction: PlanPoint, from origin: PlanPoint) -> (
        Double, Double
    ) {
        let (a, b) = (direction.dot(wall.start - origin), direction.dot(wall.end - origin))
        return (min(a, b), max(a, b))
    }

    /// Chooses reference lines for runs without a wall behind them, so they start and end at joints
    /// that exist.
    private func placeFreeLines(_ runs: inout [Run], in floor: inout Floor) {
        for index in runs.indices where runs[index].lines == nil {
            let run = runs[index]
            // Where there is no wall, the line is the edge of the floor.
            var line =
                run.sides.first { $0.height == nil }?.start
                ?? run.longestSide.start - run.inward * (thickness / 2)
            var direction = run.direction
            var isPlaced = false
            let before = (index + runs.count - 1) % runs.count
            let after = (index + 1) % runs.count
            for (neighbour, other) in [(before, runs[before].lines?.end), (after, runs[after].lines?.start)] {
                guard let other, !runs[neighbour].shared.isEmpty,
                    let corner = PlanGeometry.intersection(
                        line, direction, other.point, other.direction)
                else { continue }
                let joints = runs[neighbour].shared.compactMap { floor.wall($0.wall) }
                    .flatMap { [$0.start, $0.end] }
                guard let joint = joints.min(by: { ($0 - corner).length < ($1 - corner).length }),
                    (joint - corner).length < Self.jointReach
                else { continue }
                if !isPlaced {
                    line = joint
                    isPlaced = true
                } else if (joint - corner).length > 1e-9 {
                    if !floor.moveJoint(joint, toLine: line, direction) {
                        // Less exact: the line leans a little to meet both joints.
                        direction = (joint - line).normalized
                        if direction.dot(run.direction) < 0 { direction = -direction }
                    }
                }
            }
            let placed = Line(point: line, direction: direction)
            runs[index].lines = (placed, placed)
        }
    }

    /// Where each run starts.
    private static func corners(of runs: [Run]) -> [PlanPoint]? {
        var corners: [PlanPoint] = []
        for index in runs.indices {
            let before = runs[(index + runs.count - 1) % runs.count]
            guard let a = before.lines?.end, let b = runs[index].lines?.start,
                let corner = PlanGeometry.intersection(a.point, a.direction, b.point, b.direction)
            else { return nil }
            corners.append(corner)
        }
        return corners
    }

    // MARK: Building

    private func build(_ run: Run, from start: PlanPoint, to end: PlanPoint, in floor: inout Floor)
        throws(Failure) -> [Room.Edge]
    {
        let length = run.direction.dot(end - start)
        guard length > 0.05 else { throw .doesNotFit }
        var boundary: [Room.Edge] = []
        var position = start
        func fill(to next: PlanPoint, in floor: inout Floor) throws(Failure) {
            guard (next - position).length > 1e-6 else { return }
            guard run.direction.dot((next - position).normalized) > 0.99 else { throw .doesNotFit }
            for wall in newWalls(run, from: position, to: next) {
                floor.walls.append(wall)
                boundary.append(.init(wall: wall.id, side: .positive))
            }
        }
        for edge in run.shared {
            guard var wall = floor.wall(edge.wall) else { continue }
            for (corner, isStart) in [(start, true), (end, false)] {
                let (a, b) = Self.range(of: wall, along: run.direction, from: corner)
                guard a < -1e-6, b > 1e-6 else { continue }
                // A cut so close to a joint can't be a real corner.
                guard -a > Self.shortest / 2, b > Self.shortest / 2 else { throw .doesNotFit }
                let along = wall.direction.dot(corner - wall.start)
                guard !wall.openings.contains(where: { $0.range.contains(along) }),
                    let second = floor.splitWall(wall.id, at: along)
                else { throw .doesNotFit }
                // Keep the part inside the run.
                wall = floor.wall(isStart == (edge.side == .positive) ? second : wall.id)!
            }
            let (a, b) = Self.range(of: wall, along: run.direction, from: start)
            guard a > -1e-3, b < length + 1e-3 else { continue }  // Beside the run.
            try fill(to: edge.side == .positive ? wall.start : wall.end, in: &floor)
            boundary.append(.init(wall: wall.id, side: edge.side))
            position = edge.side == .positive ? wall.end : wall.start
            adopt(wall.id, edge.side, run, in: &floor)
        }
        try fill(to: end, in: &floor)
        return boundary
    }

    /// The new room's own walls between two places on the run.
    private func newWalls(_ run: Run, from start: PlanPoint, to end: PlanPoint) -> [Wall] {
        let length = (end - start).length
        let direction = (end - start) / length
        var spans: [(from: Double, to: Double, height: Double?)] = []
        for (index, side) in run.sides.enumerated() {
            let a = index == 0 ? 0 : max(direction.dot(side.start - start), 0)
            let b = index == run.sides.count - 1 ? length : min(direction.dot(side.end - start), length)
            guard b - a > 1e-6 else { continue }
            if !spans.isEmpty, b - a < Self.shortest || spans[spans.count - 1].height == side.height {
                spans[spans.count - 1].to = b
            } else {
                spans.append((a, b, side.height))
            }
        }
        if spans.isEmpty { spans = [(0, length, run.side(beside: (start + end) / 2).height)] }
        for index in spans.indices.dropFirst() { spans[index].from = spans[index - 1].to }
        spans[0].from = 0
        spans[spans.count - 1].to = length
        return spans.map { span in
            let a = start + direction * span.from
            let b = span.to == length ? end : start + direction * span.to
            guard let height = span.height else {
                return Wall(
                    kind: .open, start: a, end: b, thickness: 0, height: Self.usualHeight(run.sides),
                    provenance: provenance)
            }
            let inner = run.surface(beside: (a + b) / 2)
            return Wall(
                start: a, end: b, thickness: thickness, shift: inner - thickness / 2, height: height,
                provenance: provenance)
        }
    }

    private static func usualHeight(_ sides: [Side]) -> Double { sides.compactMap(\.height).max() ?? 2.7 }

    /// Lets an existing wall serve the new room too.
    private func adopt(_ id: Wall.ID, _ side: Wall.Side, _ run: Run, in floor: inout Floor) {
        guard let index = floor.walls.firstIndex(where: { $0.id == id }) else { return }
        let wall = floor.walls[index]
        let middle = (wall.start + wall.end) / 2
        // Without a height the new room has no wall here, but the other room saw one. It stays.
        guard let height = run.side(beside: middle).height else { return }
        floor.walls[index].height = max(wall.height, height)
        let inner = run.surface(beside: middle)
        let back = wall.faceOffset(side == .positive ? .negative : .positive, finished: false)
        if wall.kind == .open {
            floor.walls[index].kind = .solid
            floor.walls[index].thickness = max(inner, SharedLines.thinnestWall)
            floor.walls[index].shift = floor.walls[index].thickness / 2 * side.sign
        } else if measuresSharedWalls {
            let thickness = max(back + inner, SharedLines.thinnestWall)
            floor.walls[index].thickness = thickness
            floor.walls[index].shift = (thickness / 2 - back) * side.sign
        }
    }

    // MARK: Checks

    /// True when two rooms share clearly more floor than drift explains.
    static func overlap(_ a: [PlanPoint], _ b: [PlanPoint]) -> Bool {
        let smaller = min(abs(PlanGeometry.signedArea(a)), abs(PlanGeometry.signedArea(b)))
        return PlanGeometry.sharedArea(a, b) > max(0.3, smaller * 0.1)
    }
}

extension Floor {
    /// Moves a wall's reference line without moving the wall: its surfaces stay where they are.
    /// Walls in line with it follow. Returns false when the lines are too different.
    fileprivate mutating func putWall(_ id: Wall.ID, onLine point: PlanPoint, _ direction: PlanPoint) -> Bool
    {
        guard let index = walls.firstIndex(where: { $0.id == id }) else { return false }
        let lines = WallLines(self)
        let own = walls.indices.filter { lines.line[$0] == lines.line[index] }
        let normal = direction.perpendicular
        for member in own {
            let wall = walls[member]
            let offsets = [wall.start, wall.end].map { normal.dot($0 - point) }
            guard abs(offsets[0] - offsets[1]) < 0.02, abs(offsets[0]) < 0.4 else { return false }
        }
        let places = lines.moved { line, node in
            line == lines.line[index] ? (point, direction) : (node, lines.directions[line])
        }
        var copy = self
        copy.moveNodes(lines, to: places, openings: .stay)
        for (old, new) in zip(walls, copy.walls) {
            guard new.length > 0.01, new.direction.dot(old.direction) > 0.9 else { return false }
        }
        for member in own where walls[member].kind == .solid {
            let was = (walls[member].start + walls[member].end) / 2
            copy.walls[member].shift += copy.walls[member].normal(.positive)
                .dot(was - copy.walls[member].start)
        }
        self = copy
        return true
    }

    /// Slides a joint along its walls until it is on the line, again without moving any surface.
    fileprivate mutating func moveJoint(_ joint: PlanPoint, toLine point: PlanPoint, _ direction: PlanPoint)
        -> Bool
    {
        let touching = walls.filter { ($0.start - joint).length < 1e-3 || ($0.end - joint).length < 1e-3 }
        if let crossing = touching.first(where: { abs($0.direction.cross(direction)) < 0.02 }) {
            return putWall(crossing.id, onLine: point, direction)
        }
        if let wall = touching.first {
            guard touching.allSatisfy({ abs($0.direction.cross(wall.direction)) < PlanGeometry.straight }),
                let target = PlanGeometry.intersection(joint, wall.direction, point, direction)
            else { return false }
            let lines = WallLines(self)
            let places = lines.nodes.map { ($0.point - joint).length < 1e-3 ? target : $0.point }
            var copy = self
            copy.moveNodes(lines, to: places, openings: .stay)
            for (old, new) in zip(walls, copy.walls) {
                guard new.length > 0.01, new.direction.dot(old.direction) > 0.9,
                    new.openings.allSatisfy({
                        $0.range.lowerBound > -1e-6 && $0.range.upperBound < new.length + 1e-6
                    }) || new == old
                else { return false }
            }
            self = copy
        }
        return true
    }
}
