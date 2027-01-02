import Foundation
import SDCatalog
import SDCore

/// A picture that is wrapped around a model.
public struct ModelPicture: Sendable {
    private struct Level {
        var width: Int
        var height: Int
        /// Red, green, blue and how much of it is there, all from 0 to 1.
        var pixels: [SIMD4<Float>]
    }

    /// Each one half as large as the one before.
    private var levels: [Level]

    /// - Parameter rgba: four bytes for each pixel, row by row from the top left.
    public init?(width: Int, height: Int, rgba: [UInt8]) {
        guard width > 0, height > 0, rgba.count >= width * height * 4 else { return nil }
        let pixels = (0..<width * height).map { index -> SIMD4<Float> in
            let start = index * 4
            let bytes = SIMD4<UInt8>(rgba[start], rgba[start + 1], rgba[start + 2], rgba[start + 3])
            return SIMD4<Float>(bytes) / 255
        }
        levels = [Level(width: width, height: height, pixels: pixels)]
        while let last = levels.last, last.width > 1 || last.height > 1 { levels.append(Self.half(last)) }
    }

    private static func half(_ level: Level) -> Level {
        let (width, height) = (max(level.width / 2, 1), max(level.height / 2, 1))
        var pixels: [SIMD4<Float>] = []
        pixels.reserveCapacity(width * height)
        for row in 0..<height {
            let above = row * 2 * level.width
            let below = min(row * 2 + 1, level.height - 1) * level.width
            for column in 0..<width {
                let (left, right) = (column * 2, min(column * 2 + 1, level.width - 1))
                var sum = level.pixels[above + left] + level.pixels[above + right]
                sum += level.pixels[below + left]
                sum += level.pixels[below + right]
                pixels.append(sum / 4)
            }
        }
        return Level(width: width, height: height, pixels: pixels)
    }

    /// The mean of everything in the picture.
    public var mean: Tint { Tint(Self.solid(levels[levels.count - 1].pixels[0])) }

    private static func solid(_ pixel: SIMD4<Float>) -> SIMD3<Float> {
        let color = SIMD3(pixel.x, pixel.y, pixel.z)
        return pixel.w > 0.02 ? color / pixel.w : color
    }

    /// The colour at a place, from 0 to 1 from the top left. Outside of that the picture repeats.
    /// - Parameter spread: how many pixels of the picture count, along one side.
    func color(at place: SIMD2<Float>, spread: Float) -> SIMD3<Float> {
        let wanted = Int(log2(max(spread, 1)).rounded())
        let level = levels[min(wanted, levels.count - 1)]
        func pixel(_ value: Float, _ count: Int) -> Int {
            guard value.isFinite, abs(value) < 1e6 else { return 0 }
            return min(Int((value - value.rounded(.down)) * Float(count)), count - 1)
        }
        let (column, row) = (pixel(place.x, level.width), pixel(place.y, level.height))
        return Self.solid(level.pixels[row * level.width + column])
    }

    var size: SIMD2<Float> { SIMD2(Float(levels[0].width), Float(levels[0].height)) }
}

extension Tint {
    fileprivate init(_ color: SIMD3<Float>) {
        self.init(red: Double(color.x), green: Double(color.y), blue: Double(color.z))
    }
}

extension RawModel.Part {
    /// Cuts a part with a picture on it into one part for each colour that one can tell apart.
    ///
    /// - Parameters:
    ///   - places: where each point is in the picture, from 0 to 1 from the top left.
    ///   - tint: multiplied with the picture.
    public func divided(
        by picture: ModelPicture, at places: [SIMD2<Float>], tint: Tint = Tint(0xffffff)
    ) -> [RawModel.Part] {
        let corners = triangles.count / 3 * 3
        guard corners > 0, places.count == points.count else {
            var part = self
            part.finish.tint = tint.times(picture.mean)
            return [part]
        }
        let patches = stride(from: 0, to: corners, by: 3).map { patch($0, picture, places) }
        let groups = ColorGroups(patches)
        let neighbors = neighbors(corners)
        var labels = groups.labels(patches, neighbors: neighbors)
        if Self.isPattern(labels, neighbors) { labels = labels.map { _ in 0 } }
        var parts = groups.tints(patches, labels).map { color -> RawModel.Part in
            .init(finish: Finish(finish.material, tint.times(color).hex), points: [], triangles: [])
        }
        var numbers = [[UInt32: UInt32]](repeating: [:], count: parts.count)
        for (index, label) in labels.enumerated() {
            for place in 0..<3 {
                let corner = triangles[index * 3 + place]
                if let number = numbers[label][corner] {
                    parts[label].triangles.append(number)
                } else {
                    let number = UInt32(parts[label].points.count)
                    numbers[label][corner] = number
                    parts[label].points.append(points[Int(corner)])
                    parts[label].triangles.append(number)
                }
            }
        }
        return parts.filter { !$0.triangles.isEmpty }
    }

