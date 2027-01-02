import Foundation

/// Evens out the grain that random rays leave. Each pixel takes over light from neighbours on the same
/// surface, as long as the difference could be chance. Patterns and edges stay sharp, because only the
/// light is evened out, not the colours.
struct Cleaner {
    let film: Film
    let camera: Camera
    let passes: Int

    struct Result: Sendable {
        /// Light, and how uncertain it is.
        var light: [SIMD4<Float>]
        var gloss: [SIMD4<Float>]
    }

    func clean(rounds: Int) async -> Result {
        var light = averages(film.light, perSurface: true)
        var gloss = averages(film.gloss, perSurface: false)
        for round in 0..<rounds {
            if Task.isCancelled { break }
            // What is left after a round hangs together, so it looks more certain than it is.
            light = await smoothed(light, step: 1 << round, tolerance: 4 * pow(1.5, Float(round)))
            // Mirror images are sharper than shadows.
            if round < 3 { gloss = await smoothed(gloss, step: 1 << round, tolerance: 1.5) }
        }
        return Result(light: light, gloss: gloss)
    }

    /// The average of every pixel, and in the fourth place its variance.
    private func averages(
        _ sums: UnsafeMutablePointer<SIMD4<Float>>, perSurface: Bool
    ) -> [SIMD4<Float>] {
        var all = (0..<film.count).map { index -> SIMD4<Float> in
            let hits = film.normal[index].w
            guard hits > 0 else { return .zero }
            let count = perSurface ? hits : Float(passes)
            var mean = sums[index] / count
            let bright = luminance(Vector(mean.x, mean.y, mean.z))
            mean.w = max(mean.w - bright * bright, 0) / max(count - 1, 1)
            return mean
        }
        tame(&all)
        // Few rays say little about the variance. Neighbours help.
        let raw = all
        let (width, height) = (film.width, film.height)
        let reach = passes < 8 ? 2 : 1
        for y in 0..<height {
            for x in 0..<width {
                var (sum, count): (Float, Float) = (0, 0)
                for v in max(y - reach, 0)...min(y + reach, height - 1) {
                    for u in max(x - reach, 0)...min(x + reach, width - 1) {
                        let index = v * width + u
                        guard film.normal[index].w > 0 else { continue }
                        sum += raw[index].w
                        count += 1
                    }
                }
                if count > 0 { all[y * width + x].w = sum / count }
            }
        }
        if passes == 1 {
            // One ray doesn't know how far off it is.
            for index in all.indices {
                let bright = luminance(Vector(all[index].x, all[index].y, all[index].z))
                all[index].w = bright * bright
            }
        }
        return all
    }

    /// A single ray that hit a lamp makes one pixel far too bright. No pixel may be brighter than what
    /// its neighbours on the same surface make likely.
    private func tame(_ all: inout [SIMD4<Float>]) {
        let raw = all
        let (width, height) = (film.width, film.height)
        for y in 0..<height {
            for x in 0..<width {
                let index = y * width + x
                let normal = film.normal[index]
                guard normal.w > 0 else { continue }
                var (sum, squares, count): (Float, Float, Float) = (0, 0, 0)
                for v in max(y - 2, 0)...min(y + 2, height - 1) {
                    for u in max(x - 2, 0)...min(x + 2, width - 1) where v != y || u != x {
                        let other = v * width + u
                        let turned = film.normal[other]
                        guard turned.w > 0,
                            normal.x * turned.x + normal.y * turned.y + normal.z * turned.z
                                > 0.9 * normal.w * turned.w
                        else { continue }
                        let bright = luminance(Vector(raw[other].x, raw[other].y, raw[other].z))
                        sum += bright
                        squares += bright * bright
                        count += 1
                    }
                }
                guard count > 3 else { continue }
                let mean = sum / count
                let most = mean + 1.5 * max(squares / count - mean * mean, 0).squareRoot()
                let bright = luminance(Vector(raw[index].x, raw[index].y, raw[index].z))
                guard bright > most, bright > 0 else { continue }
                let share = most / bright
                let light = raw[index] * share
                all[index] = SIMD4(light.x, light.y, light.z, raw[index].w * share * share)
            }
        }
    }

