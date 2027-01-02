import Foundation
import SDCatalog
import SDCore

/// Finds a sensible free place for a new item, so adding one takes a single tap.
public struct ItemSpots: Sendable {
    private let around: Surroundings
    /// Floor that doors need to open and people to pass.
    private let passages: [PlacedItem]
    private static let step = 0.1
    /// Only real places: nothing in front of a window, and nothing in the middle that belongs at a wall.
    var isStrict = false
    /// Also keeps things that could stand anywhere at a wall.
    var prefersWalls = false
    /// Rules out places for reasons of its own.
    var accepts: @Sendable (PlacedItem) -> Bool = { _ in true }

    /// - Parameter wells: stairs of the home. Nothing can stand over their openings.
    public init(_ floor: Floor, _ items: [PlacedItem], wells: [StairWell] = []) {
        let around = Surroundings(floor, items)
        self.around = around
        passages = around.passages + wells.filter { $0.above == floor.id }.flatMap(\.openings)
    }

    /// The room an item suits best: the largest of the right kind.
    public func room(for item: CatalogItem) -> Room? {
        let floor = around.floor
        func rank(_ room: Room) -> Double {
            (item.rooms.contains(room.type) ? 1000 : 0) + floor.area(of: room, .finished)
        }
        return floor.rooms.max { rank($0) < rank($1) }
    }

    /// Always returns a place. In a full room it is the middle, on top of what is there.
    public func place(_ item: CatalogItem, in room: Room) -> PlacedItem {
        find(item, in: room) ?? around.settled(new(item, in: room))
    }

    private func new(_ item: CatalogItem, in room: Room) -> PlacedItem {
        item.placed(
            on: around.floor.id, at: PlanGeometry.labelPoint(in: around.floor.outline(of: room, .finished)))
    }

    /// Nil when there is no free place.
    /// - Parameter besidePartner: only next to what it belongs to, like a nightstand to a bed.
    func find(_ item: CatalogItem, in room: Room, besidePartner: Bool = false) -> PlacedItem? {
        let new = new(item, in: room)
        if let spot = withPartner(new, room) { return around.settled(spot) }
        if besidePartner { return nil }
        let spot =
            switch item.mount {
            case .ceiling:
                nearMiddle(
                    new, room,
                    avoiding: (new.isConnection ? around.connections : around.items).filter {
                        $0.mount == .ceiling
                    })
            case .wall: item.isForWindows ? atWindow(new, room) ?? onWall(new, room) : onWall(new, room)
            case .surface: item.isBuiltIn ? inHousing(new, room) : onFurniture(new, room)
            case .floor:
                if item.prefersWall || prefersWalls {
                    onWall(new, room) ?? (isStrict ? nil : nearMiddle(new, room))
                } else {
                    nearMiddle(new, room)
                }
            }
        return spot.map(around.settled)
    }

    /// Whether something can stand there, without looking at the space around it.
    func isFree(_ item: PlacedItem, in room: Room) -> Bool {
        isFree(item, around.floor.outline(of: room, .finished))
    }

    // MARK: Kinds of places

    private func withPartner(_ item: PlacedItem, _ room: Room) -> PlacedItem? {
        let outline = around.floor.outline(of: room, .finished)
        let others = around.items.filter { around.room(at: $0.position)?.id == room.id }
        // A chair's seat goes under the table.
        let places = ItemPartners.places(for: item, among: others, around.faces(of: room.id)).map {
            // A lamp is over the table, not in it.
            item.mount == .ceiling ? around.settled($0) : $0
        }.filter {
            isFree($0, outline, tucksIn: true) && accepts($0) && !(isStrict && isInFrontOfHole($0, room))
        }
        return best(of: places, in: room)
    }

    /// Whether something at a wall covers a door, or a window above its sill.
    func isInFrontOfHole(_ item: PlacedItem, _ room: Room) -> Bool {
        let back = item.position - item.front * (item.size.z / 2)
        return around.faces(of: room.id).contains { face in
            face.normal.dot(item.front) > 0.99 && abs(face.distance(to: back)) < 0.1
                && covers(item, face, false)
        }
    }

    // MARK: Comfort

