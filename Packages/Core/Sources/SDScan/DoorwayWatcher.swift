import Foundation
import SDCore

/// Notices when the person scanning has walked out of the room.
public struct DoorwayWatcher: Sendable {
    public struct Doorway: Sendable, Equatable {
        public var center: PlanPoint
        public var direction: PlanPoint
        public var width: Double
        public init(center: PlanPoint, direction: PlanPoint, width: Double) {
            self.center = center
            self.direction = direction.normalized
            self.width = width
        }
    }

    /// How far past the doorway counts as having left. Leaning in to look doesn't.
    private static let leftDistance = 0.6
    /// Detected doors are a little narrower than the real gap, and tracking isn't exact.
    private static let margin = 0.2

    private var last: PlanPoint?
    private var crossed: (doorway: Doorway, side: Double)?

    public init() {}

    /// Call when a new part starts.
    public mutating func reset() {
        last = nil
        crossed = nil
    }

    /// Returns true once, when the phone has gone through a doorway and moved on.
    public mutating func update(position: PlanPoint, doorways: [Doorway]) -> Bool {
        defer { last = position }
        guard let last else { return false }
        func distance(_ point: PlanPoint, _ doorway: Doorway) -> Double {
            doorway.direction.cross(point - doorway.center)
        }
        if let (doorway, side) = crossed {
            let now = distance(position, doorway) * side
            if now > Self.leftDistance {
                crossed = nil
                return true
            }
            if now < 0 { crossed = nil }  // Came back.
            return false
        }
        for doorway in doorways {
            let before = distance(last, doorway)
            let now = distance(position, doorway)
            guard before * now < 0 else { continue }
            let crossing = last + (position - last) * (before / (before - now))
            if abs(doorway.direction.dot(crossing - doorway.center)) < doorway.width / 2 + Self.margin {
                crossed = (doorway, now > 0 ? 1 : -1)
                break
            }
        }
        return false
    }
}
