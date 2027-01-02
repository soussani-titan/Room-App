import SDCatalog
import SDCore

/// Sockets, switches and pipes that can't be where they are, or are of no use there.
struct ConnectionCheck {
    let survey: Surveyor

    var findings: [Finding] {
        let points = survey.around.connections
        return points.flatMap { item in
            [onOpening(item), nearWater(item), behind(item)].compactMap { $0 }
        } + pairs(points)
    }

    private func finding(
        _ severity: Finding.Severity, _ items: [PlacedItem], _ title: String, _ text: Finding.Text,
        _ guidance: Guidance? = nil, value: Double? = nil
    ) -> Finding {
        // The thing itself is too small to see on a plan.
        let marks = items.map(Self.mark)
        return Finding(
            .connection, severity, in: survey.around.room(at: items[0].position), on: survey.floor, items,
            title, text, marks: marks, value: value, guidance)
    }

    /// A square on the floor, in front of the wall or below the ceiling.
    private static func mark(_ item: PlacedItem) -> [PlanPoint] {
        let side: PlanPoint = item.along * max(item.size.x / 2, 0.12)
        let depth: PlanPoint = item.front * max(item.size.z, 0.24)
        let back: PlanPoint = item.mount == .wall ? item.front * (item.size.z / 2) : depth / 2
        let start: PlanPoint = item.position - back
        let end: PlanPoint = start + depth
        return [start - side, start + side, end + side, end - side]
    }

    private func onOpening(_ item: PlacedItem) -> Finding? {
        guard item.mount == .wall, let face = survey.around.nearestFace(to: item.position, within: 0.3) else {
            return nil
        }
        let place = face.place(of: item.position)
        let hole = face.holes.first { hole in
            abs(hole.center - place) < (hole.opening.width + item.size.x) / 2 - 0.005
                && item.heights.lowerBound < hole.opening.sill + hole.opening.height
                && item.heights.upperBound > hole.opening.sill
        }
        guard let hole else { return nil }
        let what =
            switch hole.opening.kind {
            case .door: "door"
            case .window: "window"
            case .passage: "passage"
            }
        return finding(.problem, [item], item.name, .plain("There is a \(what) here, not a wall."))
    }

    /// Electricity around tubs and showers.
    private func nearWater(_ item: PlacedItem) -> Finding? {
        guard item.connection?.isLive == true, item.heights.lowerBound < 2.25 else { return nil }
        let wet = survey.bodies.filter {
            $0.item.isWet && $0.room == survey.around.room(at: item.position)?.id
        }
        let near = wet.compactMap { body in body.solids.map { $0.distance(to: item.position) }.min() }.min()
        guard let near, near < Guidance.wetArea.wanted - 0.005 else { return nil }
        return finding(
            .problem, [item], "\(item.name) Near Tub or Shower", .free(near, .wetArea), .wetArea, value: near)
    }

    /// Switches that a wardrobe hides. A socket behind something is often meant to be there.
    private func behind(_ item: PlacedItem) -> Finding? {
        switch item.connection {
        case .lightSwitch, .motionSensor, .thermostat, .panel, .intercom: break
        default: return nil
        }
        let place = item.position + item.front * 0.15
        let hiding = survey.bodies.first { body in
            !body.isOpening && body.item.mount != .ceiling && body.item.mount != .surface
                && body.item.heights.contains(item.middleHeight)
                && body.solids.contains {
                    $0.heights.contains(item.middleHeight) && PlanGeometry.contains($0.polygon, place)
                }
        }
        guard let hiding else { return nil }
        return finding(
            .tight, [item], "\(item.name) Behind \(hiding.item.name)", .plain("Nobody can reach it there."))
    }

    private func pairs(_ points: [PlacedItem]) -> [Finding] {
        let onWalls = points.filter { $0.mount == .wall }
        return onWalls.indices.flatMap { first in
            onWalls[(first + 1)...].compactMap { other -> Finding? in
                let item = onWalls[first]
                let heights =
                    min(item.heights.upperBound, other.heights.upperBound)
                    - max(item.heights.lowerBound, other.heights.lowerBound)
                guard heights > 0.005, item.front.dot(other.front) > 0.99,
                    item.overlaps(other, tolerance: 0.005)
                else { return nil }
                return finding(
                    .problem, [item, other], "\(item.name) and \(other.name)",
                    .plain("They are in the same place on the wall."))
            }
        }
    }
}
