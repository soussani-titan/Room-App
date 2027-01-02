import Foundation
import SDCore

/// Someone walking through a home. Walls, windows and railings are in the way; doors and passages
/// aren't. Stairs lead to the next floor.
public struct Walker: Sendable, Equatable {
    public static let eyeHeights = 1.0...2.1
    public static let fieldOfViewDegrees = 65.0
    /// Metres per second at full speed, a slow walk.
    public static let speed = 1.5
    /// Half a person's width, small enough for a 60 cm door.
    static let radius = 0.2

    public private(set) var position: PlanPoint = .zero
    /// Radians. Zero looks along plan -y, and growing values turn right.
    public private(set) var heading = 0.0
    /// Radians above the horizon.
    public private(set) var pitch = 0.0
    public private(set) var floor: Floor.ID?
    public var eyeHeight: Double

    private var walls: [Obstacle] = []
    private var levels: [Level] = []
    private var wells: [StairWell] = []
    /// How far one can go outside.
    private var limits = Limits(min: .zero, max: .zero)
    /// Height of the surface to stand on.
    private var ground = 0.0
    /// The same without jumps from step to step.
    private var feet = 0.0

    /// What one climbs without noticing much, and what one steps down.
    private static let climb = 0.3
    private static let drop = 0.45

    /// A floor to stand on.
    private struct Level: Equatable {
        let floor: Floor.ID
        let elevation: Double
        let rooms: [(outline: [PlanPoint], height: Double)]

        static func == (a: Self, b: Self) -> Bool {
            a.floor == b.floor && a.elevation == b.elevation
                && a.rooms.elementsEqual(b.rooms) { $0.outline == $1.outline && $0.height == $1.height }
        }
    }

    private struct Limits: Equatable {
        let min: PlanPoint
        let max: PlanPoint
    }

    /// A stretch of wall without a way through.
    public struct Obstacle: Sendable, Equatable {
        public let start: PlanPoint
        public let end: PlanPoint
        public let halfThickness: Double
        let heights: ClosedRange<Double>
    }

    /// What nobody can walk through on a floor.
    public static func walls(of floor: Floor) -> [Obstacle] {
        floor.walls.filter { $0.kind == .solid }.flatMap { obstacles($0, at: floor.elevation) }
    }

    public init(eyeHeight: Double = 1.65) {
        self.eyeHeight = min(max(eyeHeight, Self.eyeHeights.lowerBound), Self.eyeHeights.upperBound)
    }

    /// Plan direction of a step straight ahead.
    public var ahead: PlanPoint { [sin(heading), -cos(heading)] }

    public var eye: SIMD3<Double> { [position.x, feet + eyeHeight, position.y] }

    /// A point in front of the eyes.
    public var gaze: SIMD3<Double> {
        let flat = ahead * cos(pitch)
        return eye + [flat.x, sin(pitch), flat.y]
    }

    /// Goes to a floor: straight up or down if there is a room, otherwise into its largest room.
    /// - Parameters:
    ///   - building: with the floors that stairs lead to.
    ///   - items: where nobody can stand to begin with, and the stairs.
    public mutating func enter(
        _ floor: Floor, of building: Building? = nil, at place: PlanPoint? = nil,
        among items: [PlacedItem] = []
    ) {
        refresh(floor, of: building, items)
        let canStay = place != nil || self.floor != nil
        let isHere = self.floor == floor.id && place == nil
        self.floor = floor.id
        if let place { position = place }
        defer {
            ground = (isHere ? level(at: position) : nil) ?? height(of: floor.id, at: position)
            feet = ground
        }
        let outlines = floor.rooms.map { floor.outline(of: $0) }
        if canStay, outlines.contains(where: { PlanGeometry.contains($0, position) }) {
            // On the stairs, the walls of the floor below may matter.
            if !isHere { ground = height(of: floor.id, at: position) }
            return push()
        }
        let rooms = zip(floor.rooms, outlines).filter { !$0.0.type.isOutdoor }.map(\.1)
        let areas = (rooms.isEmpty ? outlines : rooms).map { ($0, abs(PlanGeometry.signedArea($0))) }
        guard let largest = areas.max(by: { $0.1 < $1.1 })?.0, largest.count > 2 else { return }
        (position, heading) = Self.view(
            of: largest, items.filter { $0.floor == floor.id && !$0.isHidden },
            wells.filter { $0.above == floor.id })
        pitch = 0
        ground = height(of: floor.id, at: position)
        push()
    }

