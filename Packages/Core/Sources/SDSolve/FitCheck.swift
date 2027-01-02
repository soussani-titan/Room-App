import Foundation
import SDCore

/// Something that should stand on the real floor, seen from above and in world coordinates.
public struct FitBox: Sendable, Equatable {
    public var center: PlanPoint
    /// Of its front, like furniture: zero looks along +y.
    public var angle: Double
    /// Width, height and depth.
    public var size: SIMD3<Double>
    /// Of its lower edge above the floor, for what hangs on a wall.
    public var elevation: Double

    public init(center: PlanPoint, angle: Double, size: SIMD3<Double>, elevation: Double = 0) {
        self.center = center
        self.angle = angle
        self.size = size
        self.elevation = elevation
    }

    /// The same space taken up by something turned by quarters.
    public func turned(quarters: Int) -> FitBox {
        var box = self
        box.angle += Double(quarters) * .pi / 2
        if !quarters.isMultiple(of: 2) { box.size = [size.z, size.y, size.x] }
        return box
    }

    public var front: PlanPoint { [-sin(angle), cos(angle)] }
    /// To the right for someone who looks at its front.
    public var along: PlanPoint { [cos(angle), sin(angle)] }

    private static func angle(facing normal: PlanPoint) -> Double { atan2(-normal.x, normal.y) }

    /// Puts its back against a real wall close by, and its side against another one in a corner.
    /// Away from walls it only takes their direction. Without any, it stays as it is.
    public func snapped(to walls: [SeenWall], reach: Double = 0.3) -> FitBox {
        var box = self
        let back = walls.filter { wall in
            let way = wall.normal.dot(center - wall.start)
            return way > -0.15 && way < size.z / 2 + reach && wall.isBeside(center, by: size.x / 2)
        }.min { $0.normal.dot(center - $0.start) < $1.normal.dot(center - $1.start) }
        guard let back else {
            guard let long = walls.max(by: { $0.length < $1.length }) else { return self }
            let base = Self.angle(facing: long.normal)
            let quarter = Double.pi / 2
            box.angle = base + ((angle - base) / quarter).rounded() * quarter
            return box
        }
        box.angle = Self.angle(facing: back.normal)
        box.center += back.normal * (size.z / 2 + 0.01 - back.normal.dot(center - back.start))
        let sides = walls.filter { wall in
            abs(wall.normal.dot(box.along)) > 0.9 && wall.isBeside(box.center, by: size.z / 2)
        }.map { wall in (wall, wall.normal.dot(box.center - wall.start) - size.x / 2) }
        if let (wall, space) = sides.filter({ $0.1 > -size.x / 2 - 0.15 && $0.1 < 0.15 }).min(by: {
            $0.1 < $1.1
        }) {
            box.center += wall.normal * (0.01 - space)
        }
        return box
    }
}

extension SeenWall {
    /// Its ends are only as far as the camera has seen.
    fileprivate func isBeside(_ point: PlanPoint, by margin: Double) -> Bool {
        let way = end - start
        guard way.length > 0.01 else { return false }
        let place = way.normalized.dot(point - start)
        return place > -margin && place < way.length + margin
    }
}

/// Compares a box with the surfaces LiDAR has found around it.
public struct FitCheck: Sendable {
    public struct Result: Sendable, Equatable {
        public enum Verdict: Sendable, Equatable {
            /// Too little of the spot has been seen to tell.
            case unseen
            case fits
            /// Not wide, deep or high enough, whatever you move. The value is what is there.
            case tooWide(Double)
            case tooDeep(Double)
            case tooHigh(Double)
            /// It fits a little further along, to the front or both.
            case movesTo(FitBox)
            case blocked
        }

        public var verdict: Verdict
        /// Free space beside it, up to where the check looks. Nil when there is nothing that close.
        /// Left and right are those of someone who looks at its front.
        public var left: Double?
        public var right: Double?
        public var behind: Double?
        public var inFront: Double?
        public var above: Double?
        /// How much of the floor below it has been seen, from 0 to 1.
        public var seen: Double

        public var fits: Bool { verdict == .fits }
    }

