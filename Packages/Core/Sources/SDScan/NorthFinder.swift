import Foundation
import SDCore

/// Finds north from many looks at the compass while someone walks through the home.
///
/// A radiator or a steel beam turns the needle in one place. Over a whole scan that evens out.
public struct NorthFinder: Sendable {
    /// Readings five times a second: about ten seconds of them.
    private static let needed = 50
    private var sum = PlanPoint.zero
    private var count = 0

    public init() {}

    /// - Parameter north: in the coordinates of the scan, turning from +x towards +y.
    public mutating func add(_ north: Double) {
        guard north.isFinite else { return }
        sum += [cos(north), sin(north)]
        count += 1
    }

    /// Nil while there are too few readings, or when they contradict each other.
    public var north: Double? {
        // 0.9 is what readings have that are off by 26 degrees on average.
        guard count >= Self.needed, sum.length > 0.9 * Double(count) else { return nil }
        return atan2(sum.y, sum.x)
    }

    /// Where north is, seen from the camera's place in the scan.
    ///
    /// Two sensors look at the same phone: the motion sensors know how it is turned towards north, the
    /// camera knows how it is turned in the scan. The pull of the earth is in both, so it shows whether
    /// they agree.
    /// - Parameters:
    ///   - north: towards north in the phone's own directions: right, up along the screen, out of it.
    ///   - down: the pull of the earth in the same directions.
    ///   - camera: the camera's three directions in the scan, y up.
    public static func north(
        _ north: SIMD3<Double>, down: SIMD3<Double>,
        camera: (x: SIMD3<Double>, y: SIMD3<Double>, z: SIMD3<Double>)
    ) -> Double? {
        // The camera lies on its side in the phone: its x points to the lower end of the phone.
        func inScan(_ v: SIMD3<Double>) -> SIMD3<Double> {
            let right = camera.y * v.x
            let up = camera.x * v.y
            return right - up + camera.z * v.z
        }
        let fall = inScan(down)
        let strength = (fall * fall).sum().squareRoot()
        guard strength > 0.5, fall.y < -0.95 * strength else { return nil }
        let way = inScan(north)
        guard way.x * way.x + way.z * way.z > 0.25 else { return nil }
        return atan2(way.z, way.x)
    }
}
