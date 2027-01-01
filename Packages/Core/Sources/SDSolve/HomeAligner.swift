import Foundation
import SDCore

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

/// A wall the camera sees, from above and in world coordinates.
public struct SeenWall: Sendable, Equatable {
    public var start: PlanPoint
    public var end: PlanPoint
    /// Points to the side it is seen from.
    public var normal: PlanPoint

    public init(start: PlanPoint, end: PlanPoint, normal: PlanPoint) {
        self.start = start
        self.end = end
        self.normal = normal
    }

    public var length: Double { (end - start).length }
}

/// Lays a home over the real one.
///
/// Three ways, which add up: corners the user points at, walls the camera recognizes, and small
/// corrections while walking around. Compares with the bare walls, before plaster and tiles.
public struct HomeAligner: Sendable {
    /// One side of a room, as it is today.
    private struct Face: Sendable {
        let room: Room.ID
        let start: PlanPoint
        let direction: PlanPoint
        let length: Double
        var normal: PlanPoint { direction.perpendicular }
        func distance(_ point: PlanPoint) -> Double { normal.dot(point - start) }

        /// How much of a seen wall lies along this one, and how far off it is.
        func match(_ a: PlanPoint, _ b: PlanPoint, normal seen: PlanPoint, within reach: Double) -> Double {
            guard seen.dot(normal) > 0.97, abs(distance((a + b) / 2)) < reach else { return 0 }
            let (p, q) = (direction.dot(a - start), direction.dot(b - start))
            return max(min(max(p, q), length) - max(min(p, q), 0), 0)
        }
    }

    private let faces: [Face]
    private let outlines: [[PlanPoint]]

    public init(_ floor: Floor) {
        outlines = floor.rooms.map { floor.outline(of: $0, .centerline) }
        faces = floor.rooms.flatMap { room in
            floor.sides(of: room, .raw).flatMap { side in
                let pieces = side.edges.compactMap { edge -> ClosedRange<Double>? in
                    guard let wall = floor.wall(edge.wall), wall.kind == .solid else { return nil }
                    let ends = [wall.start, wall.end].map { side.direction.dot($0 - side.start) }.sorted()
                    let (low, high) = (max(ends[0], 0), min(ends[1], side.length))
                    return high - low > 0.05 ? low...high : nil
                }.sorted { $0.lowerBound < $1.lowerBound }
                // To the camera, walls that go straight on are one.
                let joined = pieces.reduce(into: [ClosedRange<Double>]()) { result, piece in
                    if let last = result.last, piece.lowerBound - last.upperBound < 0.3 {
                        result[result.count - 1] = last.lowerBound...max(last.upperBound, piece.upperBound)
                    } else {
                        result.append(piece)
                    }
                }
                return joined.map {
                    Face(
                        room: room.id, start: side.start + side.direction * $0.lowerBound,
                        direction: side.direction, length: $0.upperBound - $0.lowerBound)
                }
            }
        }
    }

    // MARK: By corners

    public struct CornerFit: Sendable, Equatable {
        public let frame: PlanFrame
        /// How far each corner is from where the user pointed.
        public let misfits: [Double]
        public var worst: Double { misfits.max() ?? 0 }
    }

    /// Needs two corners that are at least half a metre apart.
    public static func fit(_ corners: [(plan: PlanPoint, world: PlanPoint)]) -> CornerFit? {
        guard corners.count > 1 else { return nil }
        let count = Double(corners.count)
        let plan = corners.reduce(PlanPoint.zero) { $0 + $1.plan } / count
        let world = corners.reduce(PlanPoint.zero) { $0 + $1.world } / count
        var (along, across, spread) = (0.0, 0.0, 0.0)
        for corner in corners {
            let (p, w) = (corner.plan - plan, corner.world - world)
            along += p.dot(w)
            across += p.cross(w)
            spread = max(spread, min(p.length, w.length))
        }
        guard spread > 0.25 else { return nil }
        let angle = atan2(across, along)
        let frame = PlanFrame(origin: world - PlanFrame.turn(plan, by: angle), angle: angle)
        return CornerFit(frame: frame, misfits: corners.map { (frame.toWorld($0.plan) - $0.world).length })
    }

    // MARK: Small corrections

    public struct Correction: Sendable, Equatable {
        public let frame: PlanFrame
        /// How far the walls are from where the camera sees them, before and after.
        public let before: Double
        public let after: Double
        /// Metres of wall that agree.
        public let matched: Double
    }

