import Foundation
import SDCatalog
import SDCore

/// What someone wants from a furnished room.
public struct FurnishingWishes: Sendable, Hashable {
    public var style = RoomStyle.scandinavian
    /// Of `RoomPalette`.
    public var palette: RoomPalette.ID
    /// Adds only what is missing. Otherwise loose furniture makes room for new.
    public var keepsFurniture = true
    /// Adds furniture at all. False is for colours alone.
    public var hasFurniture = true
    /// Paints walls, lays floors and colours the furniture.
    public var hasColors = true

    public init(_ style: RoomStyle = .scandinavian) {
        self.style = style
        palette = style.palettes[0].id
    }
}

/// One way to furnish one room.
public struct FurnishedRoom: Sendable, Equatable, Identifiable {
    public let id: Room.ID
    public internal(set) var added: [PlacedItem] = []
    public internal(set) var removed: [PlacedItem.ID] = []
    public internal(set) var kitchen: Kitchen?
    /// What the space check says about it.
    public internal(set) var findings: [Finding] = []
    var score = 0.0
    var anchor: PlacedItem?

    /// A room that stays as it is.
    public init(id: Room.ID) { self.id = id }
}

/// Furnishes a room by rule: the big piece goes where it has the best place, everything else around it,
/// and only what leaves space for doors, ways and people.
///
/// The same room and wishes always give the same result. Nothing is random and nothing is asked of a
/// server.
public struct Furnisher: Sendable {
    private let floor: Floor
    private let room: Room
    private let wishes: FurnishingWishes
    /// What stays, in this room and next to it.
    private let fixed: [PlacedItem]
    private let removed: [PlacedItem.ID]
    private let wells: [StairWell]
    private let recipe: Recipe
    private let area: Double

    /// - Parameters:
    ///   - items: of the whole home.
    ///   - eatsElsewhere: there is another room with space for a dining table.
    public init(
        _ floor: Floor, _ room: Room, _ items: [PlacedItem], _ wishes: FurnishingWishes,
        wells: [StairWell] = [], eatsElsewhere: Bool
    ) {
        // The next rooms only cost time.
        let alone = floor.keeping([room.id]) ?? floor
        self.floor = alone
        self.room = alone.rooms.first { $0.id == room.id } ?? room
        self.wishes = wishes
        self.wells = wells
        let here = items.filter { $0.floor == floor.id && floor.room(at: $0.position)?.id == room.id }
        let goes = wishes.keepsFurniture || !wishes.hasFurniture ? [] : here.filter(Self.isLoose)
        removed = goes.map(\.id)
        let gone = Set(goes.map(\.id))
        fixed = here.filter { !gone.contains($0.id) }
        area = floor.area(of: room, .finished)
        recipe = Recipe(for: room.type, area: area, eatsElsewhere: eatsElsewhere)
    }

    /// Whether it makes room when everything is furnished anew. What has pipes, what was built to
    /// measure and what is locked stays.
    public static func isLoose(_ item: PlacedItem) -> Bool {
        guard !item.isLocked, !item.isConnection, item.joinery == nil, item.group == nil,
            let entry = item.catalogItem
        else { return false }
        switch entry.category {
        case .kitchen, .appliances, .bathroom, .heating, .connections: return false
        default: return BuiltIn(catalogID: entry.id) == nil
        }
    }

    // MARK: Searching