    /// How far around the box the check looks.
    public static let reach = 1.5
    /// LiDAR surfaces are off by a few centimetres, so that much may touch.
    public static let margin = 0.03
    /// Skirting boards, door sills and rugs don't count.
    private static let lowest = 0.07
    /// Between two points on a surface.
    private static let step = 0.03
    /// Single points can be wrong.
    private static let proof = 4

    private let points: [SIMD3<Double>]
    private let ground: Double

    /// - Parameters:
    ///   - triangles: corners of the surfaces around, three for each.
    ///   - ground: the height of the floor.
    public init(triangles: [SIMD3<Double>], ground: Double, around box: FitBox) {
        self.ground = ground
        let far = PlanPoint(x: box.size.x, y: box.size.z).length / 2 + Self.reach
        let (low, high) = (ground - 0.1, ground + 3.5)
        var points: [SIMD3<Double>] = []
        func add(_ point: SIMD3<Double>) {
            let way = PlanPoint(x: point.x, y: point.z) - box.center
            if point.y > low, point.y < high, way.dot(way) < far * far { points.append(point) }
        }
        for index in stride(from: 0, to: triangles.count - 2, by: 3) {
            let (a, b, c) = (triangles[index], triangles[index + 1], triangles[index + 2])
            let (least, most) = (pointwiseMin(a, pointwiseMin(b, c)), pointwiseMax(a, pointwiseMax(b, c)))
            guard least.x < box.center.x + far, most.x > box.center.x - far,
                least.z < box.center.y + far, most.z > box.center.y - far
            else { continue }
            let sides = [b - a, c - a, c - b].map { ($0 * $0).sum().squareRoot() }
            let count = min(max(Int((sides.max()! / Self.step).rounded(.up)), 1), 400)
            for i in 0...count {
                for j in 0...(count - i) {
                    add(a + (b - a) * (Double(i) / Double(count)) + (c - a) * (Double(j) / Double(count)))
                }
            }
        }
        self.points = points
    }

    public func check(_ box: FitBox) -> Result {
        let local = localPoints(box)
        let half = box.size / 2
        let margin = Self.margin
        func isBetween(_ value: Double, _ limit: Double) -> Bool { abs(value) < Self.inner(limit) }
        let solid = local.filter { $0.y > lowest(box) }
        let level = solid.filter { $0.y < box.size.y - margin }
        /// The space on one side, from points in front of that side.
        func space(_ distances: [Double]) -> Double? {
            let near = distances.filter { $0 > -margin && $0 < Self.reach }.sorted()
            return near.count < Self.proof ? nil : max(near[Self.proof - 1], 0)
        }
        let inRow = level.filter { isBetween($0.z, half.z) }
        let inColumn = level.filter { isBetween($0.x, half.x) }
        let below = solid.filter { isBetween($0.x, half.x) && isBetween($0.z, half.z) }
        var result = Result(
            verdict: .fits, left: space(inRow.map { -$0.x - half.x }),
            right: space(inRow.map { $0.x - half.x }),
            behind: space(inColumn.map { -$0.z - half.z }), inFront: space(inColumn.map { $0.z - half.z }),
            above: space(below.map { $0.y - box.size.y }), seen: seen(local, half, box.size.y))
        let inside = below.filter { $0.y < box.size.y - margin }
        if inside.count >= Self.proof {
            result.verdict = reason(box, local, level, inside.map(\.y))
        } else if result.seen < 0.6 {
            result.verdict = .unseen
        }
        return result
    }

    /// Half a size without what may touch. Thin things keep half of theirs.
    private static func inner(_ half: Double) -> Double { max(half - margin, half / 2) }

    /// Where the box begins, and where skirting boards and sills end.
    private func lowest(_ box: FitBox) -> Double { max(Self.lowest - box.elevation, Self.margin - 0.02) }

    /// x along the box, y above its lower edge, z to its front.
    private func localPoints(_ box: FitBox) -> [SIMD3<Double>] {
        let (along, front) = (box.along, box.front)
        return points.map { point in
            let way = PlanPoint(x: point.x, y: point.z) - box.center
            return [along.dot(way), point.y - ground - box.elevation, front.dot(way)]
        }
    }

