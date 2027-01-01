import SDCore

/// Which part of a plan is on screen, and how large.
public struct PlanViewport: Sendable, Equatable {
    /// Plan point in the middle of the screen.
    public private(set) var center: PlanPoint = .zero
    /// Points per metre.
    public private(set) var scale = 50.0
    /// Screen size in points.
    public private(set) var size: PlanPoint = [1, 1]
    private var limits: (min: PlanPoint, max: PlanPoint) = (.zero, .zero)

    /// How far outside the walls one can slide, for example to draw a balcony there.
    private static let surroundings = 4.0

    public init() {}

    public static func == (a: Self, b: Self) -> Bool {
        a.center == b.center && a.scale == b.scale && a.size == b.size
    }

    public func toScreen(_ point: PlanPoint) -> PlanPoint { size / 2 + (point - center) * scale }
    public func toPlan(_ point: PlanPoint) -> PlanPoint { center + (point - size / 2) / scale }

    /// Shows a whole floor.
    /// - Parameter margins: points kept free at the top-left and bottom-right.
    public mutating func fit(_ floor: Floor, in size: PlanPoint, margins: (PlanPoint, PlanPoint)) {
        // An empty floor shows enough ground to draw a room on.
        let bounds =
            PlanGeometry.bounds(floor.walls.flatMap { [$0.start, $0.end] }) ?? (.zero, [8, 8])
        // The bounds are of the walls' lines; half of each wall stands outside.
        let edge = PlanPoint(repeating: (floor.walls.map(\.thickness).max() ?? 0) / 2)
        fit((bounds.min - edge, bounds.max + edge), in: size, margins: margins)
    }

    public mutating func fit(
        _ bounds: (min: PlanPoint, max: PlanPoint), in size: PlanPoint, margins: (PlanPoint, PlanPoint)
    ) {
        guard size.x > 0, size.y > 0 else { return }
        self.size = size
        limits = (
            bounds.min - PlanPoint(repeating: Self.surroundings),
            bounds.max + PlanPoint(repeating: Self.surroundings)
        )
        let extent = bounds.max - bounds.min
        let free = pointwiseMax(size - margins.0 - margins.1, [50, 50])
        scale = min(max((free / pointwiseMax(extent, [1, 1])).min(), 5), 400)
        center = (bounds.min + bounds.max) / 2 - (margins.0 - margins.1) / 2 / scale
    }

    /// Slides the plan just far enough to bring a point out from under the controls.
    public mutating func reveal(_ point: PlanPoint, margins: (PlanPoint, PlanPoint)) {
        let place = toScreen(point)
        let low = margins.0
        let high = pointwiseMax(size - margins.1, low)
        center += (place - pointwiseMin(pointwiseMax(place, low), high)) / scale
    }

    public mutating func pan(by movement: PlanPoint) {
        let moved = center - movement / scale
        center = pointwiseMin(pointwiseMax(moved, limits.min), limits.max)
    }

    /// - Parameter anchor: the screen point that stays where it is.
    public mutating func zoom(by factor: Double, around anchor: PlanPoint) {
        guard factor.isFinite, factor > 0 else { return }
        let fixed = toPlan(anchor)
        scale = min(max(scale * factor, 5), 800)
        center = fixed - (anchor - size / 2) / scale
        center = pointwiseMin(pointwiseMax(center, limits.min), limits.max)
    }
}