    /// Where a photographer would stand: at one end of the room, looking at the other.
    private static func view(
        of outline: [PlanPoint], _ items: [PlacedItem], _ wells: [StairWell]
    ) -> (place: PlanPoint, heading: Double) {
        let middle = PlanGeometry.labelPoint(in: outline)
        let obstacles = items.filter { $0.heights.upperBound > 0.3 && $0.heights.lowerBound < 1.9 }
        func isFree(_ point: PlanPoint) -> Bool {
            !wells.contains { $0.isOpen(at: point) }
                && !obstacles.contains { item in
                    let way = point - item.position
                    return abs(way.dot(item.along)) < item.size.x / 2 + 0.3
                        && abs(way.dot(item.front)) < item.size.z / 2 + 0.3
                }
        }
        func sight(from place: PlanPoint, _ heading: Double) -> Double {
            distance(from: place, [sin(heading), -cos(heading)], to: outline)
        }
        var best = (place: middle, heading: 0.0, score: -Double.infinity)
        for index in 0..<24 {
            let heading = Double(index) * .pi / 12
            let back: PlanPoint = [-sin(heading), cos(heading)]
            let end = distance(from: middle, back, to: outline) - 0.45
            // The farthest place that isn't in the furniture.
            let places = stride(from: max(end, 0), through: 0, by: -0.1).map { middle + back * $0 }
            guard let place = places.first(where: isFree) ?? places.last else { continue }
            let views = [-0.35, 0, 0.35].map { sight(from: place, heading + $0) }
            let isHidden = obstacles.contains { item in
                let way = item.position - place
                return item.heights.upperBound > 1.3 && way.length < 1.3 && way.normalized.dot(-back) > 0.8
            }
            let score = views.reduce(0, +) / 3 - (isHidden ? 2 : 0) - (isFree(place) ? 0 : 3)
            if score > best.score + 1e-9 { best = (place, heading, score) }
        }
        return (best.place, best.heading.remainder(dividingBy: 2 * .pi))
    }

    /// How far it is to the outline.
    private static func distance(
        from point: PlanPoint, _ direction: PlanPoint, to outline: [PlanPoint]
    ) -> Double {
        zip(outline, outline.dropFirst() + outline.prefix(1)).compactMap { start, end -> Double? in
            let side = end - start
            let turn = direction.cross(side)
            guard abs(turn) > 1e-9 else { return nil }
            let (ahead, along) = ((start - point).cross(side) / turn, (start - point).cross(direction) / turn)
            return ahead > 1e-9 && along >= 0 && along <= 1 ? ahead : nil
        }.min() ?? 0
    }

    /// Takes over changes to the home.
    public mutating func refresh(
        _ floor: Floor, of building: Building? = nil, _ items: [PlacedItem] = []
    ) {
        let building = building ?? Building(floors: [floor])
        wells = StairWell.all(in: building, items)
        // Without stairs, nobody gets to another floor.
        let floors = wells.isEmpty ? [floor] : building.floors
        levels = floors.map { floor in
            Level(
                floor: floor.id, elevation: floor.elevation,
                rooms: floor.rooms.map {
                    (floor.outline(of: $0, .centerline), floor.elevation + $0.floorBuildUp)
                })
        }
        walls = floors.flatMap { Self.walls(of: $0) }
        let bounds =
            PlanGeometry.bounds(floors.flatMap(\.walls).flatMap { [$0.start, $0.end] }) ?? (.zero, .zero)
        let garden = PlanPoint(repeating: 5)
        limits = .init(min: bounds.min - garden, max: bounds.max + garden)
    }

    // MARK: Heights

    private func height(of floor: Floor.ID, at point: PlanPoint) -> Double {
        guard let level = levels.first(where: { $0.floor == floor }) else { return 0 }
        return level.rooms.first { PlanGeometry.contains($0.outline, point) }?.height ?? level.elevation
    }

    /// The surface that someone steps on next. Nil where there is none, or something in the way.
    private func level(at point: PlanPoint) -> Double? {
        var heights: [Double] = []
        for level in levels {
            let isOpen = wells.contains { $0.above == level.floor && $0.isOpen(at: point) }
            guard !isOpen else { continue }
            if let room = level.rooms.first(where: { PlanGeometry.contains($0.outline, point) }) {
                heights.append(room.height)
            } else if level.floor == floor {
                heights.append(level.elevation)
            }
        }
        for step in wells.flatMap(\.steps) where PlanGeometry.contains(step.corners, point) {
            if step.top > ground + Self.climb, step.bottom < ground + 1.7 { return nil }
            heights.append(step.top)
        }
        return heights.filter { $0 <= ground + Self.climb && $0 >= ground - Self.drop }.max()
    }

