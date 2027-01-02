import Foundation
import SDCore
import SDParametric

/// A film of the home: one calm shot of every room, as in the film of an estate agent. In each, the
/// camera glides towards the middle of the room and turns a little.
public struct Tour: Sendable {
    public struct Shot: Sendable {
        public let floor: Floor.ID
        public let room: Room.ID
        public let name: String
        let start: Photo.View
        /// How far the camera moves over the floor.
        let way: PlanPoint
        /// How far it turns, in radians.
        let turn: Double

        /// - Parameter share: 0 at the start of the shot, 1 at its end.
        public func view(at share: Double) -> Photo.View {
            // Starts and stops gently, but never quite stands still.
            let share = min(max(share, 0), 1)
            let eased = 0.4 * share + 0.6 * share * share * (3 - 2 * share)
            var view = start
            view.eye += SIMD3(way.x, 0, way.y) * eased
            view.heading += turn * (eased - 0.5)
            return view
        }
    }

    public let shots: [Shot]
    public let secondsPerShot: Double

    public var duration: Double { Double(shots.count) * secondsPerShot }

    public init(_ project: Project, _ rooms: [(floor: Floor, room: Room)], secondsPerShot: Double = 6) {
        self.secondsPerShot = secondsPerShot
        shots = rooms.enumerated().compactMap { index, place in
            Self.shot(of: place.room, on: place.floor, in: project, turnsRight: index.isMultiple(of: 2))
        }
    }

    /// What one sees at a time of the film.
    public func view(at seconds: Double) -> (shot: Shot, view: Photo.View)? {
        guard !shots.isEmpty else { return nil }
        let index = min(max(Int(seconds / secondsPerShot), 0), shots.count - 1)
        return (shots[index], shots[index].view(at: seconds / secondsPerShot - Double(index)))
    }

    private static func shot(
        of room: Room, on floor: Floor, in project: Project, turnsRight: Bool
    ) -> Shot? {
        guard var view = Photo.View(of: room, on: floor, in: project) else { return nil }
        view.fieldOfView = 52
        let outline = floor.outline(of: room)
        let base = floor.elevation + room.floorBuildUp
        let eye = view.eye.y - base
        // It may float over a coffee table, but not through a wardrobe or a lamp.
        let obstacles = project.items.filter {
            $0.floor == floor.id && !$0.isHidden && $0.heights.upperBound > eye - 0.3
                && $0.heights.lowerBound < eye + 0.2
        }
        func isFree(_ point: PlanPoint) -> Bool {
            PlanGeometry.contains(outline, point)
                && zip(outline, outline.dropFirst() + outline.prefix(1)).allSatisfy {
                    PlanGeometry.distance(from: point, toSegment: $0, $1) > 0.3
                } && !obstacles.contains { $0.contains(point, margin: 0.3) }
        }
        let place: PlanPoint = [view.eye.x, view.eye.z]
        let ahead: PlanPoint = [sin(view.heading), -cos(view.heading)]
        // Something to look at has to be left in front.
        let free = stride(from: 0.1, through: 2.6, by: 0.1).prefix { isFree(place + ahead * $0) }.last ?? 0
        let length = min(max(free - 1, 0), 1.3)
        // Where there is no way ahead, the camera turns more.
        let turn = length > 0.5 ? 0.3 : 0.5
        return Shot(
            floor: floor.id, room: room.id, name: room.name, start: view, way: ahead * length,
            turn: turnsRight ? turn : -turn)
    }
}
