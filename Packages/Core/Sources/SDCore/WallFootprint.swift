import Foundation

extension Wall {
    /// From the reference line to the scanned surface, as a vector.
    public func faceShift(_ side: Side, finished: Bool = false) -> PlanPoint {
        normal(side) * faceOffset(side, finished: finished)
    }
}

/// A wall's outline seen from above, with ends cut so neighbouring walls meet cleanly.
public struct WallFootprint: Sendable, Equatable {
    public struct End: Sendable, Equatable {
        public var positive: PlanPoint
        public var negative: PlanPoint
        /// The joint itself. Filling up to it closes the gap in T-junctions.
        public var node: PlanPoint

        public init(positive: PlanPoint, negative: PlanPoint, node: PlanPoint) {
            self.positive = positive
            self.negative = negative
            self.node = node
        }
    }

    public var start: End
    public var end: End

    public init(start: End, end: End) {
        self.start = start
        self.end = end
    }

    /// The part of the wall that openings can use: clear of both corners.
    public func freeRange(of wall: Wall) -> ClosedRange<Double> {
        func along(_ point: PlanPoint) -> Double { wall.direction.dot(point - wall.start) }
        let low = max(along(start.positive), along(start.negative), 0)
        let high = min(along(end.positive), along(end.negative), wall.length)
        return low...max(low, high)
    }

    /// - Parameter finished: includes the planned plaster and tile.
    public static func all(in floor: Floor, finished: Bool = false) -> [Wall.ID: WallFootprint] {
        let walls = floor.walls.filter { $0.kind == .solid && $0.length > PlanGeometry.tolerance }
        var result: [Wall.ID: WallFootprint] = [:]
        for wall in walls {
            result[wall.id] = WallFootprint(
                start: square(wall, at: wall.start, finished), end: square(wall, at: wall.end, finished))
        }

        struct Arm {
            let wall: Wall
            let leavesFromStart: Bool
            var direction: PlanPoint { leavesFromStart ? wall.direction : -wall.direction }
            /// Side reached by turning from +x towards +y.
            var turningSide: Wall.Side { leavesFromStart ? .positive : .negative }
            var otherSide: Wall.Side { leavesFromStart ? .negative : .positive }
        }
        var nodes: [(point: PlanPoint, arms: [Arm])] = []
        for wall in walls {
            for (point, isStart) in [(wall.start, true), (wall.end, false)] {
                let arm = Arm(wall: wall, leavesFromStart: isStart)
                if let index = nodes.firstIndex(where: { ($0.point - point).length < 1e-3 }) {
                    nodes[index].arms.append(arm)
                } else {
                    nodes.append((point, [arm]))
                }
            }
        }

        for (point, arms) in nodes where arms.count > 1 {
            let sorted = arms.sorted {
                atan2($0.direction.y, $0.direction.x) < atan2($1.direction.y, $1.direction.x)
            }
            for (index, arm) in sorted.enumerated() {
                let next = sorted[(index + 1) % sorted.count]
                let limit = 4 * max(arm.wall.thickness, next.wall.thickness)
                guard
                    let corner = PlanGeometry.intersection(
                        point + arm.wall.faceShift(arm.turningSide, finished: finished), arm.direction,
                        point + next.wall.faceShift(next.otherSide, finished: finished), next.direction),
                    (corner - point).length < limit  // Very sharp corners stay square instead of spiking.
                else { continue }
                result[arm.wall.id]?.set(corner, side: arm.turningSide, atStart: arm.leavesFromStart)
                result[next.wall.id]?.set(corner, side: next.otherSide, atStart: next.leavesFromStart)
            }
        }
        return result
    }

    private static func square(_ wall: Wall, at point: PlanPoint, _ finished: Bool) -> End {
        End(
            positive: point + wall.faceShift(.positive, finished: finished),
            negative: point + wall.faceShift(.negative, finished: finished), node: point)
    }

    private mutating func set(_ corner: PlanPoint, side: Wall.Side, atStart: Bool) {
        switch (atStart, side) {
        case (true, .positive): start.positive = corner
        case (true, .negative): start.negative = corner
        case (false, .positive): end.positive = corner
        case (false, .negative): end.negative = corner
        }
    }
}
