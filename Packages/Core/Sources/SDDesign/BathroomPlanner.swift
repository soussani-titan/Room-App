import Foundation
import SDCatalog
import SDCore

/// Finds places for everything in a bathroom at once, so that one piece doesn't take the only
/// place of another.
public struct BathroomPlanner: Sendable {
    private let floor: Floor
    private let room: Room
    private let wishes: BathroomWishes
    /// What stays where it is.
    private let fixed: [PlacedItem]
    private let faces: [Surroundings.Face]
    private let outline: [PlanPoint]
    /// Floor that doors open over and people come in through.
    private let entries: [PlacedItem]
    /// What is in front of windows, with the height of their sills.
    private let windows: [(space: PlacedItem, sill: Double)]
    private let fixedBlocks: [FloorBlock]

    /// Kept after every piece. More finds hardly anything better.
    private static let breadth = 120
    private static let perLayout = 5
    private static let step = 0.05
    private static let missed = 10.0

    private struct Option {
        let item: PlacedItem
        /// All the floor below it, as nobody wants a basin above a toilet.
        let block: FloorBlock
        let cost: Double
        let place: BathroomPlan.Place
        /// Floor to use it, each way from 75 cm to the least that works. One of them has to be free.
        let uses: [Use]
    }

    /// Nil where a wall or something that stays takes the space.
    private struct Use {
        let wanted: FloorBlock?
        let least: FloorBlock?
    }

    private struct State {
        var plan = BathroomPlan()
        var options: [Option] = []
    }

    public init(_ floor: Floor, _ room: Room, _ wishes: BathroomWishes, among items: [PlacedItem] = []) {
        self.floor = floor
        self.room = room
        self.wishes = wishes
        let outline = floor.outline(of: room, .finished)
        self.outline = outline
        let replaced = Set(Self.replaced(by: wishes, in: room, of: floor, items).map(\.id))
        fixed = items.filter {
            $0.floor == floor.id && !$0.isHidden && !$0.isSoft && !replaced.contains($0.id)
                && PlanGeometry.contains(outline, $0.position)
        }
        fixedBlocks = fixed.filter { $0.heights.lowerBound < 1.9 }.map { FloorBlock($0) }
        let faces = Surroundings(floor, []).faces(of: room.id)
        self.faces = faces
        entries = faces.flatMap { face in
            face.holes.filter { $0.opening.kind != .window }.map { hole in
                let wall = floor.wall(hole.wall)
                let opensHere =
                    wall.map { wall in
                        hole.opening.kind == .door && hole.opening.shownStyle.motion != .sliding
                            && wall.normal(floor.swing(of: hole.opening, in: wall).opensTo).dot(face.normal)
                                > 0
                    } ?? false
                return Self.space(
                    at: face, hole.range, depth: opensHere ? max(hole.opening.width, 0.7) : 0.6, floor.id)
            }
        }
        windows = faces.flatMap { face in
            face.holes.filter { $0.opening.kind == .window }.map { hole in
                (
                    Self.space(at: face, hole.range, depth: 0.2, floor.id),
                    hole.opening.sill - room.floorBuildUp
                )
            }
        }
    }

    private static func space(
        at face: Surroundings.Face, _ range: ClosedRange<Double>, depth: Double, _ floor: Floor.ID
    ) -> PlacedItem {
        PlacedItem(
            catalogID: "", floor: floor,
            position: face.point(at: (range.lowerBound + range.upperBound) / 2) + face.normal * (depth / 2),
            angle: face.angle, size: [range.upperBound - range.lowerBound, 2, depth])
    }

    /// Pieces that a new plan takes the place of. Locked ones stay.
    public static func replaced(
        by wishes: BathroomWishes, in room: Room, of floor: Floor, _ items: [PlacedItem]
    ) -> [PlacedItem] {
        items.filter { item in
            guard item.floor == floor.id, !item.isLocked, floor.room(at: item.position)?.id == room.id else {
                return false
            }
            return switch item.shape {
            case .toilet, .washbasin, .vanity, .bathtub, .shower, .towelRadiator: true
            case .picture(let isMirror, _): isMirror
            default: item.catalogID == mirror
            }
        }
    }

    private static let mirror = "mirror-cabinet"

    // MARK: Searching

