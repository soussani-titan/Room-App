import Foundation
import SDCore

typealias Vector = SIMD3<Float>

@inline(__always) func dot(_ a: Vector, _ b: Vector) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }

@inline(__always) func cross(_ a: Vector, _ b: Vector) -> Vector {
    Vector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

@inline(__always) func unit(_ v: Vector) -> Vector { v / max(dot(v, v).squareRoot(), 1e-12) }

/// How bright a colour looks.
@inline(__always) func luminance(_ v: Vector) -> Float { 0.2126 * v.x + 0.7152 * v.y + 0.0722 * v.z }

extension Vector {
    /// A colour in amounts of light.
    init(_ tint: Tint) {
        func linear(_ value: Double) -> Float {
            Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
        }
        self.init(linear(tint.red), linear(tint.green), linear(tint.blue))
    }

    /// The same colour, as bright as white.
    var evened: Vector { self / Swift.max(luminance(self), 1e-4) }
}

/// Random numbers that are the same every time.
///
/// The first pairs for a pixel are spread evenly over its rays (a scrambled Sobol sequence), which
/// takes far fewer rays than chance does.
struct Dice {
    private var state: UInt64
    /// Which ray of its pixel this is for.
    private let ray: UInt32
    /// The same for all rays of a pixel.
    private let pixel: UInt64
    private var turn: UInt64 = 0
    private static let evenTurns: UInt64 = 20

    init(_ x: Int, _ y: Int, _ pass: Int) {
        pixel = Self.mixed(UInt64(truncatingIfNeeded: x &* 73_856_093 ^ y &* 19_349_663))
        ray = UInt32(truncatingIfNeeded: pass)
        state = Self.mixed(pixel ^ UInt64(truncatingIfNeeded: pass &* 83_492_791))
    }

    @inline(__always) private static func mixed(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// From 0 up to, but not including, 1.
    @inline(__always) mutating func roll() -> Float {
        state = Self.mixed(state)
        return Float(state >> 40) * 0x1p-24
    }

    /// Two at a time, for a place on a surface or a direction.
    @inline(__always) mutating func pair() -> SIMD2<Float> {
        guard turn < Self.evenTurns else { return [roll(), roll()] }
        let noise = Self.mixed(pixel ^ turn &* 0xA24B_AED4_963E_E407)
        turn += 1
        // Every block of 64 rays is as even as the first, in another order for each pair.
        let index = ray ^ (UInt32(truncatingIfNeeded: noise >> 58))
        var (second, direction, rest) = (UInt32(0), UInt32(1) << 31, index)
        while rest != 0 {
            if rest & 1 != 0 { second ^= direction }
            rest >>= 1
            direction ^= direction >> 1
        }
        let first = index.bitReversed ^ UInt32(truncatingIfNeeded: noise)
        second ^= UInt32(truncatingIfNeeded: Self.mixed(noise))
        return [Float(first >> 8) * 0x1p-24, Float(second >> 8) * 0x1p-24]
    }
}

extension UInt32 {
    @inline(__always) fileprivate var bitReversed: UInt32 {
        var x = byteSwapped
        x = (x >> 4) & 0x0F0F_0F0F | (x & 0x0F0F_0F0F) << 4
        x = (x >> 2) & 0x3333_3333 | (x & 0x3333_3333) << 2
        return (x >> 1) & 0x5555_5555 | (x & 0x5555_5555) << 1
    }
}

/// Two directions at right angles to a third.
@inline(__always) func frame(around normal: Vector) -> (Vector, Vector) {
    let sign: Float = normal.z >= 0 ? 1 : -1
    let a = -1 / (sign + normal.z)
    let b = normal.x * normal.y * a
    return (
        Vector(1 + sign * normal.x * normal.x * a, sign * b, -sign * normal.x),
        Vector(b, sign + normal.y * normal.y * a, -normal.y)
    )
}