    /// The first place that leaves enough space around it and to get there, or the one that is least bad.
    /// - Parameter places: the nicest first.
    private func best(of places: [PlacedItem], in room: Room) -> PlacedItem? {
        guard let first = places.first, places.count > 1, first.mount == .floor, !first.isSoft,
            !first.isLight
        else { return places.first }
        let before = trouble(around.items, room)
        var tried: [(item: PlacedItem, trouble: Double)] = []
        for place in places where tried.count < 24 {
            // A few centimetres to the side it's the same.
            let isNew = tried.allSatisfy {
                ($0.item.position - place.position).length > 0.35 || abs($0.item.front.dot(place.front)) < 0.9
            }
            guard isNew else { continue }
            let trouble = trouble(around.items + [place], room) - before
            if trouble <= 0 { return place }
            tried.append((place, trouble))
        }
        return tried.min { $0.trouble < $1.trouble }?.item
    }

    private func trouble(_ items: [PlacedItem], _ room: Room) -> Double {
        DesignChecker.findings(in: room, on: around.floor, items, isRough: isStrict).reduce(0) {
            sum, finding in
            switch finding.severity {
            case .problem: sum + 1
            case .tight: sum + 0.2
            case .hint: sum + 0.05
            }
        }
    }

    private func onWall(_ item: PlacedItem, _ room: Room) -> PlacedItem? {
        onWall(item, room, atWindows: false) ?? (isStrict ? nil : onWall(item, room, atWindows: true))
    }

    private func onWall(_ item: PlacedItem, _ room: Room, atWindows: Bool) -> PlacedItem? {
        let isWide = item.size.x >= 1.3
        let related = around.items.filter { other in
            around.room(at: other.position)?.id == room.id && belongTogether(item, other)
        }
        let outline = around.floor.outline(of: room, .finished)
        var found: [(item: PlacedItem, cost: Double)] = []
        for face in around.faces(of: room.id) {
            let (low, high) = (face.range.lowerBound, face.range.upperBound)
            let last = high - low - item.size.x
            guard last > -1e-6 else { continue }
            // Next to what is there, in the middle, and everywhere in between.
            var places = Array(stride(from: 0, through: max(last, 0), by: Self.step)) + [last, last / 2]
            for other in around.items where abs(face.angle.distance(to: other.angle)) < 0.01 {
                let middle = face.place(of: other.position) - low
                places += [
                    middle + other.size.x / 2, middle - other.size.x / 2 - item.size.x,
                    middle - item.size.x / 2,
                ].filter { $0 >= 0 && $0 <= last }
            }
            for start in places {
                var candidate = item
                candidate.angle = face.angle
                candidate.position =
                    face.point(at: low + start + item.size.x / 2) + face.normal * (item.size.z / 2)
                guard isFree(candidate, outline), !covers(candidate, face, atWindows), accepts(candidate)
                else { continue }
                let fromMiddle = abs(start - last / 2)
                let fromCorner = min(start, last - start)
                var cost = (isWide ? fromMiddle : fromCorner) - 0.5 * (high - low)
                if let near = related.map({ edgeDistance(candidate, $0) }).min() {
                    cost = near * 3 + cost / 10
                }
                found.append((candidate, cost))
            }
        }
        return best(of: found.sorted { $0.cost < $1.cost }.map(\.item), in: room)
    }

    private func edgeDistance(_ a: PlacedItem, _ b: PlacedItem) -> Double {
        let offset = b.position - a.position
        // Above a hob is the right place for a hood.
        if a.mount == .wall || b.mount == .wall { return abs(a.along.dot(offset)) + abs(a.front.dot(offset)) }
        let (x, y) = (abs(a.along.dot(offset)), abs(a.front.dot(offset)))
        return max(x - a.reach(along: a.along) - b.reach(along: a.along), 0)
            + max(y - a.reach(along: a.front) - b.reach(along: a.front), 0)
            + (abs(sin(a.angle - b.angle)) > 0.1 ? 0.2 : 0)
    }

    private func belongTogether(_ a: PlacedItem, _ b: PlacedItem) -> Bool {
        guard let a = a.catalogItem, let b = b.catalogItem else { return false }
        func isKitchen(_ item: CatalogItem) -> Bool {
            item.category == .kitchen || item.category == .appliances && item.rooms.contains(.kitchen)
        }
        if case .hood = a.shape {
            return switch b.shape {
            case .hob, .cooker: true
            default: false
            }
        }
        return isKitchen(a) && isKitchen(b) && a.mount == b.mount
    }