    /// The best plans first. Each has something at another place than those before.
    public func plans(_ count: Int = 4) -> [BathroomPlan] {
        var states = [State()]
        for piece in wanted { states = extend(states, with: piece) }
        // Doors, walkways and everything else that the space check looks at. The next rooms only
        // cost time.
        let alone = floor.keeping([room.id]) ?? floor
        var layouts: Set<[BathroomPlan.Piece: BathroomPlan.Place]> = []
        var checked: [BathroomPlan] = []
        for state in states where checked.count < 16 {
            // The cheapest of a layout stands for it, until the check finds something in it.
            guard !layouts.contains(state.plan.places) else { continue }
            var plan = finish(state)
            let findings = DesignChecker.findings(on: alone, fixed + plan.items)
            plan.findings = findings
            plan.cost += findings.reduce(0) { sum, finding in
                switch finding.severity {
                case .problem: sum + 3
                case .tight: sum + 0.5
                case .hint: sum + 0.1
                }
            }
            if findings.isEmpty { layouts.insert(state.plan.places) }
            checked.append(plan)
        }
        var chosen: [BathroomPlan] = []
        for plan in checked.sorted(by: { $0.cost < $1.cost }) where chosen.count < count {
            let isNew = chosen.allSatisfy { Self.isAnother(plan, than: $0) }
            // A much worse one is no alternative.
            if isNew, chosen.isEmpty || plan.cost < chosen[0].cost + 4 { chosen.append(plan) }
        }
        return chosen
    }

    /// The same things half a step further, or the same without one of them, aren't worth a look.
    private static func isAnother(_ plan: BathroomPlan, than other: BathroomPlan) -> Bool {
        plan.items.contains { item in
            item.shape != .towelRadiator && item.catalogID != mirror
                && !other.items.contains {
                    $0.catalogID == item.catalogID && ($0.position - item.position).length < 0.5
                }
        }
    }

    /// Large things first. What stays in the room already isn't needed again.
    private var wanted: [BathroomPlan.Piece] {
        func stays(_ matches: (Shape) -> Bool) -> Bool { fixed.contains { matches($0.shape) } }
        var pieces: [BathroomPlan.Piece] = []
        if wishes.tub != nil, !stays({ if case .bathtub = $0 { true } else { false } }) {
            pieces.append(.tub)
        }
        if wishes.shower != nil, !stays({ if case .shower = $0 { true } else { false } }) {
            pieces.append(.shower)
        }
        if wishes.toilet != .none, !stays({ if case .toilet = $0 { true } else { false } }) {
            pieces.append(.toilet)
        }
        if wishes.basin != .none, !stays({ Self.isBasin($0) }) { pieces.append(.basin) }
        if wishes.hasRadiator, !stays({ $0 == .towelRadiator }) { pieces.append(.radiator) }
        return pieces
    }

    private static func isBasin(_ shape: Shape) -> Bool {
        switch shape {
        case .washbasin, .vanity: true
        default: false
        }
    }

    private func extend(_ states: [State], with piece: BathroomPlan.Piece) -> [State] {
        let options = options(for: piece)
        var next: [State] = []
        for state in states {
            var without = state
            without.plan.missing.append(piece)
            without.plan.cost += piece == .radiator ? Self.missed / 4 : Self.missed
            next.append(without)
            let walls = Set(state.plan.places.values.map(\.wall))
            let blocks = state.options.map(\.block)
            let before = state.options.map { room(for: $0, among: blocks) }
            for option in options where !blocks.contains(where: { $0.overlaps(option.block) }) {
                var cost = option.cost + room(for: option, among: blocks)
                for (other, earlier) in zip(state.options, before) {
                    cost += max(room(for: other, among: [option.block]) - earlier, 0)
                }
                // Water and drains on few walls are cheaper.
                if piece != .radiator, !walls.isEmpty, !walls.contains(option.place.wall) { cost += 0.25 }
                // No slot between two things that nobody can clean.
                if state.options.contains(where: { Self.isSlot(between: $0.item, option.item) }) {
                    cost += 0.3
                }
                guard cost < Self.missed else { continue }
                var new = state
                new.options.append(option)
                new.plan.items.append(option.item)
                if piece != .radiator { new.plan.places[piece] = option.place }
                new.plan.cost += cost
                next.append(new)
            }
        }
        return Self.best(of: next)
    }

    /// Not just the cheapest, or all would be the same plan moved by 5 cm.
    private static func best(of states: [State]) -> [State] {
        var counts: [[BathroomPlan.Piece: BathroomPlan.Place]: Int] = [:]
        var kept: [State] = []
        for state in states.sorted(by: { $0.plan.cost < $1.plan.cost }) {
            guard counts[state.plan.places, default: 0] < perLayout else { continue }
            counts[state.plan.places, default: 0] += 1
            kept.append(state)
            if kept.count == breadth { break }
        }
        return kept
    }

    private static func collide(_ a: PlacedItem, _ b: PlacedItem) -> Bool {
        a.heights.lowerBound < b.heights.upperBound && b.heights.lowerBound < a.heights.upperBound
            && a.overlaps(b)
    }

