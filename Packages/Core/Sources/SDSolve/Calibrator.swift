import Foundation
import SDCore

/// Fits a floor to distances measured by hand.
///
/// A scan gets the size of each room roughly right, but every wall is off by its own amount.
/// So walls move one by one, along their normals. Measured distances are met almost exactly;
/// everything else stays as close to the scanned sizes as it can. Rooms next to a corrected
/// one keep their size and slide along with it.
public struct Calibrator: Sendable {
    public struct Result: Sendable, Equatable {
        public var floor: Floor
        public var fits: [Fit]
        /// The size correction applied to unmeasured lengths, 1 for none.
        public var scale: Double

        /// How far the scan was off where it was checked: root mean square, in metres.
        public var typicalScanError: Double {
            guard !fits.isEmpty else { return 0 }
            return (fits.reduce(0) { $0 + pow($1.measured - $1.scanned, 2) } / Double(fits.count))
                .squareRoot()
        }
        public var largestMisfit: Double { fits.map { abs($0.misfit) }.max() ?? 0 }
    }

    public struct Fit: Sendable, Equatable, Identifiable {
        public let id: TapeMeasure.ID
        public var measured: Double
        /// Before any fitting.
        public var scanned: Double
        /// After fitting. Differs from `measured` only when measurements contradict each other.
        public var fitted: Double
        public var misfit: Double { fitted - measured }
        /// Leaving this one out lets the others agree, so it is probably a typo.
        public var isSuspect = false
    }

    /// Standard deviations, in metres.
    private enum Spread {
        static let tape = 0.003
        static let calliper = 0.002
        /// A scanned length, plus a part that grows with the length.
        static let scan = 0.012
        static let scanPerMetre = 0.004
        /// Where an open zone ends is a matter of taste.
        static let openEnd = 0.1
        static let thickness = 0.02
        static let fixed = 0.0003
        /// Only stops the home from floating away.
        static let anchor = 2.0
    }

    /// Measurements further apart than this contradict each other.
    public static let conflict = 0.01

    public init() {}

    public func fit(_ floor: Floor) -> Result {
        let scan = Self.beforeFitting(floor)
        let known = floor.measurements.filter { scan.distance(of: $0.target) != nil }
        var result = solve(scan, known)
        if result.largestMisfit > Self.conflict, known.count > 1 {
            // Whoever's absence brings peace caused the trouble.
            let without = known.map { left in
                solve(scan, known.filter { $0.id != left.id }).largestMisfit
            }
            if let best = without.indices.min(by: { without[$0] < without[$1] }),
                without[best] < result.largestMisfit / 3,
                without.indices.allSatisfy({ $0 == best || without[$0] > without[best] * 2 + 0.001 }),
                let index = result.fits.firstIndex(where: { $0.id == known[best].id })
            {
                result.fits[index].isSuspect = true
            }
        }
        result.floor.measurements = known
        if known.isEmpty {
            result.floor.unfittedWalls = nil
        } else {
            result.floor.unfittedWalls = Dictionary(
                uniqueKeysWithValues: scan.walls.map { ($0.id, WallPosition($0)) })
        }
        return result
    }

    /// The floor as it was before measurements were applied.
    public static func beforeFitting(_ floor: Floor) -> Floor {
        guard let old = floor.unfittedWalls, floor.walls.allSatisfy({ old[$0.id] != nil }) else {
            return floor
        }
        var result = floor
        for index in result.walls.indices {
            let now = result.walls[index]
            guard let position = old[now.id] else { continue }
            result.walls[index].start = position.start
            result.walls[index].end = position.end
            result.walls[index].thickness = position.thickness
            result.walls[index].shift = position.shift
            guard now.length > 0 else { continue }
            for opening in now.openings.indices {
                result.walls[index].openings[opening].center *= result.walls[index].length / now.length
            }
        }
        return result
    }

    // MARK: Solving

    private func solve(_ scan: Floor, _ measurements: [TapeMeasure]) -> Result {
        let scale = Self.scale(scan, measurements)
        var floor = scan
        // With straight walls one pass is exact. Corners of three or more slanted walls take a few.
        for _ in 0..<3 {
            guard let moved = Self.step(from: floor, scan: scan, measurements, scale: scale) else { break }
            floor = moved
        }
        let fits = measurements.map { measurement in
            Fit(
                id: measurement.id, measured: measurement.distance,
                scanned: scan.distance(of: measurement.target) ?? 0,
                fitted: floor.distance(of: measurement.target) ?? 0)
        }
        return Result(floor: floor, fits: fits, scale: scale)
    }

