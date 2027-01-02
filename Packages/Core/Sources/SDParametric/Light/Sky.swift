import Foundation
import SDCore

/// The light outdoors on a clear day, in lux.
public struct Sky: Sendable, Equatable {
    public let sun: SunPosition
    /// On a surface that faces the sun.
    public let direct: Double
    /// From the blue of the sky, on level ground.
    public let diffuse: Double

    /// Formulas of the Illuminating Engineering Society for a clear sky.
    public init(_ sun: SunPosition) {
        self.sun = sun
        let height = sin(sun.altitude * .pi / 180)
        direct = height > 0 ? 127_500 * exp(-0.21 / height) : 0
        // After sunset it halves about every 0.8 degrees, down to the glow of a town.
        diffuse = height > 0 ? 800 + 15_500 * height.squareRoot() : max(800 * exp(0.9 * sun.altitude), 0.3)
    }

    /// On level ground from everything.
    public var total: Double { diffuse + direct * max(sin(sun.altitude * .pi / 180), 0) }

    /// The colours to paint behind the windows.
    public struct Colors: Sendable, Equatable {
        public let top: Tint
        public let horizon: Tint
        public let ground: Tint
    }

    public var colors: Colors {
        let steps: [(altitude: Double, top: UInt32, horizon: UInt32, ground: UInt32)] = [
            (-12, 0x0B1020, 0x1A2033, 0x0C0F0E), (-5, 0x25335C, 0x6C6484, 0x23292B),
            (0, 0x5B7BB0, 0xF2B58A, 0x5E665A), (8, 0x86B0DF, 0xEAD9C4, 0x8C9680),
            (25, 0x9EC2E6, 0xE0EBF2, 0x9EA894),
        ]
        let altitude = min(max(sun.altitude, steps[0].altitude), steps[steps.count - 1].altitude)
        let next = max(steps.firstIndex { $0.altitude >= altitude } ?? 1, 1)
        let (a, b) = (steps[next - 1], steps[next])
        let share = (altitude - a.altitude) / (b.altitude - a.altitude)
        func mix(_ a: UInt32, _ b: UInt32) -> Tint { Tint(a).mixed(with: Tint(b), share) }
        return Colors(
            top: mix(a.top, b.top), horizon: mix(a.horizon, b.horizon), ground: mix(a.ground, b.ground))
    }

    /// Orange near the horizon, nearly white from there on.
    public var sunTint: Tint {
        Tint(0xFF9A50).mixed(with: Tint(0xFFF6EA), min(max(sun.altitude / 20, 0), 1).squareRoot())
    }
}

extension Tint {
    /// - Parameter share: of the other colour, 0 to 1.
    public func mixed(with other: Tint, _ share: Double) -> Tint {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * share }
        return Tint(
            red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }
}