    private static func isSlot(between a: PlacedItem, _ b: PlacedItem) -> Bool {
        guard abs(a.angle.distance(to: b.angle)) < 0.01 else { return false }
        let offset = b.position - a.position
        guard abs(a.front.dot(offset)) < (a.size.z + b.size.z) / 2 else { return false }
        let gap = abs(a.along.dot(offset)) - (a.size.x + b.size.x) / 2
        return gap > 0.03 && gap < 0.15
    }

    /// What it costs that something stands where one needs to stand.
    private func room(for option: Option, among blocks: [FloorBlock]) -> Double {
        func isFree(_ space: FloorBlock?) -> Bool {
            guard let space else { return false }
            return !blocks.contains { $0.overlaps(space, tolerance: 0.02) }
        }
        return option.uses.map { isFree($0.wanted) ? 0 : isFree($0.least) ? 0.6 : 4 }.min() ?? 0
    }

    // MARK: Places

    private func options(for piece: BathroomPlan.Piece) -> [Option] {
        faces.flatMap { face -> [Option] in
            if piece == .toilet, let wall = wishes.toiletWall, !isSame(face, wall) { return [] }
            return models(of: piece).flatMap { model in
                places(for: model, along: face).compactMap { option(model, at: $0, on: face, piece) }
            }
        }
    }

    private func isSame(_ face: Surroundings.Face, _ wall: Room.Edge) -> Bool {
        floor.side(wall.wall, wall.side, .finished)?.edges.contains(face.edge) ?? (face.edge == wall)
    }

    /// The same thing in sizes that can stand along a wall.
    private func models(of piece: BathroomPlan.Piece) -> [PlacedItem] {
        func make(_ id: String, _ width: Double? = nil, _ depth: Double? = nil) -> PlacedItem? {
            guard let item = Catalog.item(id) else {
                assertionFailure(id)
                return nil
            }
            var placed = item.placed(on: floor.id, at: .zero)
            placed.size = item.clamped([width ?? item.size.x, item.size.y, depth ?? item.size.z])
            placed.size.y = min(placed.size.y, room.finishedHeight - placed.elevation)
            return placed
        }
        let width = wishes.basinWidth
        switch piece {
        case .tub:
            let length = wishes.tub ?? 1.7
            return [make(length < 1.65 ? "bathtub-small" : "bathtub", length)].compactMap(\.self)
        case .shower:
            guard let tray = wishes.shower else { return [] }
            let sizes = tray.width == tray.depth ? [tray] : [tray, .init(tray.depth, tray.width)]
            return sizes.flatMap { size in
                [size.width < 1.1 ? "shower-90" : "shower-120", "shower-niche"].compactMap {
                    make($0, size.width, size.depth)
                }
            }
        case .toilet: return [make(wishes.toilet == .wallHung ? "toilet-wall" : "toilet")].compactMap(\.self)
        case .basin:
            let id =
                wishes.basin == .washbasin
                ? width < 0.5 ? "washbasin-small" : "washbasin"
                : width < 0.75 ? "vanity-60" : width < 1.15 ? "vanity-90" : "vanity-120"
            return [make(id, width)].compactMap(\.self)
        case .radiator: return [make("towel-radiator")].compactMap(\.self)
        case .mirror: return []
        }
    }

    /// Where along a wall its middle can be.
    private func places(for item: PlacedItem, along face: Surroundings.Face) -> [Double] {
        let (low, high) = (face.range.lowerBound + item.size.x / 2, face.range.upperBound - item.size.x / 2)
        guard low <= high + 1e-6 else { return [] }
        // Showers and tubs belong in corners.
        switch item.shape {
        case .shower, .bathtub: return high - low < 0.01 ? [(low + high) / 2] : [low, high]
        default: return Array(stride(from: low, through: high, by: Self.step)) + [high, (low + high) / 2]
        }
    }