    /// The best ways to furnish the room, each with its largest piece somewhere else.
    public func proposals(_ count: Int = 3) async -> [FurnishedRoom] {
        let start = withFittings()
        guard let anchor = recipe.anchor, !has(anchor.role, in: fixed + start.added) else {
            return [finish(complete(start))]
        }
        var found: [FurnishedRoom] = []
        for entry in candidates(for: anchor) {
            let places = anchorPlaces(entry, among: fixed + start.added)
            found = await withTaskGroup(of: (Int, FurnishedRoom).self) { group in
                for (index, place) in places.prefix(10).enumerated() {
                    var room = start
                    room.anchor = place
                    room.added.append(place)
                    group.addTask { [room] in (index, complete(room)) }
                }
                var all: [(Int, FurnishedRoom)] = []
                for await one in group { all.append(one) }
                return all.sorted { $0.0 < $1.0 }.map(\.1)
            }
            if Task.isCancelled { return [] }
            // A smaller one only when the larger one leaves no good room.
            if let best = found.map(\.score).max(), best > anchor.weight { break }
        }
        guard !found.isEmpty else { return [finish(complete(start))] }
        var chosen: [FurnishedRoom] = []
        for room in found.sorted(by: { $0.score > $1.score }) where chosen.count < count {
            let isNew = chosen.allSatisfy { other in
                guard let a = room.anchor, let b = other.anchor else { return false }
                return (a.position - b.position).length > 0.7 || a.front.dot(b.front) < 0.9
            }
            // A much worse one is no alternative.
            guard isNew, chosen.isEmpty || room.score > chosen[0].score - 1.5 else { continue }
            chosen.append(room)
        }
        return chosen.map(finish)
    }

    /// Kitchens and bathrooms have planners of their own.
    private func withFittings() -> FurnishedRoom {
        var result = FurnishedRoom(id: room.id)
        result.removed = removed
        guard wishes.hasFurniture else { return result }
        if room.type == .kitchen, !has(.kitchen, in: fixed) {
            var kitchen = Kitchen(floor: floor.id, room: room.id)
            if wishes.hasColors, let palette { kitchen.style = palette.applied(to: kitchen.style) }
            if let plan = KitchenPlanner(floor, room).plan(kitchen) {
                result.kitchen = plan.kitchen
                result.added = KitchenBuilder.pieces(of: plan.kitchen, in: floor)
            }
        }
        if room.type == .bathroom || room.type == .toilet, !fixed.contains(where: Self.hasPipes) {
            let wishes = BathroomWishes(for: room, in: floor, among: fixed)
            result.added = BathroomPlanner(floor, room, wishes, among: fixed).plans(1).first?.items ?? []
        }
        return result
    }

    private static func hasPipes(_ item: PlacedItem) -> Bool {
        switch item.shape {
        case .toilet, .washbasin, .vanity, .bathtub, .shower: true
        default: false
        }
    }

    private var palette: RoomPalette? { RoomPalette.item(wishes.palette) }

    private func has(_ role: FurnishingRole, in items: [PlacedItem]) -> Bool {
        number(of: role, in: items) > 0
    }

    private func number(of role: FurnishingRole, in items: [PlacedItem]) -> Int {
        items.count { FurnishingRole($0) == role }
    }

    /// What fits the room's size, the largest first, and of one size what fits the style.
    private func candidates(for want: Recipe.Want) -> [CatalogItem] {
        let styles = wishes.style.catalogStyles
        func rank(_ item: CatalogItem) -> Int {
            styles.firstIndex { item.styles.contains($0) } ?? styles.count
        }
        return want.sizes.filter { $0.from <= area }.flatMap { size -> [CatalogItem] in
            let items = size.ids.compactMap(Catalog.item)
            let best = items.enumerated().min {
                (rank($0.element), $0.offset) < (rank($1.element), $1.offset)
            }
            return best.map { [$0.element] } ?? []
        }
    }

    // MARK: The largest piece