    /// Whether the colours are mixed so finely that the triangles are too coarse to show them.
    ///
    /// On models that are painted, less than a tenth of the edges lie between two colours. On a chair
    /// with a woven pattern it was a fifth, and the chair looked like camouflage.
    private static func isPattern(_ labels: [Int], _ neighbors: [SIMD3<Int32>]) -> Bool {
        guard labels.count > 50 else { return false }
        var (edges, borders) = (0, 0)
        for (label, others) in zip(labels, neighbors) {
            for place in 0..<3 where others[place] >= 0 {
                edges += 1
                if labels[Int(others[place])] != label { borders += 1 }
            }
        }
        return Double(borders) > 0.12 * Double(edges)
    }

    private func patch(
        _ start: Int, _ picture: ModelPicture, _ places: [SIMD2<Float>]
    ) -> ColorGroups.Patch {
        let (a, b, c) = (Int(triangles[start]), Int(triangles[start + 1]), Int(triangles[start + 2]))
        let area = length(cross(points[b] - points[a], points[c] - points[a])) / 2
        let (p, q, r) = (places[a], places[b], places[c])
        let (along, across) = ((q - p) * picture.size, (r - p) * picture.size)
        let covered = abs(along.x * across.y - along.y * across.x) / 2
        // Three squares near the corners cover a triangle better than one in the middle.
        let spread = (covered / 3).squareRoot()
        let middle = (p + q + r) / 3
        var sum = SIMD3<Float>.zero
        for corner in [p, q, r] {
            let place = middle + (corner - middle) * 0.5
            sum += picture.color(at: place, spread: spread)
        }
        return .init(color: sum / 3, area: Float(area))
    }

    /// For each triangle up to three others that share an edge with it. -1 where there is none.
    private func neighbors(_ corners: Int) -> [SIMD3<Int32>] {
        // Points are often there twice, once for each side of a seam in the picture.
        var known: [SIMD3<Double>: UInt32] = [:]
        known.reserveCapacity(points.count)
        var numbers: [UInt32] = []
        numbers.reserveCapacity(points.count)
        for point in points {
            let number = known[point] ?? UInt32(known.count)
            known[point] = number
            numbers.append(number)
        }
        var open: [UInt64: Int32] = [:]
        open.reserveCapacity(corners)
        var result = [SIMD3<Int32>](repeating: SIMD3(repeating: -1), count: corners / 3)
        for index in 0..<corners {
            let (face, place) = (index / 3, index % 3)
            let from = numbers[Int(triangles[index])]
            let to = numbers[Int(triangles[face * 3 + (place + 1) % 3])]
            let (low, high) = (UInt64(min(from, to)), UInt64(max(from, to)))
            let edge = low << 32 | high
            if let other = open.removeValue(forKey: edge) {
                result[face][place] = other / 3
                result[Int(other / 3)][Int(other % 3)] = Int32(face)
            } else {
                open[edge] = Int32(index)
            }
        }
        return result
    }
}

/// Finds the few colours that many small patches have.
private struct ColorGroups {
    struct Patch {
        /// From 0 to 1, as a screen shows it.
        var color: SIMD3<Float>
        var area: Float
    }

    private struct Group {
        /// As the eye sees it, times the area.
        var sum: SIMD3<Float>
        var area: Float
        var middle: SIMD3<Float> { sum / max(area, 1e-20) }

        mutating func add(_ other: Group) {
            sum += other.sum
            area += other.area
        }
    }

    /// Two colours closer than this are one. Light and shade on a real thing differ about as much.
    private static let apart: Float = 13
    private static let limit = 6
    private let middles: [SIMD3<Float>]

