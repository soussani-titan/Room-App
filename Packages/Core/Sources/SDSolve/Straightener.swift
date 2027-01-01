import Foundation
import SDCore

/// Turns walls that are almost square with the home exactly square.
public enum Straightener {
    /// - Parameter tolerance: walls further off than this are meant to be slanted. Radians.
    public static func squareUp(_ floor: Floor, tolerance: Double = 5 * .pi / 180) -> Floor {
        guard !floor.walls.isEmpty else { return floor }
        let lines = WallLines(floor)
        var weight = [Double](repeating: 0, count: lines.count)
        var middle = [PlanPoint](repeating: .zero, count: lines.count)
        for (index, wall) in floor.walls.enumerated() {
            weight[lines.line[index]] += wall.length
            middle[lines.line[index]] += (wall.start + wall.end) / 2 * wall.length
        }
        guard let main = mainAngle(lines.directions, weight, tolerance: tolerance) else { return floor }
        let directions = lines.directions.map { direction -> PlanPoint in
            let angle = atan2(direction.y, direction.x)
            let square = main + ((angle - main) / (.pi / 2)).rounded() * .pi / 2
            guard abs(angle - square) <= tolerance else { return direction }
            return [cos(square), sin(square)]
        }
        let points = lines.moved { line, _ in
            (weight[line] > 0 ? middle[line] / weight[line] : .zero, directions[line])
        }
        var result = floor
        result.moveNodes(lines, to: points, openings: .stretch)
        return result
    }

    /// The angle most walls follow. Nil when they have no common direction.
    private static func mainAngle(_ directions: [PlanPoint], _ weight: [Double], tolerance: Double) -> Double?
    {
        var main: Double?
        // Slanted walls pull the first guess aside, so later rounds leave them out.
        for _ in 0..<4 {
            var (sum, total) = (PlanPoint.zero, 0.0)
            for (direction, weight) in zip(directions, weight) {
                let angle = atan2(direction.y, direction.x)
                if let main, abs((angle - main).remainder(dividingBy: .pi / 2)) > tolerance { continue }
                // Four times the angle makes all four directions of a square room count as one.
                sum += [cos(4 * angle) * weight, sin(4 * angle) * weight]
                total += weight
            }
            guard total > 0, sum.length > 0.2 * total else { return nil }
            main = atan2(sum.y, sum.x) / 4
        }
        return main
    }

    /// The furthest any wall is from square, among those that would be straightened. Radians.
    public static func worstAngle(in floor: Floor, tolerance: Double = 5 * .pi / 180) -> Double {
        let straight = squareUp(floor, tolerance: tolerance)
        return zip(floor.walls, straight.walls).map { abs(asin($0.direction.cross($1.direction))) }.max() ?? 0
    }
}
