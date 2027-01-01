import Foundation
import SDCore
import SDPlan2D
import SDSolve

/// What the fingers do on the plan: selecting, dragging and measuring.
///
/// Holds no views and no storage. A drag changes only `preview`; the floor to save comes back
/// when the finger lifts.
public struct PlanEditor: Sendable {
    public enum Selection: Sendable, Hashable {
        case room(Room.ID)
        case wall(Wall.ID)
        case opening(Opening.ID)
    }

    /// A line drawn with the measuring tool.
    public struct Ruler: Sendable, Equatable {
        public var start: PlanPoint
        public var end: PlanPoint?
        public var length: Double? { end.map { ($0 - start).length } }
    }

    private enum Drag: Sendable {
        case wall(Wall.ID, from: PlanPoint)
        case corner(PlanPoint)
        case opening(Opening.ID, offset: Double)
        case ruler(isStart: Bool)
    }

    public private(set) var selection: Selection?
    public private(set) var ruler: Ruler?
    public private(set) var isMeasuring = false
    /// The floor while a drag is going on.
    public private(set) var preview: Floor?
    /// How far the dragged wall is from where it was.
    public private(set) var dragDistance: Double?
    /// Counts snaps, for haptics.
    public private(set) var snaps = 0
    private var drag: Drag?
    private var isSnapped = false

    /// Walls stop at every multiple of this.
    public static let step = 0.01

    public init() {}

    public mutating func select(_ selection: Selection?) {
        self.selection = selection
        cancelDrag()
    }

    public mutating func setMeasuring(_ isOn: Bool) {
        isMeasuring = isOn
        ruler = nil
        selection = nil
        cancelDrag()
    }

    /// Lets go of what no longer exists, for example after undo.
    public mutating func refresh(for floor: Floor) {
        let exists =
            switch selection {
            case .room(let id): floor.rooms.contains { $0.id == id }
            case .wall(let id): floor.wall(id) != nil
            case .opening(let id): floor.opening(id) != nil
            case nil: true
            }
        if !exists { selection = nil }
        cancelDrag()
    }

    // MARK: Touches

    /// - Parameter reach: how far off a finger may be, in metres.
    public mutating func tap(at point: PlanPoint, in floor: Floor, surface: SurfaceState, reach: Double) {
        if isMeasuring {
            let isSecond = ruler != nil && ruler?.end == nil
            let snapped = PlanSnapper(floor, surface).snap(
                point, from: isSecond ? ruler?.start : nil, reach: reach)
            if isSecond, (snapped.point - ruler!.start).length > 0.01 {
                ruler?.end = snapped.point
            } else {
                ruler = Ruler(start: snapped.point)
            }
            if snapped.kind != .free { snaps += 1 }
            return
        }
        switch PlanHit.find(at: point, in: floor, reach: reach) {
        case .opening(let id): selection = .opening(id)
        case .wall(let id): selection = .wall(id)
        case .room(let id): selection = .room(id)
        case nil: selection = nil
        }
    }

    /// Starts a drag if the finger is on something that can move. Otherwise the plan slides.
    public mutating func beginDrag(at point: PlanPoint, in floor: Floor, reach: Double) -> Bool {
        isSnapped = false
        if isMeasuring {
            guard let ruler, let end = ruler.end else { return false }
            let (a, b) = ((ruler.start - point).length, (end - point).length)
            guard min(a, b) < reach else { return false }
            drag = .ruler(isStart: a < b)
            return true
        }
        switch selection {
        case .wall(let id):
            guard let wall = floor.wall(id) else { return false }
            let corner = [wall.start, wall.end].min { ($0 - point).length < ($1 - point).length }!
            // On a short wall the corners must leave some of it to grab.
            if (corner - point).length < min(reach, wall.length / 3) {
                drag = .corner(corner)
            } else if PlanGeometry.distance(from: point, toSegment: wall.start, wall.end)
                < reach + wall.thickness / 2
            {
                drag = .wall(id, from: point)
            } else {
                return false
            }
        case .opening(let id):
            guard let wall = floor.wall(containing: id), let opening = floor.opening(id) else { return false }
            let along = wall.direction.dot(point - wall.start)
            let across = abs(wall.direction.cross(point - wall.start))
            guard across < reach + wall.thickness / 2, abs(along - opening.center) < opening.width / 2 + reach
            else { return false }
            drag = .opening(id, offset: along - opening.center)
        case .room, nil: return false
        }
        preview = floor
        return true
    }