    private func smoothed(_ source: [SIMD4<Float>], step: Int, tolerance: Float) async -> [SIMD4<Float>] {
        let (width, height) = (film.width, film.height)
        let rows = max(height / (ProcessInfo.processInfo.activeProcessorCount * 3), 1)
        let bands = await withTaskGroup(of: (Int, [SIMD4<Float>]).self) { group in
            for top in stride(from: 0, to: height, by: rows) {
                let band = top..<min(top + rows, height)
                group.addTask { (top, smoothed(source, band, step, tolerance)) }
            }
            return await group.reduce(into: [(Int, [SIMD4<Float>])]()) { $0.append($1) }
        }
        var result: [SIMD4<Float>] = []
        result.reserveCapacity(width * height)
        for (_, band) in bands.sorted(by: { $0.0 < $1.0 }) { result += band }
        return result
    }

    private static let kernel: [Float] = [1 / 16, 1 / 4, 3 / 8, 1 / 4, 1 / 16]

    private func smoothed(
        _ source: [SIMD4<Float>], _ rows: Range<Int>, _ step: Int, _ tolerance: Float
    ) -> [SIMD4<Float>] {
        let (width, height) = (film.width, film.height)
        var result = [SIMD4<Float>](repeating: .zero, count: rows.count * width)
        func place(_ x: Int, _ y: Int, _ index: Int, _ hits: Float) -> Vector {
            camera.way(Float(x) + 0.5, Float(y) + 0.5) * (film.color[index].w / hits)
        }
        source.withUnsafeBufferPointer { source in
            Self.kernel.withUnsafeBufferPointer { kernel in
                for y in rows {
                    for x in 0..<width {
                        let index = y * width + x
                        let hits = film.normal[index].w
                        guard hits > 0 else { continue }
                        let own = source[index]
                        let bright = luminance(Vector(own.x, own.y, own.z))
                        let normal = Vector(
                            film.normal[index].x, film.normal[index].y, film.normal[index].z)
                        let here = place(x, y, index, hits)
                        let far = film.color[index].w / hits
                        let range = tolerance * own.w.squareRoot() + 1e-3 * bright + 1e-4
                        var (sum, weights, variance): (SIMD4<Float>, Float, Float) = (.zero, 0, 0)
                        /// - Parameter isEdge: where two surfaces share a pixel, no neighbour is quite alike.
                        func gather(isEdge: Bool) {
                            (sum, weights, variance) = (.zero, 0, 0)
                            let step = isEdge ? 1 : step
                            for dy in -2...2 {
                                let v = y + dy * step
                                guard v >= 0, v < height else { continue }
                                for dx in -2...2 {
                                    let u = x + dx * step
                                    guard u >= 0, u < width else { continue }
                                    let other = v * width + u
                                    let count = film.normal[other].w
                                    guard count > 0 else { continue }
                                    let value = source[other]
                                    var weight = kernel[dx + 2] * kernel[dy + 2]
                                    if other != index {
                                        let turned = Vector(
                                            film.normal[other].x, film.normal[other].y, film.normal[other].z)
                                        let alike = max(dot(normal, turned) / (hits * count), 0)
                                        let level = luminance(Vector(value.x, value.y, value.z))
                                        var apart = abs(level - bright) / range
                                        if isEdge {
                                            weight *= alike
                                            apart *= 0.3
                                        } else {
                                            // To the 32nd power.
                                            var power = alike * alike
                                            for _ in 0..<4 { power *= power }
                                            let off = abs(
                                                dot(place(u, v, other, count) - here, normal / hits))
                                            apart += off / (0.01 * far + 1e-4)
                                            weight *= power
                                        }
                                        weight *= exp(-apart)
                                    }
                                    sum += value * weight
                                    variance += value.w * weight * weight
                                    weights += weight
                                }
                            }
                        }
                        gather(isEdge: false)
                        if weights < kernel[2] * kernel[2] * 1.5 { gather(isEdge: true) }
                        var mean = sum / weights
                        mean.w = variance / (weights * weights)
                        result[(y - rows.lowerBound) * width + x] = mean
                    }
                }
            }
        }
        return result
    }
}