    private func atWindow(_ item: PlacedItem, _ room: Room) -> PlacedItem? {
        for face in around.faces(of: room.id) {
            for hole in face.holes where hole.opening.kind == .window {
                guard let item = fitted(item, to: hole, in: face, room), !isTaken(item) else { continue }
                return item
            }
        }
        return nil
    }

    private func isTaken(_ item: PlacedItem) -> Bool {
        around.items.contains {
            $0.catalogItem?.isForWindows == true && $0.overlaps(item) && $0.heights.overlaps(item.heights)
        }
    }

    /// Nil when it doesn't fit under the window.
    private func fitted(
        _ item: PlacedItem, to hole: Surroundings.Hole, in face: Surroundings.Face, _ room: Room
    ) -> PlacedItem? {
        var item = item
        let opening = hole.opening
        switch item.shape {
        case .curtain:
            let top = min(opening.sill + opening.height + 0.15, room.finishedHeight)
            item.size = clamped(item, [opening.width + 0.4, top, item.size.z])
            item.elevation = max(top - item.size.y, 0)
        case .blind:
            item.size = clamped(item, [opening.width + 0.05, opening.height + 0.1, item.size.z])
            item.elevation = opening.sill + opening.height + 0.05 - item.size.y
        default:
            guard opening.sill > item.elevation + 0.2 else { return nil }
            item.size = clamped(
                item, [item.size.x, min(item.size.y, opening.sill - item.elevation - 0.08), item.size.z])
        }
        item.angle = face.angle
        item.position = face.point(at: hole.center) + face.normal * (item.size.z / 2)
        return item
    }

    // MARK: Curtains and blinds

    /// A curtain or a blind in the right size for a window. Nil when no room is at the window.
    public func dressing(_ item: CatalogItem, for window: Opening.ID) -> PlacedItem? {
        guard let (face, hole, room) = place(of: window) else { return nil }
        let new = item.placed(on: around.floor.id, at: face.point(at: hole.center))
        return fitted(new, to: hole, in: face, room).map(around.settled)
    }

    /// The curtains and blinds that hang at a window.
    public func dressings(at window: Opening.ID) -> [PlacedItem] {
        guard let (face, hole, _) = place(of: window) else { return [] }
        return around.items.filter { item in
            guard item.catalogItem?.hangsAtWindows == true, item.front.dot(face.normal) > 0.99 else {
                return false
            }
            let depth = face.normal.dot(item.position - face.point(at: hole.center))
            return depth > -0.05 && depth < 0.3
                && abs(face.place(of: item.position) - hole.center) < (hole.opening.width + item.size.x) / 2
        }
    }

    private func place(of window: Opening.ID) -> (Surroundings.Face, Surroundings.Hole, Room)? {
        for room in around.floor.rooms {
            for face in around.faces(of: room.id) {
                if let hole = face.holes.first(where: { $0.opening.id == window }) {
                    return (face, hole, room)
                }
            }
        }
        return nil
    }

    private func clamped(_ item: PlacedItem, _ size: SIMD3<Double>) -> SIMD3<Double> {
        item.catalogItem?.clamped(size) ?? size
    }

    private func onFurniture(_ item: PlacedItem, _ room: Room) -> PlacedItem? {
        let carriers = around.items.filter {
            $0.catalogItem?.carries == true && $0.heights.upperBound <= 1.1
                && around.room(at: $0.position)?.id == room.id
                && $0.size.x >= item.size.x && $0.size.z >= item.size.z * 0.8
        }
        for carrier in carriers.sorted(by: { $0.size.x < $1.size.x }) {
            for shift in [0, -0.25, 0.25, -0.4, 0.4] {
                var item = item
                item.angle = carrier.angle
                item.position =
                    carrier.position + carrier.along * (shift * (carrier.size.x - item.size.x))
                item.elevation = carrier.heights.upperBound
                let isTaken = around.items.contains {
                    $0.id != carrier.id && $0.overlaps(item) && $0.heights.overlaps(item.heights)
                        && $0.heights.upperBound > item.elevation + 0.01
                }
                if !isTaken { return item }
            }
        }
        var item = item
        item.elevation = 0
        return nearMiddle(item, room)
    }