    /// Long measurements that all say the scan is too small or too large by the same share mean
    /// the scan's scale is off. Anything less clear stays with the walls.
    private static func scale(_ scan: Floor, _ measurements: [TapeMeasure]) -> Double {
        var (top, bottom) = (0.0, 0.0)
        var long: [(scanned: Double, measured: Double)] = []
        for measurement in measurements {
            guard case .side = measurement.target, let scanned = scan.distance(of: measurement.target),
                scanned > 2.5
            else { continue }
            long.append((scanned, measurement.distance))
            top += scanned * measurement.distance
            bottom += scanned * scanned
        }
        guard long.count >= 3 else { return 1 }
        let scale = top / bottom
        let spread =
            (long.reduce(0) { $0 + pow($1.measured - scale * $1.scanned, 2) } / Double(long.count - 1))
            .squareRoot()
        let uncertainty = spread / bottom.squareRoot()
        guard abs(scale - 1) > 3 * uncertainty, uncertainty < 0.002, abs(scale - 1) < 0.05 else { return 1 }
        return scale
    }

    private static func step(
        from floor: Floor, scan: Floor, _ measurements: [TapeMeasure], scale: Double
    ) -> Floor? {
        // One unknown per side of each room: how far it moves towards the room.
        let sides = floor.rooms.flatMap { floor.sides(of: $0) }
        guard !sides.isEmpty else { return nil }
        var unknown: [Room.Edge: Int] = [:]
        for (index, side) in sides.enumerated() {
            for edge in side.edges where unknown[edge] == nil { unknown[edge] = index }
        }
        var equations = LeastSquares(count: sides.count)
        for index in sides.indices { equations.add([(index, 1)], equals: 0, spread: Spread.anchor) }

        for room in floor.rooms {
            let own = floor.sides(of: room)
            let scanned = scan.rooms.first { $0.id == room.id }.map { scan.sides(of: $0) } ?? []
            guard own.count == scanned.count else { return nil }
            for (index, side) in own.enumerated() {
                let before = own[(index + own.count - 1) % own.count]
                let after = own[(index + 1) % own.count]
                guard let me = unknown[side.edges[0]], let previous = unknown[before.edges[0]],
                    let next = unknown[after.edges[0]]
                else { continue }
                let change =
                    lengthChange(of: side, me, meeting: after, next, sign: 1)
                    + lengthChange(of: side, me, meeting: before, previous, sign: -1)
                guard !change.isEmpty else { continue }
                if let measured = measurements.first(where: {
                    guard case .side(let wall, let face) = $0.target else { return false }
                    return side.edges.contains(.init(wall: wall, side: face))
                }) {
                    equations.add(change, equals: measured.distance - side.length, spread: Spread.tape)
                    continue
                }
                let length = scanned[index].length
                let isVague = [before, after].contains { end in
                    end.edges.allSatisfy { floor.wall($0.wall)?.kind == .open }
                }
                equations.add(
                    change, equals: length * scale - side.length,
                    spread: (isVague ? Spread.openEnd : Spread.scan) + Spread.scanPerMetre * length)
            }
        }

        var linked: Set<[Int]> = []
        for wall in floor.walls {
            guard let a = unknown[.init(wall: wall.id, side: .positive)],
                let b = unknown[.init(wall: wall.id, side: .negative)], a != b
            else { continue }
            if wall.kind == .open {
                equations.add([(a, 1), (b, 1)], equals: 0, spread: Spread.fixed)
            } else if let measured = measurements.first(where: { $0.target == .thickness(wall.id) }) {
                equations.add(
                    [(a, 1), (b, 1)], equals: measured.distance - wall.thickness, spread: Spread.calliper)
            } else if linked.insert([min(a, b), max(a, b)]).inserted {
                let thickness = scan.wall(wall.id)?.thickness ?? wall.thickness
                equations.add(
                    [(a, 1), (b, 1)], equals: thickness - wall.thickness, spread: Spread.thickness)
            }
        }
        guard let moves = equations.solution(), moves.allSatisfy(\.isFinite) else { return nil }
        return apply(moves, unknown: unknown, to: floor, measurements)
    }

