import SDCatalog
import SDCore

/// Finds places for sockets, switches, lights and pipes from the furniture, the doors and the rooms.
///
/// Usual practice, not a code: what has to be where is for the electrician and the plumber to say.
public struct ConnectionPlanner {
    /// Something that is already there or was just suggested.
    private struct Point {
        let kind: Connection
        let item: PlacedItem
    }

    private let floor: Floor
    private let wishes: ConnectionWishes
    private let around: Surroundings
    private var points: [Point]
    private var found: [ConnectionSuggestion] = []

    /// - Parameter rooms: nil for the whole floor.
    /// - Returns: what is missing. Nothing for what is there already.
    public static func suggestions(
        for floor: Floor, rooms: Set<Room.ID>? = nil, _ items: [PlacedItem], _ wishes: ConnectionWishes
    ) -> [ConnectionSuggestion] {
        var planner = ConnectionPlanner(floor, items, wishes)
        for room in floor.rooms where rooms?.contains(room.id) ?? true { planner.plan(room) }
        return planner.found
    }

    private init(_ floor: Floor, _ items: [PlacedItem], _ wishes: ConnectionWishes) {
        self.floor = floor
        self.wishes = wishes
        around = Surroundings(floor, items)
        points = around.connections.compactMap { item in
            item.connection.map { Point(kind: $0, item: item) }
        }
    }

    private mutating func plan(_ room: Room) {
        let items = around.items.filter { around.room(at: $0.position)?.id == room.id }
        // What needs its own place first, and what can be anywhere last.
        if wishes.topics.contains(.water) { for item in items { water(item, room) } }
        if wishes.topics.contains(.lights) { lights(items, room) }
        if wishes.topics.contains(.kitchen) {
            for item in items { appliance(item, room) }
            counters(items, room)
        }
        if wishes.topics.contains(.media) { for item in items { screen(item, room) } }
        if wishes.topics.contains(.beds) { for item in items { bed(item, room) } }
        if wishes.topics.contains(.desks) { for item in items { desk(item, room) } }
        if wishes.topics.contains(.heating) { heating(items, room) }
        if wishes.topics.contains(.safety) { safety(items, room) }
        if wishes.topics.contains(.walls) { walls(items, room) }
    }

    // MARK: Placing

    /// The wall behind something, and where along it its middle is.
    private func back(of item: PlacedItem, within reach: Double = 0.25) -> (Surroundings.Face, Double)? {
        let back = item.position - item.front * (item.size.z / 2)
        let faces = around.faces(of: around.room(at: item.position)?.id).filter { face in
            face.normal.dot(item.front) > 0.99 && abs(face.distance(to: back)) < reach
                && face.range.contains(face.place(of: back))
        }
        return faces.min { abs($0.distance(to: back)) < abs($1.distance(to: back)) }
            .map { ($0, $0.place(of: back)) }
    }

    /// Puts a point on a wall, as close as possible to the wanted place.
    /// - Parameters:
    ///   - middle: how high its middle is.
    ///   - slack: how far it may move aside for windows, corners and other points.
    ///   - inReach: not behind furniture.
    /// - Returns: where along the wall it came to be.
    @discardableResult
    private mutating func put(
        _ id: String, _ topic: ConnectionWishes.Topic, on face: Surroundings.Face, at place: Double,
        middle: Double? = nil, slack: Double = 0.6, inReach: Bool = false, _ room: Room
    ) -> Double? {
        guard let entry = Catalog.item("point-" + id), let kind = entry.connection else { return nil }
        // Someone has thought of it already.
        let isThere = points.contains { point in
            let isHere = around.room(at: point.item.position)?.id == room.id
            guard point.kind == kind, isHere, point.item.front.dot(face.normal) > 0.99 else { return false }
            return abs(face.place(of: point.item.position) - place) < max(slack, 0.3)
                && abs(point.item.middleHeight - (middle ?? point.item.middleHeight)) < 0.35
        }
        guard !isThere else { return nil }

        var item = entry.placed(on: floor.id, at: face.point(at: place))
        item.angle = face.angle
        if let middle { item.elevation = middle - item.size.y / 2 }
        item = around.settled(item)
        let half = item.size.x / 2
        var steps: [Double] = [0]
        for step in stride(from: 0.02, through: max(slack, 0) + 1e-6, by: 0.02) { steps += [step, -step] }
        for shift in steps {
            let now = place + shift
            guard now - half > face.range.lowerBound + 0.04, now + half < face.range.upperBound - 0.04
            else { continue }
            item.position = face.point(at: now) + face.normal * (item.size.z / 2)
            guard !isOnOpening(item, now, face), !isTaken(item), !inReach || !isBehindFurniture(item),
                !kind.isLive || !isNearWater(item, room)
            else { continue }
            add(item, kind, topic, room)
            return now
        }
        return nil
    }