    /// In a base cabinet, or a tall one.
    private func inHousing(_ item: PlacedItem, _ room: Room) -> PlacedItem? {
        let isHob = if case .hob = item.shape { true } else { false }
        let housings = around.items.filter { other in
            guard case .cabinet = other.shape, around.room(at: other.position)?.id == room.id,
                other.size.z > 0.5, other.size.x >= item.size.x - 0.01
            else { return false }
            return isHob
                ? abs(other.heights.upperBound - item.heights.upperBound) < 0.03
                : other.heights.upperBound > item.heights.upperBound
        }
        for housing in housings {
            var item = item
            item.angle = housing.angle
            item.position =
                housing.position + housing.front * (isHob ? 0 : (housing.size.z - item.size.z) / 2)
            let isTaken = around.items.contains {
                $0.id != housing.id && $0.overlaps(item) && $0.heights.overlaps(item.heights)
            }
            if !isTaken { return item }
        }
        return onWall(item, room)
    }

    /// The free place closest to the middle.
    private func nearMiddle(_ item: PlacedItem, _ room: Room, avoiding others: [PlacedItem]? = nil)
        -> PlacedItem?
    {
        let outline = around.floor.outline(of: room, .finished)
        guard let bounds = PlanGeometry.bounds(outline) else { return nil }
        let middle = PlanGeometry.labelPoint(in: outline)
        let base = around.faces(of: room.id).max { $0.range.upperBound < $1.range.upperBound }?.angle ?? 0
        // Counted from the middle, so that the middle itself is one of the places.
        func steps(_ low: Double, _ middle: Double, _ high: Double) -> [Double] {
            (Int((low - middle) / Self.step)...Int((high - middle) / Self.step)).map {
                middle + Double($0) * Self.step
            }
        }
        var found: [(item: PlacedItem, cost: Double)] = []
        // Long things lie along the longest wall.
        let turns = item.size.z > item.size.x ? [Double.pi / 2, 0] : [0, Double.pi / 2]
        for turn in turns {
            var candidate = item
            candidate.angle = base + turn
            for x in steps(bounds.min.x, middle.x, bounds.max.x) {
                for y in steps(bounds.min.y, middle.y, bounds.max.y) {
                    candidate.position = [x, y]
                    let cost = (candidate.position - middle).length + (turn != turns[0] ? 0.05 : 0)
                    guard isFree(candidate, outline, others), accepts(candidate) else { continue }
                    found.append((candidate, cost))
                }
            }
        }
        return best(of: found.sorted { $0.cost < $1.cost }.map(\.item), in: room)
    }

    // MARK: Checks

    private func isFree(
        _ item: PlacedItem, _ outline: [PlanPoint], _ others: [PlacedItem]? = nil, tucksIn: Bool = false
    )
        -> Bool
    {
        let corners = item.footprint.map { $0 + (item.position - $0) * 0.01 }
        guard corners.allSatisfy({ PlanGeometry.contains(outline, $0) }) else { return false }
        if item.catalogItem?.isRug == true {
            return !(others ?? around.items).contains { $0.catalogItem?.isRug == true && $0.overlaps(item) }
        }
        if item.mount != .ceiling, item.elevation < 2, passages.contains(where: { $0.overlaps(item) }) {
            return false
        }
        return !(others ?? around.items + (item.isConnection ? around.connections : [])).contains {
            $0.catalogItem?.isRug != true && $0.overlaps(item, tolerance: tucksIn ? 0.16 : 1e-3)
                && $0.heights.lowerBound < item.heights.upperBound - 1e-3
                && item.heights.lowerBound < $0.heights.upperBound - 1e-3
        }
    }

    /// True when an item would stand in front of a door, or of a window if that matters.
    private func covers(_ item: PlacedItem, _ face: Surroundings.Face, _ atWindows: Bool) -> Bool {
        let place = face.place(of: item.position)
        let own = place - item.size.x / 2 + 1e-3...place + item.size.x / 2 - 1e-3
        return face.holes.contains { hole in
            (!atWindows || hole.opening.kind != .window) && own.overlaps(hole.range)
                && item.heights.upperBound > hole.opening.sill + 0.05
                && item.heights.lowerBound < hole.opening.sill + hole.opening.height
        }
    }
}

extension Double {
    /// The shortest turn to another angle.
    fileprivate func distance(to other: Double) -> Double { (other - self).remainder(dividingBy: 2 * .pi) }
}