    /// How a side's length reacts when it or its neighbour moves towards the room.
    private static func lengthChange(
        of side: RoomSide, _ me: Int, meeting other: RoomSide, _ neighbour: Int, sign: Double
    ) -> [(Int, Double)] {
        let along = other.inward.dot(side.direction)
        guard abs(along) > PlanGeometry.straight else { return [] }
        return [(neighbour, sign / along), (me, -sign * other.inward.dot(side.inward) / along)]
    }

    private static func apply(
        _ moves: [Double], unknown: [Room.Edge: Int], to floor: Floor, _ measurements: [TapeMeasure]
    ) -> Floor {
        var floor = floor
        let lines = WallLines(floor)
        var towards: [(middle: Double, thicker: Double)] = []
        var total = [Double](repeating: 0, count: lines.count)
        var weight = total
        for (index, wall) in floor.walls.enumerated() {
            let positive = unknown[.init(wall: wall.id, side: .positive)].map { moves[$0] }
            let negative = unknown[.init(wall: wall.id, side: .negative)].map { moves[$0] }
            let thickness = measurements.first { $0.target == .thickness(wall.id) }?.distance
            let move: (middle: Double, thicker: Double)
            switch (positive, negative) {
            case (let a?, let b?): move = ((a - b) / 2, a + b)
            case (let a?, nil):  // Seen from one side: the far face follows.
                let thicker = (thickness ?? wall.thickness) - wall.thickness
                move = (a - thicker / 2, thicker)
            case (nil, let b?):
                let thicker = (thickness ?? wall.thickness) - wall.thickness
                move = (thicker / 2 - b, thicker)
            case (nil, nil): move = (0, 0)
            }
            towards.append(move)
            let sign: Double = wall.direction.dot(lines.directions[lines.line[index]]) < 0 ? -1 : 1
            total[lines.line[index]] += sign * move.middle * wall.length
            weight[lines.line[index]] += wall.length
        }
        let shifts = zip(total, weight).map { $1 > 0 ? $0 / $1 : 0 }
        let points = lines.moved { line, node in
            (node + lines.directions[line].perpendicular * shifts[line], lines.directions[line])
        }
        for index in floor.walls.indices where floor.walls[index].kind == .solid {
            let line = lines.line[index]
            let sign: Double = floor.walls[index].direction.dot(lines.directions[line]) < 0 ? -1 : 1
            floor.walls[index].shift += towards[index].middle - sign * shifts[line]
            floor.walls[index].thickness = max(
                floor.walls[index].thickness + towards[index].thicker, SharedLines.thinnestWall / 2)
        }
        floor.moveNodes(lines, to: points, openings: .stretch)
        return floor
    }
}

/// Weighted linear equations, solved by Cholesky factorisation of the normal equations.
struct LeastSquares {
    private let count: Int
    private var matrix: [Double]
    private var right: [Double]

    init(count: Int) {
        self.count = count
        matrix = Array(repeating: 0, count: count * count)
        right = Array(repeating: 0, count: count)
    }

    mutating func add(_ terms: [(Int, Double)], equals value: Double, spread: Double) {
        let weight = 1 / (spread * spread)
        for (row, a) in terms {
            right[row] += weight * a * value
            for (column, b) in terms { matrix[row * count + column] += weight * a * b }
        }
    }

    func solution() -> [Double]? {
        var lower = matrix
        for column in 0..<count {
            for row in column..<count {
                var sum = lower[row * count + column]
                for k in 0..<column { sum -= lower[row * count + k] * lower[column * count + k] }
                if row == column {
                    guard sum > 0 else { return nil }
                    lower[row * count + column] = sum.squareRoot()
                } else {
                    lower[row * count + column] = sum / lower[column * count + column]
                }
            }
        }
        var result = right
        for row in 0..<count {
            for k in 0..<row { result[row] -= lower[row * count + k] * result[k] }
            result[row] /= lower[row * count + row]
        }
        for row in (0..<count).reversed() {
            for k in (row + 1)..<max(count, row + 1) { result[row] -= lower[k * count + row] * result[k] }
            result[row] /= lower[row * count + row]
        }
        return result
    }
}