    private func isOnOpening(_ item: PlacedItem, _ place: Double, _ face: Surroundings.Face) -> Bool {
        face.holes.contains { hole in
            let low = hole.opening.sill - 0.05
            let high = hole.opening.sill + hole.opening.height + 0.05
            return abs(hole.center - place) < (hole.opening.width + item.size.x) / 2 + 0.06
                && item.heights.upperBound > low && item.heights.lowerBound < high
        }
    }

    private func isTaken(_ item: PlacedItem) -> Bool {
        points.contains { point in
            guard point.item.mount == .wall, point.item.front.dot(item.front) > 0.99 else { return false }
            let offset = point.item.position - item.position
            return abs(offset.dot(item.front)) < 0.1
                && abs(offset.dot(item.along)) < (point.item.size.x + item.size.x) / 2 + 0.01
                && abs(point.item.middleHeight - item.middleHeight) < (point.item.size.y + item.size.y) / 2
        }
    }

    private func isNearWater(_ item: PlacedItem, _ room: Room) -> Bool {
        guard item.heights.lowerBound < 2.25 else { return false }
        return around.items.contains { other in
            other.isWet && other.contains(item.position, margin: Guidance.wetArea.wanted)
                && around.room(at: other.position)?.id == room.id
        }
    }

    private func isBehindFurniture(_ item: PlacedItem) -> Bool {
        around.items.contains { other in
            guard !other.isSoft, !other.isLight, other.mount != .ceiling, other.mount != .surface,
                other.heights.lowerBound < item.middleHeight, other.heights.upperBound > item.middleHeight
            else { return false }
            return other.contains(item.position + item.front * 0.15, margin: 0.02)
        }
    }

    private mutating func add(
        _ item: PlacedItem, _ kind: Connection, _ topic: ConnectionWishes.Topic, _ room: Room
    ) {
        points.append(.init(kind: kind, item: item))
        found.append(.init(topic: topic, item: item, room: room.id))
    }

    /// On the floor or the ceiling.
    private mutating func put(
        _ id: String, _ topic: ConnectionWishes.Topic, at point: PlanPoint, unlessWithin reach: Double,
        _ room: Room
    ) {
        guard let entry = Catalog.item("point-" + id), let kind = entry.connection else { return }
        let isThere = points.contains { $0.kind == kind && ($0.item.position - point).length < reach }
        guard !isThere else { return }
        add(around.settled(entry.placed(on: floor.id, at: point)), kind, topic, room)
    }

    // MARK: Water

