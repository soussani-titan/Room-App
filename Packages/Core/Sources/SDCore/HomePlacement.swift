import Foundation

/// Where a home is in the coordinates of a camera session.
public struct HomePlacement: Codable, Sendable, Equatable {
    public var frame: PlanFrame
    /// World height of the plan's elevation zero.
    public var ground: Double

    public init(frame: PlanFrame, ground: Double) {
        self.frame = frame
        self.ground = ground
    }

    public func toWorld(_ point: SIMD3<Double>) -> SIMD3<Double> {
        let flat = frame.toWorld([point.x, point.z])
        return [flat.x, point.y + ground, flat.y]
    }

    public func toPlan(_ point: SIMD3<Double>) -> SIMD3<Double> {
        let flat = frame.toPlan([point.x, point.z])
        return [flat.x, point.y - ground, flat.y]
    }

    /// Without the move, for directions.
    public func directionToPlan(_ direction: SIMD3<Double>) -> SIMD3<Double> {
        let flat = PlanFrame.turn([direction.x, direction.z], by: -frame.angle)
        return [flat.x, direction.y, flat.y]
    }
}