    public mutating func moveDrag(to point: PlanPoint, in floor: Floor, surface: SurfaceState, reach: Double)
    {
        switch drag {
        case .wall(let id, let from):
            guard let wall = floor.wall(id) else { return }
            let normal = wall.normal(.positive)
            var distance = (normal.dot(point - from) / Self.step).rounded() * Self.step
            let level = Self.level(with: wall, moved: distance, in: floor)
            if let level { distance = level }
            var moved = floor
            guard moved.moveWall(id, by: distance) || distance == 0 else { return }
            note(snapped: level != nil)
            preview = moved
            dragDistance = distance
        case .corner(let corner):
            let (target, isSquare) = Self.square(corner, to: point, in: floor)
            var moved = floor
            guard moved.moveCorner(at: corner, to: target) else { return }
            note(snapped: isSquare)
            preview = moved
        case .opening(let id, let offset):
            guard let wall = floor.wall(containing: id) else { return }
            let center = wall.direction.dot(point - wall.start) - offset
            var moved = floor
            if moved.moveOpening(id, to: (center / Self.step).rounded() * Self.step) { preview = moved }
        case .ruler(let isStart):
            guard let ruler, let end = ruler.end else { return }
            let snapped = PlanSnapper(floor, surface).snap(
                point, from: isStart ? end : ruler.start, reach: reach / 2)
            if isStart { self.ruler?.start = snapped.point } else { self.ruler?.end = snapped.point }
            note(snapped: snapped.kind != .free)
        case nil: break
        }
    }

    /// Returns the floor to save, if the drag changed it.
    public mutating func endDrag(in floor: Floor) -> Floor? {
        let result = preview
        cancelDrag()
        return result == floor ? nil : result
    }

    public mutating func cancelDrag() {
        drag = nil
        preview = nil
        dragDistance = nil
    }

    private mutating func note(snapped: Bool) {
        if snapped, !isSnapped { snaps += 1 }
        isSnapped = snapped
    }

    // MARK: Snapping

    /// Lines a wall up with another parallel wall a few centimetres away.
    private static func level(with wall: Wall, moved distance: Double, in floor: Floor) -> Double? {
        let normal = wall.normal(.positive)
        let own = normal.dot(wall.start)
        return floor.walls.filter { abs($0.direction.cross(wall.direction)) < 1e-3 }
            .map { normal.dot($0.start) - own }
            .filter { abs($0) > 1e-3 && abs($0 - distance) < 0.04 }
            .min { abs($0 - distance) < abs($1 - distance) }
    }

    /// Moves a corner so its walls stay parallel to another wall where that is close.
    private static func square(_ corner: PlanPoint, to point: PlanPoint, in floor: Floor) -> (
        PlanPoint, Bool
    ) {
        var target = point
        var hit = false
        let own = floor.walls.filter { ($0.start - corner).length < 1e-3 || ($0.end - corner).length < 1e-3 }
        let ownIDs = Set(own.map(\.id))
        let directions = floor.walls.filter { !ownIDs.contains($0.id) }.map(\.direction)
        for wall in own.prefix(2) {
            let anchor = (wall.start - corner).length < 1e-3 ? wall.end : wall.start
            let candidates = directions.flatMap { [$0, $0.perpendicular] }.map { direction in
                anchor + direction * direction.dot(target - anchor)
            }
            if let best = candidates.min(by: { ($0 - point).length < ($1 - point).length }),
                (best - point).length < 0.05, (best - anchor).length > 0.1
            {
                target = best
                hit = true
            }
        }
        return (target, hit)
    }
}