    private mutating func water(_ item: PlacedItem, _ room: Room) {
        guard let (face, place) = back(of: item) else { return }
        func pair(_ middle: Double, at center: Double, apart: Double = 0.15) {
            // Hot is on the left.
            put("water-hot", .water, on: face, at: center - apart / 2, middle: middle, slack: 0.1, room)
            put("water-cold", .water, on: face, at: center + apart / 2, middle: middle, slack: 0.1, room)
        }
        switch item.shape {
        case .kitchenSink, .insetSink, .washbasin:
            pair(0.55, at: place)
            put("drain", .water, on: face, at: place, middle: 0.45, slack: 0.1, room)
        case .vanity(let basins):
            for basin in 0..<max(basins, 1) {
                let center = place + ((Double(basin) + 0.5) / Double(max(basins, 1)) - 0.5) * item.size.x
                pair(0.55, at: center)
                put("drain", .water, on: face, at: center, middle: 0.45, slack: 0.1, room)
            }
        case .bathtub:
            pair(0.75, at: place)
            put("drain", .water, on: face, at: place, middle: 0.08, slack: 0.3, room)
        case .shower:
            pair(1.1, at: place)
            put("drain-floor", .water, at: item.position, unlessWithin: 0.5, room)
        case .toilet(let isWallHung):
            put(
                "water-cold", .water, on: face, at: place + (isWallHung ? 0 : 0.2),
                middle: isWallHung ? 1 : 0.65, slack: 0.3, room)
            put("drain-toilet", .water, on: face, at: place, middle: 0.22, slack: 0.1, room)
        case .bidet:
            pair(0.15, at: place, apart: 0.2)
            put("drain", .water, on: face, at: place, middle: 0.12, slack: 0.1, room)
        case .washer where !item.isDryer:
            put("water-cold", .water, on: face, at: place - 0.15, middle: 0.6, slack: 0.3, room)
            put("drain", .water, on: face, at: place + 0.15, middle: 0.6, slack: 0.3, room)
        default: break
        }
    }

    // MARK: Kitchen

    /// A socket for everything that plugs in.
    private mutating func appliance(_ item: PlacedItem, _ room: Room) {
        switch item.shape {
        case .fridge, .dishwasher, .oven, .washer, .hob, .hood, .cooker, .gadget(.chestFreezer): break
        // A tall housing for a fridge has the fridge inside.
        case .cabinet where item.catalogID == "fitted-fridge": break
        default: return
        }
        guard let (face, place) = back(of: item, within: 0.35) else { return }
        let cooks =
            switch item.shape {
            case .hob, .cooker: true
            default: false
            }
        if cooks {
            put("cooker", .kitchen, on: face, at: place, middle: 0.3, slack: 0.3, room)
        } else if case .hood = item.shape {
            let top = min(item.heights.upperBound + 0.08, 2.2)
            put("socket-1", .kitchen, on: face, at: place, middle: max(top, 1.9), slack: 0.3, room)
        } else {
            put("socket-1", .kitchen, on: face, at: place, middle: 0.3, slack: 0.3, room)
        }
    }

