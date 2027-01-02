import SDCore

/// The floor that something covers, for planners that compare thousands of places.
struct FloorBlock: Sendable {
    private let center: PlanPoint
    private let along: PlanPoint
    private let front: PlanPoint
    private let half: PlanPoint
    /// Half the size of the upright box around it.
    private let bounds: PlanPoint
    /// True when that box is the thing itself.
    private let isUpright: Bool

    init(_ item: PlacedItem) {
        center = item.position
        along = item.along
        front = item.front
        half = [item.size.x / 2, item.size.z / 2]
        bounds = [item.reach(along: [1, 0]), item.reach(along: [0, 1])]
        isUpright = min(abs(along.x), abs(along.y)) < 1e-6
    }

    func overlaps(_ other: FloorBlock, tolerance: Double = 1e-3) -> Bool {
        let offset = other.center - center
        guard abs(offset.x) < bounds.x + other.bounds.x - tolerance,
            abs(offset.y) < bounds.y + other.bounds.y - tolerance
        else { return false }
        if isUpright && other.isUpright { return true }
        return isNear(along, offset, other, tolerance) && isNear(front, offset, other, tolerance)
            && isNear(other.along, offset, other, tolerance) && isNear(other.front, offset, other, tolerance)
    }

    private func isNear(
        _ axis: PlanPoint, _ offset: PlanPoint, _ other: FloorBlock, _ tolerance: Double
    ) -> Bool {
        abs(axis.dot(offset)) < reach(axis) + other.reach(axis) - tolerance
    }

    private func reach(_ axis: PlanPoint) -> Double {
        abs(axis.dot(along)) * half.x + abs(axis.dot(front)) * half.y
    }
}
