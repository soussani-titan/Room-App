import Foundation
import SDCore

extension Wall {
    /// From the reference line to the scanned surface, as a vector.
    func faceShift(_ side: Side) -> PlanPoint { normal(side) * faceOffset(side, finished: false) }
}

/// A wall's outline seen from above, with ends cut so neighbouring walls meet cleanly.
struct WallFootprint: Equatable {
    struct End: Equatable {
        var positive: PlanPoint
        var negative: PlanPoint
        /// The joint itself. Filling up to it closes the gap in T-junctions.
        var node: PlanPoint
    }

    var start: End
    var end: End

    static func all(in floor: Floor) -> [Wall.ID: WallFootprint] {
        let walls = floor.walls.filter { $0.kind == .solid && $0.length > PlanGeometry.tolerance }
        var result: [Wall.ID: WallFootprint] = [:]
        for wall in walls {
            result[wall.id] = WallFootprint(
                start: square(wall, at: wall.start), end: square(wall, at: wall.end))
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
                        point + arm.wall.faceShift(arm.turningSide), arm.direction,
                        point + next.wall.faceShift(next.otherSide), next.direction),
                    (corner - point).length < limit  // Very sharp corners stay square instead of spiking.
                else { continue }
                result[arm.wall.id]?.set(corner, side: arm.turningSide, atStart: arm.leavesFromStart)
                result[next.wall.id]?.set(corner, side: next.otherSide, atStart: next.leavesFromStart)
            }
        }
        return result
    }

    private static func square(_ wall: Wall, at point: PlanPoint) -> End {
        End(
            positive: point + wall.faceShift(.positive), negative: point + wall.faceShift(.negative),
            node: point)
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
