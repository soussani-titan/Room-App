import Foundation
import SDCore

/// Takes triangles away where one misses them least.
///
/// This is edge collapse with quadric error metrics (Garland and Heckbert, 1997): every corner
/// remembers the planes around it, and the edge goes first whose loss moves the surface least.
enum Simplifier {
    static func area(_ part: RawModel.Part) -> Double {
        var sum = 0.0
        for start in stride(from: 0, to: part.triangles.count - 2, by: 3) {
            let a = part.points[Int(part.triangles[start])]
            let b = part.points[Int(part.triangles[start + 1])]
            let c = part.points[Int(part.triangles[start + 2])]
            sum += length(cross(b - a, c - a)) / 2
        }
        return sum
    }

    /// Joins corners that are in the same place, and leaves out triangles without a surface.
    static func welded(_ part: RawModel.Part, within distance: Double) -> RawModel.Part {
        struct Cell: Hashable { let x, y, z: Int64 }
        var known: [Cell: UInt32] = [:]
        var points: [SIMD3<Double>] = []
        var numbers = [UInt32](repeating: 0, count: part.points.count)
        for (index, point) in part.points.enumerated() {
            let place = (point / max(distance, 1e-12)).rounded(.toNearestOrEven)
            guard abs(place.x) < 1e15, abs(place.y) < 1e15, abs(place.z) < 1e15 else { continue }
            let cell = Cell(x: Int64(place.x), y: Int64(place.y), z: Int64(place.z))
            if let number = known[cell] {
                numbers[index] = number
            } else {
                numbers[index] = UInt32(points.count)
                known[cell] = numbers[index]
                points.append(point)
            }
        }
        var triangles: [UInt32] = []
        triangles.reserveCapacity(part.triangles.count)
        for start in stride(from: 0, to: part.triangles.count - 2, by: 3) {
            let corners = (0..<3).map { Int(part.triangles[start + $0]) }
            guard corners.allSatisfy({ $0 < numbers.count }) else { continue }
            let (a, b, c) = (numbers[corners[0]], numbers[corners[1]], numbers[corners[2]])
            if a != b, b != c, a != c { triangles += [a, b, c] }
        }
        return .init(finish: part.finish, points: points, triangles: triangles)
    }

    static func simplified(_ part: RawModel.Part, to target: Int) -> RawModel.Part {
        guard part.triangles.count / 3 > target else { return part }
        var work = Work(part)
        work.run(until: target)
        return work.result(part.finish)
    }

    /// The sum of squared distances to planes, as a function of the place.
    private struct Quadric {
        /// xx, yy, zz and xy, xz, yz.
        var squares = SIMD3<Double>.zero
        var mixed = SIMD3<Double>.zero
        var linear = SIMD3<Double>.zero
        var constant = 0.0

        init() {}

        init(normal: SIMD3<Double>, through point: SIMD3<Double>, weight: Double) {
            let distance = -(normal * point).sum()
            squares = normal * normal * weight
            mixed = SIMD3(normal.x * normal.y, normal.x * normal.z, normal.y * normal.z) * weight
            linear = normal * (distance * weight)
            constant = distance * distance * weight
        }

        static func + (a: Self, b: Self) -> Self {
            var sum = a
            sum.squares += b.squares
            sum.mixed += b.mixed
            sum.linear += b.linear
            sum.constant += b.constant
            return sum
        }

        func error(at p: SIMD3<Double>) -> Double {
            let pairs = SIMD3(p.x * p.y, p.x * p.z, p.y * p.z)
            let second = (squares * p * p).sum() + 2 * (mixed * pairs).sum()
            return max(second + 2 * (linear * p).sum() + constant, 0)
        }
    }

    private struct Edge {
        let cost: Double
        let a, b: Int32
        /// The edge counts only while both corners are as they were.
        let ageA, ageB: Int32
    }

    private struct Work {
        private var points: [SIMD3<Double>]
        private var quadrics: [Quadric]
        private var ages: [Int32]
        /// Triangles at each corner. Some of them may be gone.
        private var around: [[Int32]]
        private var faces: [SIMD3<Int32>]
        private var isGone: [Bool]
        private var count: Int
        private var heap: [Edge] = []
        /// Keeps the order of equal edges sensible: short ones first.
        private let lengthWeight: Double

        init(_ part: RawModel.Part) {
            points = part.points
            quadrics = Array(repeating: Quadric(), count: points.count)
            ages = Array(repeating: 0, count: points.count)
            around = Array(repeating: [], count: points.count)
            let corners = part.triangles.map { Int32($0) }
            faces = []
            faces.reserveCapacity(corners.count / 3)
            for first in stride(from: 0, to: corners.count - 2, by: 3) {
                faces.append(SIMD3<Int32>(corners[first], corners[first + 1], corners[first + 2]))
            }
            isGone = Array(repeating: false, count: faces.count)
            count = faces.count
            lengthWeight = 1e-6 * Simplifier.area(part) / Double(max(faces.count, 1))
            prepare()
        }

        private func corner(_ face: SIMD3<Int32>, _ index: Int) -> SIMD3<Double> { points[Int(face[index])] }

