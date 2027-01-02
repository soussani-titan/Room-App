import Foundation
import SDCatalog
import SDCore
import SDPlan2D

/// Looks for things that don't fit, doors that can't open and places that are too narrow.
///
/// It warns and never stops anyone. See `Guidance` for the numbers.
public enum DesignChecker {
    /// Everything worth mentioning about the design being shown, worst first.
    public static func findings(in project: Project) -> [Finding] {
        let wells = StairWell.all(in: project.building, project.items)
        return project.building.floors.flatMap {
            findings(on: $0, project.items, project.surfaces, wells: wells)
        }
        .enumerated().sorted { ($0.element.severity, $0.offset) < ($1.element.severity, $1.offset) }
        .map(\.element)
    }

    static func findings(
        on floor: Floor, _ items: [PlacedItem], _ surfaces: [RoomSurfaces] = [], wells: [StairWell] = [],
        isRough: Bool = false
    ) -> [Finding] {
        let survey = Surveyor(floor, items, floor.loweredShapes(surfaces), wells: wells)
        return StairCheck(survey: survey, wells: wells).findings + overlaps(survey) + walls(survey)
            + heights(survey) + ConnectionCheck(survey: survey).findings + DoorCheck(survey: survey).findings
            + floor.rooms.flatMap { use(of: $0, survey, isRough) }
    }

    /// Only about space to use things and to get to them, in one room.
    /// A quick look, for comparing many places.
    static func findings(in room: Room, on floor: Floor, _ items: [PlacedItem]) -> [Finding] {
        use(of: room, Surveyor(floor, items), true)
    }

    private static func use(of room: Room, _ survey: Surveyor, _ isRough: Bool) -> [Finding] {
        FurnitureCheck(survey: survey).findings(in: room)
            + WalkwayCheck(survey: survey, room: room, isRough: isRough).findings
    }

    /// True when an item can't stand where it is. Quick enough to ask while it is being dragged.
    public static func isInTheWay(_ item: PlacedItem, among items: [PlacedItem], in floor: Floor) -> Bool {
        guard item.floor == floor.id, !item.isSoft else { return false }
        let survey = Surveyor(floor, items.filter { $0.id != item.id } + [item])
        guard let body = survey.bodies.first(where: { $0.item.id == item.id }) else { return false }
        return depthInWalls(body, survey) != nil
            || survey.bodies.contains { $0.item.id != item.id && overlap(body, $0) > tolerance }
    }

    // MARK: Things in each other

    /// What a soft sofa or a skirting board gives way.
    static let tolerance = 0.02

    private static func overlaps(_ survey: Surveyor) -> [Finding] {
        let bodies = survey.bodies
        return bodies.indices.flatMap { first in
            bodies[(first + 1)...].compactMap { other -> Finding? in
                let body = bodies[first]
                let depth = overlap(body, other)
                guard depth > tolerance else { return nil }
                // Big things stay, small ones move.
                let pair = [body.item, other.item].sorted { $0.size.x * $0.size.z < $1.size.x * $1.size.z }
                let room = survey.floor.rooms.first { $0.id == body.room }
                return Finding(
                    .overlap, .problem, in: room, on: survey.floor, pair,
                    "\(pair[0].name) and \(pair[1].name)", .overlap(depth), marks: pair.map(\.footprint),
                    value: depth)
            }
        }
    }

    static func overlap(_ a: Surveyor.Body, _ b: Surveyor.Body) -> Double {
        guard a.item.group == nil || a.item.group != b.item.group, !isInside(a.item, b.item),
            !isInside(b.item, a.item)
        else { return 0 }
        guard a.item.id != b.item.id else { return 0 }
        let distance = (a.item.position - b.item.position).length
        let reach = (a.item.size.x + a.item.size.z + b.item.size.x + b.item.size.z) / 2
        guard distance < reach else { return 0 }
        return a.solids.flatMap { solid in b.solids.map { solid.overlap($0) } }.max() ?? 0
    }

    /// Hobs and sinks belong in a worktop, ovens in a cabinet.
    private static func isInside(_ item: PlacedItem, _ other: PlacedItem) -> Bool {
        guard item.catalogItem?.isBuiltIn == true else { return false }
        return switch other.shape {
        case .cabinet, .worktop: true
        default: false
        }
    }

    // MARK: Things in walls

    private static func walls(_ survey: Surveyor) -> [Finding] {
        survey.bodies.compactMap { body in
            guard let depth = depthInWalls(body, survey) else { return nil }
            let room = survey.floor.rooms.first { $0.id == body.room }
            return Finding(
                .wall, .problem, in: room, on: survey.floor, [body.item], body.item.name,
                .plain(
                    body.isOpening
                        ? room == nil
                            ? "They don't lead to a room." : "On the floor above, a wall stands over them."
                        : room == nil ? "It stands outside the rooms." : "It reaches into a wall."),
                marks: [body.item.footprint], value: depth)
        }
    }

    static func depthInWalls(_ body: Surveyor.Body, _ survey: Surveyor) -> Double? {
        guard body.item.mount != .wall, body.item.mount != .ceiling else { return nil }
        guard let room = body.room else { return .infinity }
        let deepest =
            survey.closedWalls.filter { $0.room == room }.flatMap { side in
                body.solids.map { depth(of: $0.polygon, behind: side) }
            }.max() ?? 0
        // Floors from two scans are never exactly above each other.
        return deepest > (body.isOpening ? 0.1 : tolerance) ? deepest : nil
    }

    /// How far a shape reaches through a wall, for walls that it crosses.
    private static func depth(of polygon: [PlanPoint], behind side: Surveyor.Side) -> Double {
        let direction = (side.to - side.from).normalized
        let length = (side.to - side.from).length
        // Only what is in front of or behind the wall itself counts, not what goes around its end.
        let local = polygon.map {
            PlanPoint(x: direction.dot($0 - side.from), y: direction.perpendicular.dot($0 - side.from))
        }
        var lowest = Double.infinity
        var highest = -Double.infinity
        for (a, b) in Solid.edges(local) {
            let (from, to) = a.x < b.x ? (a, b) : (b, a)
            let (low, high) = (max(from.x, tolerance), min(to.x, length - tolerance))
            guard low <= high else { continue }
            for x in [low, high] {
                let share = to.x - from.x < 1e-9 ? 0 : (x - from.x) / (to.x - from.x)
                let y = from.y + (to.y - from.y) * share
                (lowest, highest) = (min(lowest, y), max(highest, y))
            }
        }
        // A wall on the other side of the room is behind everything.
        guard lowest < 0, highest > 0 else { return 0 }
        return min(-lowest, highest)
    }

    private static func heights(_ survey: Surveyor) -> [Finding] {
        survey.bodies.compactMap { body in
            guard let room = survey.floor.rooms.first(where: { $0.id == body.room }), !room.type.isOutdoor,
                body.item.mount != .ceiling, body.item.stairs == nil
            else { return nil }
            let lowest = survey.lowered.first { $0.room == room.id && $0.isAbove(body.item) }?.low
            let excess = body.item.heights.upperBound - (lowest ?? room.finishedHeight)
            guard excess > 0.005 else { return nil }
            return Finding(
                .height, .problem, in: room, on: survey.floor, [body.item], body.item.name, .tooHigh(excess),
                marks: [body.item.footprint], value: excess)
        }
    }
}