    private func anchorPlaces(_ entry: CatalogItem, among others: [PlacedItem]) -> [PlacedItem] {
        let spots = ItemSpots(floor, others, wells: wells)
        let around = Surroundings(floor, others)
        var places: [(item: PlacedItem, cost: Double)] = []
        for face in around.faces(of: room.id) {
            var item = entry.placed(on: floor.id, at: face.start)
            item.angle = face.angle
            let half = item.size.x / 2
            for stretch in Self.stretches(of: face)
            where stretch.upperBound - stretch.lowerBound > item.size.x {
                let (low, high) = (stretch.lowerBound + half, stretch.upperBound - half)
                // In the middle, with space for a nightstand or a lamp at either end, and in the corners.
                var spotsAlong = [(low + high) / 2, low, high]
                if high - low > 1.3 { spotsAlong += [low + 0.6, high - 0.6] }
                for place in spotsAlong {
                    for gap in gaps(behind: entry, at: face, place, around) {
                        item.position = face.point(at: place) + face.normal * (item.size.z / 2 + gap)
                        guard spots.isFree(item, in: room) else { continue }
                        places.append((item, discomfort(of: item, at: face, gap, around)))
                    }
                }
            }
        }
        return places.sorted { $0.cost < $1.cost }.map(\.item)
    }

    /// The wall between doors.
    private static func stretches(of face: Surroundings.Face) -> [ClosedRange<Double>] {
        var result: [ClosedRange<Double>] = []
        var start = face.range.lowerBound
        let doors = face.holes.filter { $0.opening.kind != .window }
            .sorted { $0.range.lowerBound < $1.range.lowerBound }
        for door in doors {
            if door.range.lowerBound > start { result.append(start...door.range.lowerBound) }
            start = max(start, door.range.upperBound)
        }
        if face.range.upperBound > start { result.append(start...face.range.upperBound) }
        return result
    }

    private func isSofa(_ entry: CatalogItem) -> Bool { FurnishingRole(entry) == .sofa }

    /// A sofa in a deep room stands free, with a way behind it. Otherwise the screen is too far away.
    private func gaps(
        behind entry: CatalogItem, at face: Surroundings.Face, _ place: Double, _ around: Surroundings
    ) -> [Double] {
        guard isSofa(entry), let depth = depth(from: face, at: place, around) else { return [0] }
        let free = depth - entry.size.z - 3.2
        return free > 0.9 ? [0, free] : [0]
    }

    /// From a wall to the one across.
    private func depth(from face: Surroundings.Face, at place: Double, _ around: Surroundings) -> Double? {
        let from = face.point(at: place)
        return opposite(face, from, around).map { $0.distance(to: from) }
    }

    private func opposite(_ face: Surroundings.Face, _ point: PlanPoint, _ around: Surroundings)
        -> Surroundings.Face?
    {
        around.faces(of: room.id).filter { other in
            other.normal.dot(face.normal) < -0.99 && other.range.contains(other.place(of: point))
                && other.distance(to: point) > 1
        }.min { $0.distance(to: point) < $1.distance(to: point) }
    }