        private mutating func prepare() {
            var edges: [UInt64: (face: Int32, count: Int32)] = [:]
            edges.reserveCapacity(faces.count * 3 / 2)
            for (index, face) in faces.enumerated() {
                let (a, b, c) = (corner(face, 0), corner(face, 1), corner(face, 2))
                let turned = cross(b - a, c - a)
                let size = length(turned)
                let plane = Quadric(normal: turned / max(size, 1e-30), through: a, weight: size / 2)
                for place in 0..<3 {
                    let (from, to) = (face[place], face[(place + 1) % 3])
                    quadrics[Int(from)] = quadrics[Int(from)] + plane
                    around[Int(from)].append(Int32(index))
                    let (low, high) = (UInt64(min(from, to)), UInt64(max(from, to)))
                    edges[low << 32 | high, default: (Int32(index), 0)].count += 1
                }
            }
            // An open edge would shrink away. A plane standing on it holds it in place.
            for (key, edge) in edges where edge.count == 1 {
                let (low, high) = (Int(key >> 32), Int(key & 0xffff_ffff))
                let face = faces[Int(edge.face)]
                let normal = unit(cross(corner(face, 1) - corner(face, 0), corner(face, 2) - corner(face, 0)))
                let way = points[high] - points[low]
                let wall = unit(cross(way, normal))
                let plane = Quadric(normal: wall, through: points[low], weight: (way * way).sum() * 10)
                quadrics[low] = quadrics[low] + plane
                quadrics[high] = quadrics[high] + plane
            }
            heap.reserveCapacity(edges.count)
            // In a fixed order, so that the same file always gives the same piece.
            for key in edges.keys.sorted() { push(Int32(key >> 32), Int32(key & 0xffff_ffff)) }
        }

        /// Where the two corners meet, and what that costs.
        private func meeting(_ a: Int32, _ b: Int32) -> (place: SIMD3<Double>, cost: Double) {
            let quadric = quadrics[Int(a)] + quadrics[Int(b)]
            let (p, q) = (points[Int(a)], points[Int(b)])
            let middle = (p + q) / 2
            var best = (place: middle, cost: quadric.error(at: middle))
            for place in [p, q] {
                let cost = quadric.error(at: place)
                if cost < best.cost { best = (place, cost) }
            }
            best.cost += ((p - q) * (p - q)).sum() * lengthWeight
            return best
        }

        mutating func run(until target: Int) {
            while count > target, let edge = pop() {
                let (a, b) = (Int(edge.a), Int(edge.b))
                guard ages[a] == edge.ageA, ages[b] == edge.ageB else { continue }
                let place = meeting(edge.a, edge.b).place
                if turnsOver(a, b, place) || turnsOver(b, a, place) { continue }
                join(a, b, at: place)
            }
        }

        /// Whether a triangle at `a` would show its back.
        private func turnsOver(_ a: Int, _ b: Int, _ place: SIMD3<Double>) -> Bool {
            for index in around[a] where !isGone[Int(index)] {
                let face = faces[Int(index)]
                if face[0] == b || face[1] == b || face[2] == b { continue }
                var corners = (corner(face, 0), corner(face, 1), corner(face, 2))
                let before = cross(corners.1 - corners.0, corners.2 - corners.0)
                if face[0] == a { corners.0 = place }
                if face[1] == a { corners.1 = place }
                if face[2] == a { corners.2 = place }
                let after = cross(corners.1 - corners.0, corners.2 - corners.0)
                if (before * after).sum() < 0.2 * length(before) * length(after) { return true }
            }
            return false
        }

        private mutating func join(_ a: Int, _ b: Int, at place: SIMD3<Double>) {
            points[a] = place
            quadrics[a] = quadrics[a] + quadrics[b]
            ages[a] += 1
            ages[b] = -1
            var kept: [Int32] = []
            for index in around[a] + around[b] where !isGone[Int(index)] {
                var face = faces[Int(index)]
                let hasA = face[0] == a || face[1] == a || face[2] == a
                let hasB = face[0] == b || face[1] == b || face[2] == b
                if hasA, hasB {
                    isGone[Int(index)] = true
                    count -= 1
                    continue
                }
                if hasB {
                    for place in 0..<3 where face[place] == b { face[place] = Int32(a) }
                    faces[Int(index)] = face
                }
                kept.append(index)
            }
            around[a] = kept
            around[b] = []
            var next: Set<Int32> = []
            for index in kept {
                let face = faces[Int(index)]
                for place in 0..<3 where face[place] != a { next.insert(face[place]) }
            }
            for other in next.sorted() { push(Int32(a), other) }
        }

        func result(_ finish: Finish) -> RawModel.Part {
            var numbers = [Int32](repeating: -1, count: points.count)
            var (kept, triangles): ([SIMD3<Double>], [UInt32]) = ([], [])
            for (index, face) in faces.enumerated() where !isGone[index] {
                for place in 0..<3 {
                    let corner = Int(face[place])
                    if numbers[corner] < 0 {
                        numbers[corner] = Int32(kept.count)
                        kept.append(points[corner])
                    }
                    triangles.append(UInt32(numbers[corner]))
                }
            }
            return .init(finish: finish, points: kept, triangles: triangles)
        }

        // MARK: The cheapest edge

        private mutating func push(_ a: Int32, _ b: Int32) {
            let edge = Edge(
                cost: meeting(a, b).cost, a: a, b: b, ageA: ages[Int(a)], ageB: ages[Int(b)])
            heap.append(edge)
            var child = heap.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                if heap[parent].cost <= edge.cost { break }
                heap[child] = heap[parent]
                child = parent
            }
            heap[child] = edge
        }

        private mutating func pop() -> Edge? {
            guard let first = heap.first else { return nil }
            let last = heap.removeLast()
            guard !heap.isEmpty else { return first }
            var parent = 0
            while true {
                var child = parent * 2 + 1
                if child >= heap.count { break }
                if child + 1 < heap.count, heap[child + 1].cost < heap[child].cost { child += 1 }
                if last.cost <= heap[child].cost { break }
                heap[parent] = heap[child]
                parent = child
            }
            heap[parent] = last
            return first
        }
    }
}
