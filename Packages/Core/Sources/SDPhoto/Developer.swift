import Foundation
import SDParametric

/// A photo that has been taken, before anyone has decided how bright it should be.
public struct Negative: Sendable {
    public let width: Int
    public let height: Int
    private let pixels: [Pixel]
    /// What makes the light white and as bright as it should be.
    private let gain: Vector

    /// Three numbers each, without a gap in between.
    private struct Pixel {
        let lit: (Float, Float, Float)
        let glow: (Float, Float, Float)
    }

    /// - Parameter seen: lux in the room.
    init(_ film: Film, _ clean: Cleaner.Result, passes: Int, seen: Double) {
        (width, height) = (film.width, film.height)
        // A lamp at night doesn't look like day, and where there is almost no light it stays dark.
        let mood = Float(min(max(pow(seen / 300, 0.12), 0.72), 1.05) * min(seen / 2, 1))
        gain = Self.balance(film, clean) * mood
        let share = 1 / Float(passes)
        pixels = (0..<film.count).map { index in
            let lit: Vector =
                flat(film.color[index]) * share * flat(clean.light[index]) + flat(clean.gloss[index])
            let glow = flat(film.glow[index]) * share
            return Pixel(lit: (lit.x, lit.y, lit.z), glow: (glow.x, glow.y, glow.z))
        }
    }

    /// The picture for a screen.
    /// - Parameter exposure: steps of a camera: 1 is twice as bright.
    public func picture(exposure: Double = 0) -> Picture {
        let strength = Float(exp2(exposure))
        var bytes = [UInt8](repeating: 255, count: pixels.count * 4)
        for (index, pixel) in pixels.enumerated() {
            let lit = Vector(pixel.lit.0, pixel.lit.1, pixel.lit.2) * gain
            let glow = Vector(pixel.glow.0, pixel.glow.1, pixel.glow.2)
            let shown = Self.toned((lit + glow) * strength)
            for channel in 0..<3 {
                bytes[index * 4 + channel] = UInt8(Self.encoded(shown[channel]) * 255 + 0.5)
            }
        }
        return Picture(width: width, height: height, pixels: bytes)
    }

    /// Because the light is known apart from the colours, a dark room stays dark and a green wall stays
    /// green. A camera can only guess.
    private static func balance(_ film: Film, _ clean: Cleaner.Result) -> Vector {
        var (sum, colors, count): (Float, Vector, Float) = (0, .zero, 0)
        for index in 0..<film.count where film.normal[index].w > 0 {
            let light = flat(clean.light[index])
            let bright = luminance(light)
            guard bright > 1e-5 else { continue }
            sum += log(bright)
            colors += light / bright
            count += 1
        }
        guard count > 0 else { return .one }
        let level = exp(sum / count)
        let tint = colors / count
        // Eyes and cameras take most of the yellow of a lamp away, but not all.
        func balanced(_ value: Float) -> Float { pow(max(value, 0.05), -0.75) }
        let balance = Vector(balanced(tint.x), balanced(tint.y), balanced(tint.z))
        return balance * (0.62 / level)
    }

    /// Keeps colours as they are, and only presses together what is brighter than white.
    /// From the PBR Neutral tone mapper of the Khronos Group.
    private static func toned(_ color: Vector) -> Vector {
        let start: Float = 0.76
        let low = min(color.x, min(color.y, color.z))
        let offset: Float = low < 0.08 ? low - 6.25 * low * low : 0.04
        let shifted = pointwiseMax(color - offset, .zero)
        let peak = max(shifted.x, max(shifted.y, shifted.z))
        guard peak >= start else { return shifted }
        let room = 1 - start
        let new = 1 - room * room / (peak + room - start)
        let pale = 1 - 1 / (0.15 * (peak - new) + 1)
        let pressed: Vector = shifted * (new / peak)
        return pressed * (1 - pale) + Vector(repeating: new) * pale
    }

    private static func encoded(_ value: Float) -> Float {
        let value = min(max(value, 0), 1)
        return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }
}

@inline(__always) private func flat(_ value: SIMD4<Float>) -> Vector { Vector(value.x, value.y, value.z) }