    /// Above the worktop, but not over the sink or the hob.
    private mutating func counters(_ items: [PlacedItem], _ room: Room) {
        func isCounter(_ item: PlacedItem) -> Bool {
            guard let entry = item.catalogItem, item.mount != .wall, item.size.z > 0.45 else { return false }
            return [.kitchen, .appliances].contains(entry.category)
                && (0.8...1.0).contains(item.heights.upperBound)
        }
        func span(_ item: PlacedItem, _ face: Surroundings.Face, _ margin: Double) -> ClosedRange<Double>? {
            let back = item.position - item.front * (item.size.z / 2)
            guard item.front.dot(face.normal) > 0.99, abs(face.distance(to: back)) < 0.3 else { return nil }
            let place = face.place(of: item.position)
            return place - item.size.x / 2 - margin...place + item.size.x / 2 + margin
        }
        // A washing machine on its own is no worktop.
        guard items.contains(where: { isCounter($0) && $0.catalogItem?.category == .kitchen }) else { return }
        for face in around.faces(of: room.id) {
            let counters = items.filter(isCounter).compactMap { span($0, face, 0.02) }
                .sorted { $0.lowerBound < $1.lowerBound }
            var rows: [ClosedRange<Double>] = []
            for range in counters {
                if let last = rows.last, range.lowerBound <= last.upperBound + 0.02 {
                    rows[rows.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
                } else {
                    rows.append(range)
                }
            }
            let blocked = items.compactMap { item -> ClosedRange<Double>? in
                switch item.shape {
                case .kitchenSink, .insetSink: span(item, face, 0.25)
                case .hob, .cooker: span(item, face, 0.1)
                default:
                    // Tall units stand in front of the wall.
                    item.mount != .wall && item.heights.upperBound > 1.1 && item.size.z > 0.3
                        ? span(item, face, 0.02) : nil
                }
            }
            for row in rows {
                for free in KitchenSite.subtract(blocked, from: row) {
                    let length = free.upperBound - free.lowerBound
                    guard length > 0.3 else { continue }
                    let count = max(Int((length / 1.3).rounded()), 1)
                    for index in 0..<count {
                        let place = free.lowerBound + (Double(index) + 0.5) / Double(count) * length
                        put(
                            "socket-2", .kitchen, on: face, at: place, middle: wishes.heights.counter,
                            slack: min(length / 2 - 0.1, 0.5), room)
                    }
                }
            }
        }
    }

    // MARK: Living

    private mutating func screen(_ item: PlacedItem, _ room: Room) {
        guard case .television(let stand) = item.shape, let (face, place) = back(of: item, within: 0.8) else {
            return
        }
        let height = stand == .none ? wishes.heights.screen : wishes.heights.sockets
        guard let first = put("socket-3", .media, on: face, at: place - 0.1, middle: height, room) else {
            return
        }
        put("network-1", .media, on: face, at: first + 0.17, middle: height, slack: 0.4, room)
        put("antenna", .media, on: face, at: first + 0.26, middle: height, slack: 0.4, room)
    }

    /// A socket on both sides, and a switch above one of them.
    private mutating func bed(_ item: PlacedItem, _ room: Room) {
        guard case .bed = item.shape, let (face, place) = back(of: item) else { return }
        // Within reach from the pillow, above a nightstand.
        let away = item.size.x / 2 + 0.2
        for side in item.size.x > 1.3 ? [-1.0, 1] : [1.0] {
            let wanted = place + side * away
            let other = place - side * away
            let fits = face.range.contains(wanted + side * 0.1)
            guard fits || item.size.x <= 1.3 else { continue }
            let at = put(
                "socket-2", .beds, on: face, at: fits ? wanted : other, middle: wishes.heights.bedside,
                slack: 0.15, room)
            let hasSwitch = points.contains { point in
                point.kind == .lightSwitch && point.item.front.dot(face.normal) > 0.99
                    && (point.item.position - face.point(at: wanted)).length < 0.5
            }
            if let at, !hasSwitch {
                put(
                    "switch-1", .beds, on: face, at: at, middle: wishes.heights.bedside + 0.1, slack: 0.02,
                    room)
            }
        }
    }

    private mutating func desk(_ item: PlacedItem, _ room: Room) {
        guard case .table(let table) = item.shape, let entry = item.catalogItem,
            entry.category == .tables, table.drawers > 0 || entry.keywords.contains("desk"),
            let (face, place) = back(of: item)
        else { return }
        put("socket-3", .desks, on: face, at: place - 0.15, middle: wishes.heights.sockets, room)
        put("network-1", .desks, on: face, at: place + 0.15, middle: wishes.heights.sockets, room)
    }

    // MARK: Rooms

    private mutating func lights(_ items: [PlacedItem], _ room: Room) {
        guard !room.type.isOutdoor else { return }
        var hasCeilingLight = false
        for item in items {
            guard case .lamp(let lamp) = item.shape else { continue }
            if item.mount == .ceiling {
                hasCeilingLight = true
                put("light-ceiling", .lights, at: item.position, unlessWithin: 0.4, room)
            } else if lamp == .wall, let (face, place) = back(of: item) {
                put("light-wall", .lights, on: face, at: place, middle: item.middleHeight, slack: 0.1, room)
            }
        }
        if !hasCeilingLight {
            let middle = PlanGeometry.labelPoint(in: floor.outline(of: room, .finished))
            put("light-ceiling", .lights, at: middle, unlessWithin: 1.5, room)
        }
        // At every way in, where the handle is, with a socket for the vacuum cleaner below.
        for face in around.faces(of: room.id) {
            for hole in face.holes where hole.opening.kind != .window && !leadsOutdoors(hole, from: room) {
                // One switch for doors next to each other.
                let middle = face.point(at: hole.center)
                let isNear = points.contains { point in
                    point.kind == .lightSwitch && (point.item.position - middle).length < 1.3
                        && around.room(at: point.item.position)?.id == room.id
                }
                guard !isNear else { continue }
                let side = handleSide(of: hole, face, room)
                let away = hole.opening.width / 2 + 0.15
                var at: Double?
                for (place, slack) in [(side * away, 0.1), (-side * away, 0.1), (side * (away + 0.8), 0.8)]
                where at == nil {
                    at = put(
                        "switch-1", .lights, on: face, at: hole.center + place,
                        middle: wishes.heights.switches, slack: slack, inReach: true, room)
                }
                guard let at, wishes.topics.contains(.walls), room.type != .bathroom, room.type != .toilet
                else { continue }
                put("socket-1", .walls, on: face, at: at, middle: wishes.heights.sockets, slack: 0.02, room)
            }
        }
    }

    private func leadsOutdoors(_ hole: Surroundings.Hole, from room: Room) -> Bool {
        floor.rooms.contains { other in
            other.id != room.id && other.type.isOutdoor && other.boundary.contains { $0.wall == hole.wall }
        }
    }

    /// Along the wall, towards the handle of the door.
    private func handleSide(of hole: Surroundings.Hole, _ face: Surroundings.Face, _ room: Room) -> Double {
        guard hole.opening.kind == .door, let wall = floor.wall(hole.wall) else {
            // Through an open passage, on the side with more wall.
            return hole.range.lowerBound - face.range.lowerBound
                > face.range.upperBound - hole.range.upperBound ? -1 : 1
        }
        let handle = floor.swing(of: hole.opening, in: wall).hingeAtStart ? 1.0 : -1
        return wall.direction.dot(face.direction) > 0 ? handle : -handle
    }

    /// Something to plug in on every long wall that has none yet.
    private mutating func walls(_ items: [PlacedItem], _ room: Room) {
        for item in items { basin(item, room) }
        guard [.living, .bedroom, .office, .kids, .hallway, .other, .kitchen, .laundry].contains(room.type)
        else {
            return
        }
        for face in around.faces(of: room.id) {
            let length = face.range.upperBound - face.range.lowerBound
            guard length > 1.8 else { continue }
            let hasOne = points.contains { point in
                point.kind == .socket && point.item.front.dot(face.normal) > 0.99
                    && around.room(at: point.item.position)?.id == room.id
                    && point.item.middleHeight < 1.3 && abs(face.distance(to: point.item.position)) < 0.1
            }
            guard !hasOne else { continue }
            let doors = face.holes.filter { $0.opening.sill < wishes.heights.sockets + 0.1 }.map(\.range)
            // Behind a wardrobe nobody reaches it.
            let furniture = items.compactMap { item -> ClosedRange<Double>? in
                let edge = face.distance(to: item.position) - item.reach(along: face.normal)
                guard item.mount != .ceiling, item.heights.lowerBound < wishes.heights.sockets,
                    !item.isSoft, !item.isLight, edge < 0.15
                else { return nil }
                let (place, half) = (face.place(of: item.position), item.reach(along: face.direction))
                return place - half...place + half
            }
            let free = KitchenSite.subtract(doors + furniture, from: face.range)
                .filter { $0.upperBound - $0.lowerBound > 0.3 }
            guard let best = free.max(by: { $0.upperBound - $0.lowerBound < $1.upperBound - $1.lowerBound })
            else { continue }
            let size = best.upperBound - best.lowerBound
            put(
                "socket-2", .walls, on: face, at: best.lowerBound + min(0.3, size / 2),
                middle: wishes.heights.sockets, slack: min(size / 2, 0.4), room)
        }
    }

    /// For a razor or a hair dryer, away from tub and shower.
    private mutating func basin(_ item: PlacedItem, _ room: Room) {
        switch item.shape {
        case .washbasin, .vanity: break
        default: return
        }
        guard let (face, place) = back(of: item) else { return }
        let away = item.size.x / 2 + 0.1
        for side in [place + away, place - away]
        where put(
            "socket-1", .walls, on: face, at: side, middle: wishes.heights.counter, slack: 0.15,
            inReach: true, room) != nil
        { return }
    }

    private mutating func heating(_ items: [PlacedItem], _ room: Room) {
        for item in items {
            switch item.shape {
            case .radiator, .towelRadiator:
                if let (face, place) = back(of: item) {
                    put(
                        "radiator", .heating, on: face, at: place, middle: max(item.elevation, 0.15),
                        slack: 0.3, room)
                }
            case .airConditioner:
                if let (face, place) = back(of: item) {
                    put("cooling", .heating, on: face, at: place, middle: item.middleHeight, slack: 0.3, room)
                    put(
                        "socket-1", .heating, on: face, at: place + item.size.x / 2 + 0.15,
                        middle: item.middleHeight, slack: 0.3, room)
                }
            default: break
            }
        }
        guard room.type == .living else { return }
        // Away from the sun and from drafts, next to a switch.
        let beside = points.first {
            $0.kind == .lightSwitch && around.room(at: $0.item.position)?.id == room.id
        }
        if let beside, let face = around.nearestFace(to: beside.item.position) {
            put(
                "thermostat", .heating, on: face, at: face.place(of: beside.item.position), middle: 1.5,
                slack: 0.3, inReach: true, room)
        } else if let face = around.faces(of: room.id).filter({ $0.holes.isEmpty }).max(by: {
            $0.range.upperBound < $1.range.upperBound
        }) {
            put(
                "thermostat", .heating, on: face, at: face.range.lowerBound + 0.3, middle: 1.5, slack: 1,
                inReach: true, room)
        }
    }

    private mutating func safety(_ items: [PlacedItem], _ room: Room) {
        if [.bedroom, .kids, .hallway].contains(room.type) {
            let outline = floor.outline(of: room, .finished)
            let middle = PlanGeometry.labelPoint(in: outline)
            // Half a metre from the lamp.
            let places = [PlanPoint(x: 0.5, y: 0), [0, 0.5], [-0.5, 0], [0, -0.5]].map { middle + $0 }
            let place = places.first { PlanGeometry.contains(outline, $0) } ?? middle
            // Hallways without a door between them share one.
            let hasOne = points.contains { point in
                guard point.kind == .smokeAlarm, let its = around.room(at: point.item.position) else {
                    return false
                }
                return its.id == room.id
                    || its.type == .hallway && room.type == .hallway
                        && (point.item.position - place).length < 4
            }
            if !hasOne { put("smoke", .safety, at: place, unlessWithin: 0.5, room) }
        }
        let hasWindow = around.faces(of: room.id).contains { face in
            face.holes.contains { $0.opening.kind == .window }
        }
        if [.bathroom, .toilet].contains(room.type), !hasWindow,
            let face = around.faces(of: room.id).max(by: { $0.range.upperBound < $1.range.upperBound })
        {
            let middle = (face.range.lowerBound + face.range.upperBound) / 2
            put(
                "fan", .safety, on: face, at: middle, middle: min(2.2, room.finishedHeight - 0.15),
                slack: 1.5, room)
        }
    }
}

extension PlacedItem {
    /// Water sprays around it.
    var isWet: Bool {
        switch shape {
        case .bathtub, .shower: true
        default: false
        }
    }

    fileprivate var isDryer: Bool { catalogItem?.keywords.contains("dryer") == true }
}
