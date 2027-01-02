import Foundation
import SDCore
import SDPlan2D

/// Where in a room a kitchen can stand.
struct KitchenSite {
    /// A straight line for the backs of a row, and what is free along it.
    struct Line {
        let place: Kitchen.Run.Place
        let start: PlanPoint
        let direction: PlanPoint
        let range: ClosedRange<Double>
        let windows: [Surroundings.Hole]
        /// Free for cabinets as high as the worktop.
        var stretches: [ClosedRange<Double>] = []

        var normal: PlanPoint { direction.perpendicular }
        var isFree: Bool { if case .free = place { true } else { false } }
        func point(_ place: Double) -> PlanPoint { start + direction * place }
    }

    let floor: Floor
    let room: Room
    let style: Kitchen.Style
    private let faces: [Surroundings.Face]

    init(_ floor: Floor, _ room: Room, _ style: Kitchen.Style) {
        self.floor = floor
        self.room = room
        self.style = style
        faces = Surroundings(floor, []).faces(of: room.id)
    }

    func line(_ place: Kitchen.Run.Place) -> Line? {
        switch place {
        case .wall(let edge):
            guard let face = faces.first(where: { $0.edge == edge }) ?? otherFace(edge) else { return nil }
            var line = Line(
                place: .wall(face.edge), start: face.start, direction: face.direction, range: face.range,
                windows: face.holes.filter { $0.opening.kind == .window })
            line.stretches = free(along: line)
            return line
        case .free(let start, let direction):
            return Line(
                place: place, start: start, direction: direction.normalized, range: 0...100, windows: [],
                stretches: [0...100])
        }
    }

    /// A side can consist of several walls, and its first one can change.
    private func otherFace(_ edge: Room.Edge) -> Surroundings.Face? {
        let side = floor.sides(of: room, .finished).first { $0.edges.contains(edge) }
        return faces.first { side?.edges.contains($0.edge) == true }
    }

    /// Walls long enough for a few cabinets, in order around the room.
    func walls(atLeast length: Double = 0.9) -> [Line] {
        faces.compactMap { line(.wall($0.edge)) }.filter { line in
            line.stretches.contains { $0.upperBound - $0.lowerBound >= length }
        }
    }

    // MARK: Obstacles

    private func free(along line: Line) -> [ClosedRange<Double>] {
        var blocked: [ClosedRange<Double>] = []
        for face in faces {
            let isOwn = face.edge == place(of: line)
            for hole in face.holes {
                let opening = hole.opening
                if opening.kind == .window {
                    // Cabinets in front of a low window would stand in its way.
                    if isOwn, opening.sill < style.counterHeight - 0.03 { blocked.append(hole.range) }
                    continue
                }
                let frame = 0.06
                let range = hole.range.lowerBound - frame...hole.range.upperBound + frame
                if isOwn {
                    blocked.append(range)
                    if let slide = slide(of: hole, in: face) { blocked.append(slide) }
                } else if let shadow = shadow(of: face, range, hole, line) {
                    blocked.append(shadow)
                }
            }
        }
        // Corners and pillars that stand out into the room.
        let outline = floor.outline(of: room, .finished)
        for (a, b) in zip(outline, outline.dropFirst() + outline.prefix(1)) {
            if let hit = clip([a, b], to: line) { blocked.append(hit) }
        }
        return Self.subtract(blocked, from: line.range)
    }

    private func place(of line: Line) -> Room.Edge? {
        if case .wall(let edge) = line.place { edge } else { nil }
    }

    /// The part of a row that would stand where people pass through a door, or where it opens.
    private func shadow(
        of face: Surroundings.Face, _ range: ClosedRange<Double>, _ hole: Surroundings.Hole, _ line: Line
    ) -> ClosedRange<Double>? {
        var depth = 0.6
        if opensHere(hole) { depth = max(depth, hole.opening.swingDepth) }
        let (a, b) = (face.point(at: range.lowerBound), face.point(at: range.upperBound))
        return clip([a, b, b + face.normal * depth, a + face.normal * depth], to: line)
    }

    private func opensHere(_ hole: Surroundings.Hole) -> Bool {
        guard hole.opening.kind == .door, let wall = floor.wall(hole.wall) else { return false }
        return room.boundary.contains(
            .init(wall: wall.id, side: floor.swing(of: hole.opening, in: wall).opensTo))
    }

    /// Where along its own wall a sliding door goes when it is open.
    private func slide(of hole: Surroundings.Hole, in face: Surroundings.Face) -> ClosedRange<Double>? {
        guard hole.opening.slides, opensHere(hole), let wall = floor.wall(hole.wall) else { return nil }
        return face.slide(of: hole, in: wall, floor.swing(of: hole.opening, in: wall))
    }

    /// Where along the line a shape reaches into the space for cabinets.
    private func clip(_ corners: [PlanPoint], to line: Line) -> ClosedRange<Double>? {
        let local = corners.map {
            PlanPoint(x: line.direction.dot($0 - line.start), y: line.normal.dot($0 - line.start))
        }
        let (low, high) = (0.01, style.depth)
        var places: [Double] = []
        for (a, b) in zip(local, local.dropFirst() + local.prefix(1)) {
            let (from, to) = (a.y < b.y ? a : b, a.y < b.y ? b : a)
            guard to.y > low, from.y < high else { continue }
            func x(_ y: Double) -> Double {
                let share = to.y - from.y < 1e-9 ? 0 : (y - from.y) / (to.y - from.y)
                return from.x + (to.x - from.x) * min(max(share, 0), 1)
            }
            places += [x(low), x(high), from.y > low ? from.x : x(low), to.y < high ? to.x : x(high)]
        }
        guard let least = places.min(), let most = places.max() else { return nil }
        return least...most
    }

    static func subtract(_ blocked: [ClosedRange<Double>], from range: ClosedRange<Double>)
        -> [ClosedRange<Double>]
    {
        var free: [ClosedRange<Double>] = []
        var low = range.lowerBound
        for block in blocked.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if block.lowerBound - low > 0.01, block.lowerBound <= range.upperBound {
                free.append(low...block.lowerBound)
            }
            low = max(low, block.upperBound)
        }
        if range.upperBound - low > 0.01 { free.append(low...range.upperBound) }
        return free
    }
}

extension KitchenSite {
    /// Something solid stands at this place along a line, so a row can't simply stop before it.
    func isClosed(_ line: Line, at place: Double) -> Bool {
        let point = line.point(place) + line.normal * (style.depth / 2)
        return faces.contains { face in
            guard face.edge != self.place(of: line) else { return false }
            return PlanGeometry.distance(
                from: point, toSegment: face.point(at: face.range.lowerBound),
                face.point(at: face.range.upperBound)) < 0.04
        }
    }
}