    /// What a designer would say against a place for a bed, a sofa or a desk. Lower is better.
    private func discomfort(
        of item: PlacedItem, at face: Surroundings.Face, _ gap: Double, _ around: Surroundings
    ) -> Double {
        let place = face.place(of: item.position)
        let own = place - item.size.x / 2...place + item.size.x / 2
        var cost = 0.0
        let windows = face.holes.filter { $0.opening.kind == .window && $0.range.overlaps(own) }
        switch FurnishingRole(item) {
        case .bed:
            // A draught at the head, and no way to the window.
            if !windows.isEmpty { cost += 0.7 }
            // Seen from the door with the feet first.
            for other in around.faces(of: room.id) {
                for door in other.holes where door.opening.kind != .window {
                    let middle = other.point(at: door.center)
                    let along = abs(item.along.dot(middle - item.position))
                    if other.normal.dot(face.normal) < -0.9, along < item.size.x / 2 { cost += 0.3 }
                    cost += max(1.5 - (middle - item.position).length, 0) * 0.3
                }
            }
            // A double bed is made and left from both sides.
            let (left, right) = (
                own.lowerBound - face.range.lowerBound, face.range.upperBound - own.upperBound
            )
            if item.size.x > 1.3, min(left, right) < 0.5 { cost += 0.6 }
            // A single one is calmer in a corner, and leaves more floor to play on.
            if item.size.x <= 1.3, min(left, right) > 0.05 { cost += 0.4 }
        case .sofa:
            guard let screen = opposite(face, item.position, around) else { return cost + 1 }
            let distance = screen.distance(to: item.position) - item.size.z / 2
            cost += max(2 - distance, 0) + max(distance - 3.8, 0) * 0.5
            let middle = screen.place(of: item.position)
            let behindScreen = middle - 0.9...middle + 0.9
            for hole in screen.holes where hole.range.overlaps(behindScreen) {
                // Nobody sees a picture in front of a bright window, and no cabinet fits in front of a door.
                cost += hole.opening.kind == .window ? 0.5 : 1
            }
            if gap > 0 { cost += 0.15 }
        case .desk:
            // Light from the side is best, from the front it is fine.
            if !windows.isEmpty { cost -= 0.1 }
            let beside = around.faces(of: room.id).contains { other in
                abs(other.normal.dot(face.normal)) < 0.1
                    && other.holes.contains { $0.opening.kind == .window }
            }
            if beside { cost -= 0.3 }
        default: break
        }
        // The middle of a wall looks calmer than next to its middle.
        let middle = (face.range.lowerBound + face.range.upperBound) / 2
        return cost + min(abs(place - middle), 1.5) * 0.08
    }

    // MARK: Everything else

    private func complete(_ start: FurnishedRoom) -> FurnishedRoom {
        var result = start
        guard wishes.hasFurniture else { return result }
        var trouble = trouble(fixed + result.added)
        if let anchor = result.anchor, let want = recipe.anchor {
            let face = Surroundings(floor, []).faces(of: room.id).first { $0.normal.dot(anchor.front) > 0.99 }
            result.score =
                want.weight
                - (face.map { discomfort(of: anchor, at: $0, 0, Surroundings(floor, fixed)) } ?? 0)
        }
        result.score -= trouble * 1.5
        for want in recipe.wants {
            let all = fixed + result.added
            if let partner = want.with, !has(partner, in: all) { continue }
            let there = number(of: want.role, in: all)
            switch want.place {
            case .windows:
                let new = dressings(want, all)
                result.added += new
                trouble = self.trouble(fixed + result.added)
                result.score += new.isEmpty ? 0 : want.weight
            case .above(let role):
                guard there == 0, let item = hung(want, above: role, all) else { continue }
                result.added.append(item)
                trouble = self.trouble(fixed + result.added)
                result.score += want.weight
            case .anywhere, .partner, .wall, .aroundTable:
                var wanted = want.count
                if case .aroundTable = want.place {
                    wanted = min(seats(in: all), want.count > 1 ? want.count : 8)
                }
                // One kind for all of them.
                var chosen: CatalogItem?
                for _ in 0..<max(wanted - there, 0) {
                    let entries = chosen.map { [$0] } ?? candidates(for: want)
                    guard let (item, added) = place(entries, want, fixed + result.added, trouble) else {
                        break
                    }
                    chosen = item.catalogItem
                    result.added.append(item)
                    trouble += added
                    result.score += want.weight - added * 1.5
                }
                if want.isNeeded, let partner = want.with, chosen == nil, there == 0 {
                    drop(partner, from: &result)
                    trouble = self.trouble(fixed + result.added)
                }
            }
        }
        return result
    }

    /// Takes back what turned out to be useless.
    private func drop(_ role: FurnishingRole, from room: inout FurnishedRoom) {
        let gone = room.added.filter { FurnishingRole($0) == role && $0.id != room.anchor?.id }
        room.added.removeAll { item in gone.contains { $0.id == item.id } }
        room.score -= Double(gone.count) * (recipe.wants.first { $0.role == role }?.weight ?? 0)
    }