    /// The floor below it, or something that stands on it, in squares of 10 cm.
    private func seen(_ local: [SIMD3<Double>], _ half: SIMD3<Double>, _ height: Double) -> Double {
        let (columns, rows) = (max(Int(half.x * 20), 1), max(Int(half.z * 20), 1))
        var squares = Set<Int>()
        for point in local where abs(point.x) < half.x && abs(point.z) < half.z && point.y < height {
            let column = min(Int((point.x + half.x) / (2 * half.x) * Double(columns)), columns - 1)
            let row = min(Int((point.z + half.z) / (2 * half.z) * Double(rows)), rows - 1)
            squares.insert(column * rows + row)
        }
        return Double(squares.count) / Double(columns * rows)
    }

    /// - Parameter level: what is as high as the box, in its own directions.
    private func reason(
        _ box: FitBox, _ local: [SIMD3<Double>], _ level: [SIMD3<Double>], _ heights: [Double]
    ) -> Result.Verdict {
        // A beam or a sloped ceiling, and nothing below.
        let limit = heights.sorted()[Self.proof - 1]
        if limit + box.elevation > 1, limit > box.size.y * 0.5 { return .tooHigh(limit) }
        if let moved = free(box, local) { return .movesTo(moved) }
        /// Between what is on both sides of the middle. Infinite where nothing has been seen.
        func room(_ places: [Double]) -> ClosedRange<Double> {
            func end(_ distances: [Double]) -> Double {
                let near = distances.sorted()
                return near.count < Self.proof ? .infinity : near[Self.proof - 1]
            }
            return -end(places.filter { $0 <= 0 }.map(-))...end(places.filter { $0 > 0 })
        }
        func isIn(_ place: Double, _ range: ClosedRange<Double>, _ half: Double) -> Bool {
            abs(place) < Self.inner(half) && place > range.lowerBound + Self.margin
                && place < range.upperBound - Self.margin
        }
        // A wall across the box would count as an end of its depth as well. So each way is measured
        // only as far as the other one is free.
        let strip = min(0.15, box.size.x / 2, box.size.z / 2)
        let across = room(level.filter { abs($0.z) < strip }.map(\.x))
        let along = room(level.filter { abs($0.x) < strip }.map(\.z))
        let wide = room(level.filter { isIn($0.z, along, box.size.z / 2) }.map(\.x))
        let deep = room(level.filter { isIn($0.x, across, box.size.x / 2) }.map(\.z))
        let (width, depth) = (wide.upperBound - wide.lowerBound, deep.upperBound - deep.lowerBound)
        if width < box.size.x - Self.margin { return .tooWide(width) }
        if depth < box.size.z - Self.margin { return .tooDeep(depth) }
        return .blocked
    }

    /// The closest free place up to 60 cm away.
    private func free(_ box: FitBox, _ local: [SIMD3<Double>]) -> FitBox? {
        let (wide, deep) = (Self.inner(box.size.x / 2), Self.inner(box.size.z / 2))
        let solid = local.filter { $0.y > lowest(box) && $0.y < box.size.y - Self.margin }
        var shifts: [PlanPoint] = []
        for x in stride(from: -0.6, through: 0.6, by: 0.04) {
            for y in stride(from: -0.6, through: 0.6, by: 0.04) { shifts.append([x, y]) }
        }
        shifts.sort { $0.dot($0) < $1.dot($1) }
        let free = shifts.first { shift in
            // Behind a wall it would be free as well, but nobody has seen that.
            let moved = local.lazy.map { $0 - [shift.x, 0, shift.y] }
            var hits = 0
            for point in solid where abs(point.x - shift.x) < wide && abs(point.z - shift.y) < deep {
                hits += 1
                if hits >= Self.proof { return false }
            }
            return seen(Array(moved), box.size / 2, box.size.y) > 0.6
        }
        return free.map { shift in
            var box = box
            box.center += box.along * shift.x + box.front * shift.y
            return box
        }
    }
}
