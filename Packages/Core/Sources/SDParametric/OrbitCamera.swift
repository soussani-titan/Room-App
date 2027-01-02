import Foundation
import SDCore

/// Camera for the dollhouse view: circles a point on the floor.
public struct OrbitCamera: Sendable, Equatable {
    public static let fieldOfViewDegrees = 50.0

    public private(set) var target: SIMD3<Double> = .zero
    /// Radians around the vertical axis.
    public private(set) var azimuth = Double.pi / 5
    /// Radians above the horizon.
    public private(set) var elevation = Double.pi / 3.6
    public private(set) var distance = 12.0
    /// From below, to see the ceiling.
    public private(set) var looksUp = false
    private var span = 10.0
    private var limits: (min: PlanPoint, max: PlanPoint) = ([-5, -5], [5, 5])

    public init() {}

    public static func == (a: Self, b: Self) -> Bool {
        a.target == b.target && a.azimuth == b.azimuth && a.elevation == b.elevation
            && a.distance == b.distance && a.looksUp == b.looksUp
    }

    /// Plan direction from the target to the camera.
    public var towardCamera: PlanPoint { [sin(azimuth), cos(azimuth)] }

    public var position: SIMD3<Double> {
        let flat = towardCamera * (distance * cos(elevation))
        return target + [flat.x, distance * sin(elevation) * (looksUp ? -1 : 1), flat.y]
    }

    /// Centres the floors and backs away until they fit.
    /// - Parameters:
    ///   - aspect: view width divided by height.
    ///   - looksUp: from below the ceiling instead of above the floor.
    public mutating func frame(_ floors: [Floor], aspect: Double, looksUp: Bool = false) {
        guard let bounds = PlanGeometry.bounds(floors.flatMap { $0.walls.flatMap { [$0.start, $0.end] } })
        else { return }
        let center = (bounds.min + bounds.max) / 2
        let bottom = floors.map(\.elevation).min() ?? 0
        limits = bounds
        span = max((bounds.max - bounds.min).length, 2)
        self.looksUp = looksUp
        target = [center.x, bottom, center.y]
        let halfAngle = Self.fieldOfViewDegrees * .pi / 360
        // The narrower side of the screen decides.
        let narrow = atan(tan(halfAngle) * min(max(aspect, 0.1), 1))
        // A ball around the target that holds the outside of the walls up to their top.
        let walls = floors.flatMap { floor in
            floor.walls.map { (floor.elevation - bottom + $0.height, $0.thickness) }
        }
        let height = walls.map(\.0).max() ?? 0
        let thickness = walls.map(\.1).max() ?? 0
        let radius = (pow(span / 2 + thickness, 2) + height * height).squareRoot()
        distance = radius / sin(narrow) * 1.02
        if looksUp { target.y += height }
    }

    public mutating func orbit(horizontal: Double, vertical: Double) {
        azimuth = (azimuth - horizontal).remainder(dividingBy: 2 * .pi)
        elevation = min(max(elevation + (looksUp ? -vertical : vertical), 0.15), .pi / 2 - 0.01)
    }

    public mutating func zoom(by factor: Double) {
        guard factor.isFinite, factor > 0 else { return }
        distance = min(max(distance / factor, 1.5), span * 6)
    }

    /// Slides the home with the fingers. Amounts are fractions of the view's height.
    public mutating func pan(right: Double, down: Double) {
        let scale = 2 * distance * tan(Self.fieldOfViewDegrees * .pi / 360)
        let screenRight: PlanPoint = [cos(azimuth), -sin(azimuth)]
        // Dragging down pulls the far side closer. Foreshortening makes that distance longer.
        let moved =
            -screenRight * (right * scale)
            - towardCamera * (down * scale / max(sin(elevation), 0.3) * (looksUp ? -1 : 1))
        target.x = min(max(target.x + moved.x, limits.min.x), limits.max.x)
        target.z = min(max(target.z + moved.y, limits.min.y), limits.max.y)
    }
}