    /// Lets the eyes follow the feet, a moment later.
    /// - Returns: false when they are there already.
    @discardableResult
    public mutating func settle(seconds: Double) -> Bool {
        guard feet != ground else { return false }
        let way = 1.4 * max(seconds, 0)
        feet = abs(ground - feet) <= way ? ground : feet + (ground > feet ? way : -way)
        return true
    }

    public mutating func turn(right: Double, up: Double) {
        heading = (heading + right).remainder(dividingBy: 2 * .pi)
        pitch = min(max(pitch + up, -1.3), 1.3)
    }

    /// Walks for a moment.
    /// - Parameter direction: x to the right and y ahead, at most 1 long for full speed.
    public mutating func walk(_ direction: PlanPoint, seconds: Double) {
        guard seconds > 0, direction != .zero else { return }
        let push = direction.length > 1 ? direction.normalized : direction
        let right: PlanPoint = [-ahead.y, ahead.x]
        // After a pause the app may report a long time. Nobody walks on meanwhile.
        let way = (right * push.x + ahead * push.y) * (Self.speed * min(seconds, 0.25))
        // Steps shorter than any wall is thick, so none can be skipped.
        let steps = max(Int((way.length / 0.04).rounded(.up)), 1)
        for _ in 0..<steps {
            let (before, wasBlocked) = (position, isBlocked)
            let wasLost = level(at: position) == nil
            position = pointwiseMin(pointwiseMax(position + way / Double(steps), limits.min), limits.max)
            self.push()
            if isBlocked, !wasBlocked { position = before }  // Too narrow to get through.
            guard let level = level(at: position) else {
                // Nothing to stand on, or the side of the stairs.
                if !wasLost { position = before }
                continue
            }
            ground = level
            floor =
                levels.filter { $0.elevation < ground + Self.climb }
                .max { $0.elevation < $1.elevation }?.floor ?? floor
        }
        settle(seconds: min(seconds, 0.25))
    }

    /// Moves out of walls by the shortest way, so walking into a wall at an angle slides along it.
    private mutating func push() {
        for _ in 0..<4 {
            var isFree = true
            for wall in walls where isBeside(wall) {
                guard let way = Self.way(out: wall, from: position, clearance: Self.radius) else { continue }
                position += way
                isFree = false
            }
            if isFree { return }
        }
    }

    private var isBlocked: Bool {
        walls.contains {
            isBeside($0) && Self.way(out: $0, from: position, clearance: Self.radius - 0.01) != nil
        }
    }

    /// At the height of someone who stands here.
    private func isBeside(_ wall: Obstacle) -> Bool {
        wall.heights.lowerBound < ground + 1.7 && wall.heights.upperBound > ground + 0.3
    }

    /// Nil when there is room enough.
    private static func way(out wall: Obstacle, from point: PlanPoint, clearance: Double) -> PlanPoint? {
        let line = wall.end - wall.start
        let length = line.length
        guard length > 0 else { return nil }
        let direction = line / length
        let normal = direction.perpendicular
        let along = direction.dot(point - wall.start)
        let across = normal.dot(point - wall.start)
        // The nearest point of the wall's outline seen from above.
        let nearest: PlanPoint = [
            min(max(along, 0), length), min(max(across, -wall.halfThickness), wall.halfThickness),
        ]
        let offset = PlanPoint(x: along, y: across) - nearest
        let distance = offset.length
        guard distance < clearance - 1e-9 else { return nil }
        if distance > 1e-9 {
            let way = offset * ((clearance - distance) / distance)
            return direction * way.x + normal * way.y
        }
        // Inside the wall: out through the nearer face.
        let side: Double = across < 0 ? -1 : 1
        return normal * (side * (wall.halfThickness + clearance) - across)
    }

    private static func obstacles(_ wall: Wall, at elevation: Double) -> [Obstacle] {
        let offset = wall.normal(.positive) * wall.shift
        var obstacles: [Obstacle] = []
        var from = 0.0
        func add(_ to: Double) {
            guard to - from > PlanGeometry.tolerance else { return }
            obstacles.append(
                Obstacle(
                    start: wall.start + wall.direction * from + offset,
                    end: wall.start + wall.direction * to + offset, halfThickness: wall.thickness / 2,
                    heights: elevation...elevation + max(wall.height, 0)))
        }
        let ways = wall.openings.filter { $0.kind != .window && $0.sill < 0.3 }
        for way in ways.sorted(by: { $0.center < $1.center }) {
            add(way.range.lowerBound)
            from = max(from, way.range.upperBound)
        }
        add(wall.length)
        return obstacles
    }
}