    private func place(
        _ entries: [CatalogItem], _ want: Recipe.Want, _ items: [PlacedItem], _ before: Double
    ) -> (PlacedItem, Double)? {
        var spots = ItemSpots(floor, items, wells: wells)
        spots.isStrict = true
        if case .wall = want.place { spots.prefersWalls = true }
        let rule = Self.rule(for: want.role, items) ?? { _ in true }
        spots.accepts = rule
        if want.role == .screenCabinet {
            // The screen on it isn't in front of a window either.
            let (windows, room) = (spots, room)
            spots.accepts = { item in
                var withScreen = item
                withScreen.size.y = max(item.size.y, 1.2)
                return rule(item) && !windows.isInFrontOfHole(withScreen, room)
            }
        }
        if want.role == .diningTable {
            // With space for people to sit at both sides.
            let (free, room) = (spots, room)
            spots.accepts = { item in
                var seated = item
                seated.size.z += 1.2
                return rule(item) && free.isFree(seated, in: room)
            }
        }
        let besidePartner = if case .partner = want.place { true } else { false }
        for entry in entries {
            guard !isCrowded(items, with: entry, want),
                let item = spots.find(entry, in: room, besidePartner: besidePartner)
            else { continue }
            let added = trouble(items + [item]) - before
            // One tight place is worth a wardrobe, but not a plant.
            if added <= min(want.weight * 0.3, 0.45) + 1e-9 { return (item, max(added, 0)) }
        }
        return nil
    }

    /// What a place must be like, apart from being free.
    private static func rule(for role: FurnishingRole, _ items: [PlacedItem])
        -> (@Sendable (PlacedItem) -> Bool)?
    {
        if role == .rug {
            // A sofa may stand on its edge, but a cabinet would tilt.
            let heavy = items.filter {
                $0.mount == .floor && ![.sofa, .bed, .rug].contains(FurnishingRole($0))
            }
            return { item in !heavy.contains { $0.overlaps(item) && $0.size.y > 0.6 } }
        }
        guard let sofa = items.first(where: { FurnishingRole($0) == .sofa }) else { return nil }
        switch role {
        case .screenCabinet, .screen:
            // Seen from the sofa without turning around.
            return { item in
                let way = item.position - sofa.position
                return way.dot(sofa.front) > 1.2 && abs(way.dot(sofa.along)) < 1.6
                    && item.front.dot(sofa.front) < 0.1
            }
        case .armchair, .plant, .floorLamp:
            // Not in the way of the picture.
            guard let screen = items.first(where: { FurnishingRole($0) == .screen }) else { return nil }
            let way = screen.position - sofa.position
            let (length, side) = (way.length, way.normalized)
            return { item in
                let offset = item.position - sofa.position
                let along = offset.dot(side)
                let beside = (offset - side * along).length
                return along < 0 || along > length || beside > item.reach(along: side.perpendicular) + 0.5
            }
        case .diningTable:
            // Not between the sofa and the screen, nor on the rug. Chairs need space on top of that.
            let screen = items.first { FurnishingRole($0) == .screenCabinet }
            let rug = items.first { FurnishingRole($0) == .rug && $0.overlaps(sofa) }
            let side = max(sofa.size.x, rug.map { 2 * $0.reach(along: sofa.along) } ?? 0) / 2
            let depth = screen.map { ($0.position - sofa.position).dot(sofa.front) } ?? 2.4
            return { item in
                let way = item.position - sofa.position
                let (x, y) = (abs(way.dot(sofa.along)), way.dot(sofa.front))
                let isBeside = x - item.reach(along: sofa.along) > side + 0.3
                let isBehind = y + item.reach(along: sofa.front) < -sofa.size.z / 2 - 0.5
                let isBeyond = y - item.reach(along: sofa.front) > depth + 0.5
                return isBeside || isBehind || isBeyond
            }
        default: return nil
        }
    }