    init(_ patches: [Patch]) {
        // First into coarse boxes, because there can be a million patches.
        var boxes: [SIMD3<Int32>: Group] = [:]
        for patch in patches {
            let seen = Self.seen(patch.color)
            let box = SIMD3<Int32>((seen / 6).rounded(.down))
            // Nothing counts as nothing: a model may be made of slivers only.
            let area = max(patch.area, 1e-12)
            boxes[box, default: Group(sum: .zero, area: 0)].add(Group(sum: seen * area, area: area))
        }
        var groups = boxes.sorted { Self.key($0.key) < Self.key($1.key) }.map(\.value)
        let total = groups.reduce(0) { $0 + $1.area }
        while groups.count > 1 {
            var closest = (first: 0, second: 1, distance: Float.infinity)
            var cheapest = (first: 0, second: 1, cost: Float.infinity)
            for first in groups.indices {
                let (middle, area) = (groups[first].middle, groups[first].area)
                for second in groups.indices.dropFirst(first + 1) {
                    let away = groups[second].middle - middle
                    let distance = (away * away).sum()
                    if distance < closest.distance { closest = (first, second, distance) }
                    let cost = distance * min(area, groups[second].area)
                    if cost < cheapest.cost { cheapest = (first, second, cost) }
                }
            }
            if closest.distance < Self.apart * Self.apart {
                groups[closest.first].add(groups.remove(at: closest.second))
            } else if groups.count > Self.limit || groups.contains(where: { $0.area < total * 0.004 }) {
                groups[cheapest.first].add(groups.remove(at: cheapest.second))
            } else {
                break
            }
        }
        middles = groups.map(\.middle)
    }

    private static func key(_ box: SIMD3<Int32>) -> Int {
        (Int(box.x) * 1000 + Int(box.y)) * 1000 + Int(box.z)
    }

    /// Which group each patch belongs to. Single spots follow what is around them.
    func labels(_ patches: [Patch], neighbors: [SIMD3<Int32>]) -> [Int] {
        guard middles.count > 1 else { return Array(repeating: 0, count: patches.count) }
        let costs = patches.map { patch -> [Float] in
            let seen = Self.seen(patch.color)
            return middles.map { middle in
                let away = seen - middle
                return (away * away).sum()
            }
        }
        func best(_ costs: [Float]) -> Int {
            costs.indices.min { costs[$0] < costs[$1] } ?? 0
        }
        var labels = costs.map(best)
        let stays = Self.apart * Self.apart
        for _ in 0..<8 {
            var changes = 0
            for index in labels.indices {
                var cost = costs[index]
                for place in 0..<3 where neighbors[index][place] >= 0 {
                    cost[labels[Int(neighbors[index][place])]] -= stays
                }
                let label = best(cost)
                if label != labels[index] {
                    labels[index] = label
                    changes += 1
                }
            }
            if changes == 0 { break }
        }
        return labels
    }

    /// The mean colour of each group.
    func tints(_ patches: [Patch], _ labels: [Int]) -> [Tint] {
        var sums = [SIMD3<Float>](repeating: .zero, count: middles.count)
        var areas = [Float](repeating: 0, count: middles.count)
        for (patch, label) in zip(patches, labels) {
            let area = max(patch.area, 1e-12)
            sums[label] += patch.color * area
            areas[label] += area
        }
        return zip(sums, areas).map { Tint($0 / max($1, 1e-20)) }
    }

    /// CIELAB with half of the lightness: shade matters less than colour.
    private static func seen(_ color: SIMD3<Float>) -> SIMD3<Float> {
        func light(_ value: Float) -> Float {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let (r, g, b) = (light(color.x), light(color.y), light(color.z))
        let x: Float = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505
        let y: Float = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let z: Float = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089
        func bent(_ t: Float) -> Float { t > 0.008856 ? cbrt(t) : 7.787 * t + 16 / 116 }
        let (p, q, s) = (bent(x), bent(y), bent(z))
        return SIMD3<Float>(58 * q - 8, 500 * (p - q), 200 * (q - s))
    }
}

extension Tint {
    fileprivate func times(_ other: Tint) -> Tint {
        Tint(red: red * other.red, green: green * other.green, blue: blue * other.blue)
    }
}