    /// Moves and turns the home a little, so its walls lie on the seen ones.
    ///
    /// A wall says nothing about the direction along it, so the home doesn't move there.
    /// - Parameter reach: how far off a wall may be and still be the same one.
    public func correct(_ frame: PlanFrame, _ seen: [SeenWall], reach: Double = 0.25) -> Correction? {
        let seen = seen.filter { $0.length > 0.4 }
        guard let first = misfit(frame, seen, reach) else { return nil }
        var best = (frame: frame, misfit: first)
        for round in 0..<6 {
            guard let next = step(best.frame, seen, max(reach / Double(round + 1), 0.08)) else { break }
            guard let misfit = misfit(next, seen, reach) else { break }
            if misfit.matched < best.misfit.matched * 0.95 { break }
            best = (next, misfit)
        }
        return Correction(
            frame: best.frame, before: first.distance, after: best.misfit.distance,
            matched: best.misfit.matched)
    }

    private struct Pair {
        let normal: PlanPoint
        /// The ends of the seen wall, in plan coordinates.
        let points: [PlanPoint]
        let distances: [Double]
        let weight: Double
    }

    private func pairs(_ frame: PlanFrame, _ seen: [SeenWall], _ reach: Double) -> [Pair] {
        seen.compactMap { wall in
            let (a, b) = (frame.toPlan(wall.start), frame.toPlan(wall.end))
            let normal = PlanFrame.turn(wall.normal, by: -frame.angle)
            // Of two walls that fit, the closer one.
            let best = faces.compactMap { face -> (face: Face, overlap: Double, distance: Double)? in
                let overlap = face.match(a, b, normal: normal, within: reach)
                guard overlap > 0.3 * min(wall.length, face.length) else { return nil }
                return (face, overlap, abs(face.distance((a + b) / 2)))
            }.min { $0.distance < $1.distance }
            guard let best else { return nil }
            return Pair(
                normal: best.face.normal, points: [a, b],
                distances: [best.face.distance(a), best.face.distance(b)], weight: best.overlap)
        }
    }

    private func misfit(
        _ frame: PlanFrame, _ seen: [SeenWall], _ reach: Double
    ) -> (distance: Double, matched: Double)? {
        let pairs = pairs(frame, seen, reach)
        let matched = pairs.reduce(0) { $0 + $1.weight }
        guard matched > 0.5 else { return nil }
        let sum = pairs.reduce(0) { $0 + $1.weight * ($1.distances.map(abs).reduce(0, +) / 2) }
        return (sum / matched, matched)
    }

    /// One round of weighted least squares for a move and a turn.
    private func step(_ frame: PlanFrame, _ seen: [SeenWall], _ reach: Double) -> PlanFrame? {
        let pairs = pairs(frame, seen, reach)
        guard !pairs.isEmpty else { return nil }
        let middle = pairs.flatMap(\.points).reduce(.zero, +) / Double(pairs.count * 2)
        // Where no wall says anything, stay.
        var matrix = [[1e-3, 0, 0], [0, 1e-3, 0], [0, 0, 1e-3]]
        var right = [0.0, 0, 0]
        for pair in pairs {
            for (point, distance) in zip(pair.points, pair.distances) {
                let row = [pair.normal.x, pair.normal.y, pair.normal.dot((point - middle).perpendicular)]
                // A wall that is far off probably moved since the scan, so it counts less.
                let weight = pair.weight / max(abs(distance) / 0.03, 1)
                for i in 0..<3 {
                    right[i] -= weight * row[i] * distance
                    for j in 0..<3 { matrix[i][j] += weight * row[i] * row[j] }
                }
            }
        }
        guard let move = Self.solve(matrix, right) else { return nil }
        let turn = move[2]
        let angle = frame.angle - turn
        let shift = middle - PlanFrame.turn(middle, by: turn) + PlanPoint(x: move[0], y: move[1])
        return PlanFrame(origin: frame.origin - PlanFrame.turn(shift, by: angle), angle: angle)
    }

    private static func solve(_ matrix: [[Double]], _ right: [Double]) -> [Double]? {
        var (m, r) = (matrix, right)
        for i in 0..<3 {
            guard m[i][i] > 1e-12 else { return nil }  // Positive definite, so no pivoting.
            for j in (i + 1)..<3 {
                let factor = m[j][i] / m[i][i]
                for k in i..<3 { m[j][k] -= factor * m[i][k] }
                r[j] -= factor * r[i]
            }
        }
        for i in (0..<3).reversed() {
            for k in (i + 1)..<3 { r[i] -= m[i][k] * r[k] }
            r[i] /= m[i][i]
        }
        return r
    }