    /// People need floor as well. What isn't important stops before the room is full.
    private func isCrowded(_ items: [PlacedItem], with entry: CatalogItem, _ want: Recipe.Want) -> Bool {
        guard entry.mount == .floor, !entry.isRug, want.weight < 0.8 else { return false }
        func base(_ size: SIMD3<Double>) -> Double { size.x * size.z }
        let used = items.filter { $0.mount == .floor && $0.catalogItem?.isRug != true }
            .reduce(0) { $0 + base($1.size) }
        return (used + base(entry.size)) / max(area, 1) > 0.25 + want.weight * 0.4
    }

    private func trouble(_ items: [PlacedItem]) -> Double {
        DesignChecker.findings(on: floor, items, wells: wells, isRough: true).reduce(0) { sum, finding in
            switch finding.severity {
            case .problem: sum + 1
            case .tight: sum + 0.2
            case .hint: sum + 0.05
            }
        }
    }

    private func seats(in items: [PlacedItem]) -> Int {
        guard let table = items.first(where: { [.diningTable, .outdoorTable].contains(FurnishingRole($0)) })
        else { return 0 }
        let length = max(table.size.x, table.size.z)
        return 2 * max(Int(length / 0.6), 1) + (length > 1.55 ? 2 : 0)
    }

    // MARK: Windows and walls

    private func dressings(_ want: Recipe.Want, _ items: [PlacedItem]) -> [PlacedItem] {
        let spots = ItemSpots(floor, items, wells: wells)
        let blind = Catalog.item("blind")
        return Surroundings(floor, items).faces(of: room.id).flatMap(\.holes)
            .filter { $0.opening.kind == .window && spots.dressings(at: $0.opening.id).isEmpty }
            .compactMap { hole in
                guard let entry = candidates(for: want).first,
                    let item = spots.dressing(entry, for: hole.opening.id)
                else { return nil }
                let isInTheWay = items.contains { other in
                    other.mount != .ceiling && other.catalogItem?.isRug != true && other.overlaps(item)
                        && other.heights.overlaps(item.heights)
                }
                // Nobody draws a curtain behind a desk.
                return isInTheWay ? blind.flatMap { spots.dressing($0, for: hole.opening.id) } : item
            }
    }

    private func hung(_ want: Recipe.Want, above role: FurnishingRole, _ items: [PlacedItem]) -> PlacedItem? {
        guard let below = items.first(where: { FurnishingRole($0) == role }) else { return nil }
        let around = Surroundings(floor, items)
        let back = below.position - below.front * (below.size.z / 2)
        guard
            let face = around.faces(of: room.id).first(where: {
                $0.normal.dot(below.front) > 0.99 && abs($0.distance(to: back)) < 0.15
            })
        else { return nil }
        let place = face.place(of: back)
        for entry in candidates(for: want) where entry.size.x <= below.size.x * 1.05 {
            var item = entry.placed(
                on: floor.id, at: face.point(at: place) + face.normal * (entry.size.z / 2))
            item.angle = face.angle
            item.elevation = max(entry.elevation, below.heights.upperBound + 0.15)
            let own = place - item.size.x / 2...place + item.size.x / 2
            let isFree =
                item.heights.upperBound < room.finishedHeight - 0.1
                && own.lowerBound > face.range.lowerBound && own.upperBound < face.range.upperBound
                && !face.holes.contains { $0.range.overlaps(own) }
                && !items.contains { $0.overlaps(item) && $0.heights.overlaps(item.heights) }
            if isFree { return item }
        }
        return nil
    }

    // MARK: Colours

    private func finish(_ room: FurnishedRoom) -> FurnishedRoom {
        var room = room
        room.findings = DesignChecker.findings(on: floor, fixed + room.added, wells: wells)
        if wishes.hasColors, let palette {
            room.added = room.added.map { $0.group == nil ? palette.applied(to: $0) : $0 }
        }
        return room
    }
}