    private func option(
        _ model: PlacedItem, at place: Double, on face: Surroundings.Face, _ piece: BathroomPlan.Piece
    ) -> Option? {
        var item = model
        item.angle = face.angle
        item.position = face.point(at: place) + face.normal * (item.size.z / 2)
        // Seen from the front, the wall's start is on the left.
        let left = place - item.size.x / 2 - face.range.lowerBound
        let right = face.range.upperBound - place - item.size.x / 2
        let isClosed = (left: left < 0.02, right: right < 0.02)
        if case .shower(let front) = item.shape {
            guard front == .niche ? isClosed.left && isClosed.right : isClosed.left != isClosed.right else {
                return nil
            }
            // Glass is at the right, so a corner at the right needs the other one.
            item.isMirrored = isClosed.right && !isClosed.left
        }
        guard item.footprint.allSatisfy({ PlanGeometry.contains(outline, $0 + (item.position - $0) * 0.01) }),
            !entries.contains(where: { $0.overlaps(item) }),
            !fixedBlocks.contains(where: { $0.overlaps(FloorBlock(item)) })
        else { return nil }

        var cost = 0.0
        if windows.contains(where: { $0.sill < item.heights.upperBound - 0.1 && $0.space.overlaps(item) }) {
            // Glass and tiles can stand it, and small bathrooms often have no other corner.
            guard piece == .shower else { return nil }
            cost += 1.5
        }
        if piece == .toilet {
            // From its middle to a wall. What else is beside it counts in the space check.
            let side = min(left, right) + item.size.x / 2
            cost += side < 0.38 ? 4 : side < 0.45 ? 0.5 : 0
            if isSeenFromDoor(item) { cost += 0.4 }
            // In the middle of a long wall it splits the room.
            cost += min(min(left, right) - 0.25, 1) * 0.15
        }
        if piece == .basin {
            if min(left, right) < 0.15 { cost += 0.15 }
            // Nowhere to hang a mirror.
            if wishes.hasMirror, windows.contains(where: { $0.space.overlaps(item) }) { cost += 1 }
        }
        if piece == .radiator { cost += min(left, right) < 0.05 ? 0.1 : 0 }
        let middle = (face.range.lowerBound + face.range.upperBound) / 2
        return Option(
            item: item, block: FloorBlock(item), cost: cost,
            place: .init(wall: face.edge, isInFirstHalf: place < middle), uses: uses(of: item, isClosed))
    }

    /// Straight ahead for someone who comes in.
    private func isSeenFromDoor(_ item: PlacedItem) -> Bool {
        entries.contains { entry in
            let way = item.position - entry.position
            return entry.front.dot(way) > 0.6 && abs(entry.along.dot(way)) < 0.5
        }
    }

    private func uses(of item: PlacedItem, _ isClosed: (left: Bool, right: Bool)) -> [Use] {
        func space(_ direction: PlanPoint, _ width: Double, _ guidance: Guidance) -> Use {
            func space(_ depth: Double) -> FloorBlock? {
                let space = PlacedItem(
                    catalogID: "", floor: floor.id,
                    position: item.position + direction * (item.reach(along: direction) + depth / 2),
                    angle: atan2(-direction.x, direction.y), size: [width, 2, depth])
                let block = FloorBlock(space)
                let isInside = space.footprint.allSatisfy {
                    PlanGeometry.contains(outline, $0 + (space.position - $0) * 0.02)
                }
                return isInside && !fixedBlocks.contains { $0.overlaps(block, tolerance: 0.02) } ? block : nil
            }
            return Use(wanted: space(guidance.wanted), least: space(guidance.least))
        }
        let front = space(item.front, min(item.size.x, 0.7), .bathFront)
        switch item.shape {
        case .toilet, .washbasin, .vanity: return [front]
        case .bathtub: return isClosed.left && isClosed.right ? [front] : [front, side()]
        case .shower(.walkIn): return [side()]
        case .shower: return [front]
        default: return []
        }
        func side() -> Use {
            space(isClosed.left ? item.along : -item.along, min(item.size.z, 0.6), .bathFront)
        }
    }

    // MARK: On the walls

    private func finish(_ state: State) -> BathroomPlan {
        var plan = state.plan
        guard wishes.hasMirror, let basin = (plan.items + fixed).first(where: { Self.isBasin($0.shape) }),
            let item = Catalog.item(Self.mirror)
        else { return plan }
        var mirror = item.placed(on: floor.id, at: .zero)
        mirror.size = item.clamped([basin.size.x, item.size.y, item.size.z])
        mirror.angle = basin.angle
        mirror.position = basin.position - basin.front * ((basin.size.z - mirror.size.z) / 2)
        mirror.size.y = min(mirror.size.y, room.finishedHeight - mirror.elevation)
        let isFree =
            mirror.size.x < basin.size.x + 0.25 && mirror.size.y > 0.4
            && !windows.contains { $0.space.overlaps(mirror) }
            && !(plan.items + fixed).contains { Self.collide($0, mirror) }
        if isFree { plan.items.append(mirror) } else { plan.missing.append(.mirror) }
        return plan
    }
}

extension BathroomPlanner {
    /// Where a bathroom goes when nobody chose a room.
    public static func room(in floor: Floor) -> Room? {
        floor.rooms.first { $0.type == .bathroom } ?? floor.rooms.first { $0.type == .toilet }
    }
}