    // MARK: Recognizing the home

    public struct Guess: Sendable, Equatable {
        public let frame: PlanFrame
        /// How much of what the camera sees belongs to the home, from 0 to 1.
        public let share: Double
        /// How much better this is than the next best place, from 0 to 1. Zero for all but the best.
        public let lead: Double
        /// True when it is safe to use without asking.
        public var isClear: Bool { share > 0.8 && lead > 0.15 }
    }

    /// Finds the home from the walls around the camera, best first.
    ///
    /// Rooms look alike, and a rectangle fits both ways around, so this needs to see more than
    /// one plain room to be sure.
    public func find(_ seen: [SeenWall], camera: PlanPoint) -> [Guess] {
        let seen = seen.filter { $0.length > 0.6 }.sorted { $0.length > $1.length }
        let total = seen.reduce(0) { $0 + $1.length }
        guard seen.count >= 3 else { return [] }
        var found: [(frame: PlanFrame, score: Double, share: Double)] = []
        let sharpest = seen.prefix(6)
        for (index, a) in sharpest.enumerated() {
            for b in sharpest.dropFirst(index + 1) where abs(a.normal.cross(b.normal)) > 0.7 {
                for frame in frames(a, b) {
                    let inside = frame.toPlan(camera)
                    guard outlines.contains(where: { PlanGeometry.contains($0, inside) }) else { continue }
                    let share = share(frame, seen, total)
                    guard share > 0.5 else { continue }
                    if let same = found.firstIndex(where: { Self.isSame($0.frame, frame, at: camera) }) {
                        if share > found[same].share { found[same] = (frame, share, share) }
                    } else {
                        found.append((frame, share, share))
                    }
                }
            }
        }
        found = found.map { guess in
            guard let better = correct(guess.frame, seen, reach: 0.15) else { return guess }
            let share = share(better.frame, seen, total)
            return (better.frame, share - better.after, share)
        }.sorted { $0.score > $1.score }
        return found.indices.prefix(4).map { index in
            let next = found.count > 1 ? found[1].score : 0
            return Guess(
                frame: found[index].frame, share: found[index].share,
                lead: index == 0 ? found[0].score - next : 0)
        }
    }

    private static func isSame(_ a: PlanFrame, _ b: PlanFrame, at camera: PlanPoint) -> Bool {
        abs((a.angle - b.angle).remainder(dividingBy: 2 * .pi)) < 0.2
            && (a.toPlan(camera) - b.toPlan(camera)).length < 0.4
    }

    /// Every way two seen walls can be two walls of one room.
    private func frames(_ a: SeenWall, _ b: SeenWall) -> [PlanFrame] {
        let between = atan2(a.normal.cross(b.normal), a.normal.dot(b.normal))
        var result: [PlanFrame] = []
        for face in faces where face.length > a.length * 0.5 {
            for other in faces where other.room == face.room && other.length > b.length * 0.5 {
                let corner = atan2(face.normal.cross(other.normal), face.normal.dot(other.normal))
                guard abs((corner - between).remainder(dividingBy: 2 * .pi)) < 0.06 else { continue }
                let angle = atan2(face.normal.cross(a.normal), face.normal.dot(a.normal))
                // Where the two lines cross, here and there.
                guard
                    let here = PlanGeometry.intersection(
                        a.start, a.normal.perpendicular, b.start, b.normal.perpendicular),
                    let there = PlanGeometry.intersection(
                        face.start, face.direction, other.start, other.direction)
                else { continue }
                result.append(PlanFrame(origin: here - PlanFrame.turn(there, by: angle), angle: angle))
            }
        }
        return result
    }

    /// How much of the seen walls lies on walls of the home.
    private func share(_ frame: PlanFrame, _ seen: [SeenWall], _ total: Double) -> Double {
        seen.reduce(0) { sum, wall in
            let (a, b) = (frame.toPlan(wall.start), frame.toPlan(wall.end))
            let normal = PlanFrame.turn(wall.normal, by: -frame.angle)
            return sum + (faces.map { $0.match(a, b, normal: normal, within: 0.12) }.max() ?? 0)
        } / total
    }
}
