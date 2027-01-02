import Foundation
import SDCore

/// Plans a kitchen: which cabinets and appliances, how wide, and in which order.
///
/// Works like a kitchen maker. Appliances go where they work best, and cabinets in standard
/// widths fill the rest, so that every row adds up to its wall to the millimetre.
public struct KitchenPlanner {
    private let floor: Floor
    private let room: Room

    public init(_ floor: Floor, _ room: Room) {
        self.floor = floor
        self.room = room
    }

    public static let widths = [0.15, 0.2, 0.3, 0.4, 0.45, 0.5, 0.6, 0.8, 0.9, 1, 1.2]

    /// What was wished for and didn't fit.
    public enum Missing: String, Sendable, CaseIterable {
        case sink, hob, fridge, dishwasher, oven, washer, pantry
    }

    public struct Plan: Sendable, Equatable {
        public var kitchen: Kitchen
        public var missing: [Missing]
        /// Lower is better. Only for comparing plans of one room.
        public var cost: Int
        /// Which of the plans for these wishes it is.
        public var variant = 0
    }

    /// Where one would look for the kitchen: a room for it, or the largest one indoors.
    public static func room(in floor: Floor) -> Room? {
        floor.rooms.first { $0.type == .kitchen }
            ?? floor.rooms.max {
                ($0.type.isOutdoor ? 0 : floor.area(of: $0)) < ($1.type.isOutdoor ? 0 : floor.area(of: $1))
            }
    }

    /// Walls of the room with space for cabinets.
    public func walls(_ style: Kitchen.Style = .init()) -> [Room.Edge] {
        KitchenSite(floor, room, style).walls().compactMap {
            if case .wall(let edge) = $0.place { edge } else { nil }
        }
    }

    /// The best plan along the given walls, or along those that suit the room best.
    /// - Parameter variant: 0 is the best one. Others put things in other places.
    public func plan(
        _ kitchen: Kitchen? = nil, walls: [Room.Edge]? = nil, variant: Int = 0
    ) -> Plan? {
        let base = kitchen ?? Kitchen(floor: floor.id, room: room.id)
        let site = KitchenSite(floor, room, base.style)
        if let walls {
            let lines = walls.compactMap { site.line(.wall($0)) }
            return solve(base, site, sorted(lines), variant, usesAll: true)
        }
        let lines = site.walls()
        // One wall, or two that meet. More than that is for the user to choose.
        var choices = lines.map { [$0] }
        for index in lines.indices {
            let next = lines[(index + 1) % lines.count]
            if lines.count > 1, meets(lines[index], next) { choices.append([lines[index], next]) }
        }
        return choices.compactMap { lines -> Plan? in
            guard var plan = solve(base, site, lines, 0) else { return nil }
            // A short kitchen lacks space to work, a long one costs more and fills the room.
            let counter = plan.kitchen.runs.flatMap(\.lower).filter {
                $0.kind.hasWorktop && !$0.kind.isAppliance
            }.reduce(0) { $0 + $1.width }
            plan.cost += Int(max(1.2 - counter, 0) * 150 + max(counter - 2, 0) * 40) + lines.count * 25
            return plan
        }.min { $0.cost < $1.cost }.flatMap { best in
            variant == 0
                ? best
                : solve(
                    base, site, best.kitchen.runs.filter { !$0.isFree }.compactMap { site.line($0.place) },
                    variant)
        }
    }

    /// A plan that differs from those already shown. Nil when there is no other good one.
    public func another(
        than shown: [Plan], _ kitchen: Kitchen? = nil, walls: [Room.Edge]? = nil
    ) -> Plan? {
        let least = shown.map(\.missing.count).min() ?? .max
        // Those before the last one shown were tried already.
        for variant in ((shown.last?.variant ?? 0) + 1)..<17 {
            guard var plan = plan(kitchen, walls: walls, variant: variant),
                plan.missing.count <= least, !shown.contains(where: { $0.kitchen.runs == plan.kitchen.runs })
            else { continue }
            plan.variant = variant
            return plan
        }
        return nil
    }

    // MARK: Rows that meet

    /// The first row ends in the corner in which the second one starts.
    private func meets(_ a: KitchenSite.Line, _ b: KitchenSite.Line) -> Bool {
        (a.point(a.range.upperBound) - b.point(b.range.lowerBound)).length < 0.03
            && a.normal.dot(b.direction) > 0.999
            && abs((a.stretches.last?.upperBound ?? 0) - a.range.upperBound) < 0.02
            && abs((b.stretches.first?.lowerBound ?? 1) - b.range.lowerBound) < 0.02
    }

    /// In the order they follow each other around the room.
    private func sorted(_ lines: [KitchenSite.Line]) -> [KitchenSite.Line] {
        let order = Dictionary(
            uniqueKeysWithValues: room.boundary.enumerated().map { ($0.element, $0.offset) })
        func rank(_ line: KitchenSite.Line) -> Int {
            if case .wall(let edge) = line.place { order[edge] ?? 0 } else { Int.max }
        }
        let lines = lines.sorted { rank($0) < rank($1) }
        // Start after an open corner, so that a U isn't cut in two.
        let first =
            lines.indices.first { !meets(lines[($0 + lines.count - 1) % lines.count], lines[$0]) } ?? 0
        return Array(lines[first...] + lines[..<first])
    }

    /// - Parameter usesAll: the user chose the walls, so none should be left empty.
    private func solve(
        _ base: Kitchen, _ site: KitchenSite, _ lines: [KitchenSite.Line], _ variant: Int,
        usesAll: Bool = false
    ) -> Plan? {
        var lines = lines.filter { !$0.stretches.isEmpty }
        if base.wishes.extra == .peninsula, let peninsula = peninsula(for: lines, site) {
            lines.append(peninsula)
        }
        guard !lines.isEmpty else { return nil }
        let corners = lines.indices.dropLast().filter { meets(lines[$0], lines[$0 + 1]) }
        var best: Plan?
        func attempt(_ joints: [Int: Joint]) {
            guard joints.count == corners.count else {
                for joint in Joint.allCases {
                    attempt(joints.merging([corners[joints.count]: joint]) { $1 })
                }
                return
            }
            let stretches = stretches(lines, joints, site)
            var filler = KitchenFiller(
                stretches, base.wishes, windows: lines.contains { !$0.windows.isEmpty }, seed: variant)
            guard var result = filler.solve(), isJoined(result.rows, stretches) else { return }
            let used = Set(
                zip(stretches, result.rows).filter { $1.contains { $0.kind != .gap } }.map(\.0.line))
            if usesAll { result.cost += (lines.count - used.count) * 300 }
            // Every row that stands apart takes more steps and more side panels.
            result.cost += result.rows.count { $0.contains { $0.kind != .gap } } * 15
            guard best.map({ result.cost < $0.cost }) ?? true else { return }
            var kitchen = base
            kitchen.runs = runs(lines, stretches, result.rows, site, base.wishes)
            best = Plan(kitchen: kitchen, missing: result.missing, cost: result.cost)
        }
        attempt([:])
        guard var best, !best.kitchen.runs.isEmpty else { return nil }
        if base.wishes.extra == .island, let island = island(for: best.kitchen.runs, site) {
            best.kitchen.runs.append(island)
        }
        return best
    }

    /// What happens in a corner between two rows.
    private enum Joint: CaseIterable {
        /// One of them goes through to the wall, and the other ends at its fronts.
        case firstGoesThrough, secondGoesThrough
        /// Only one of them comes this far.
        case onlyFirst, onlySecond
    }

    /// A row may only leave space for another one that is there.
    private func isJoined(_ rows: [[Kitchen.Unit]], _ stretches: [KitchenFiller.Stretch]) -> Bool {
        func isEmpty(_ index: Int) -> Bool { rows[index].allSatisfy { $0.kind == .gap } }
        for index in stretches.indices {
            if case .corner = stretches[index].low, isEmpty(index) || isEmpty(index - 1) { return false }
            if case .corner = stretches[index].high, isEmpty(index) || isEmpty(index + 1) { return false }
        }
        return true
    }

    /// A row in the middle of the room, facing the longest one.
    private func island(for runs: [Kitchen.Run], _ site: KitchenSite) -> Kitchen.Run? {
        let style = site.style
        guard let main = runs.filter({ !$0.isFree }).max(by: { $0.length < $1.length }),
            let wall = site.line(main.place)
        else { return nil }
        let outline = floor.outline(of: room, .finished)
        let fronts = runs.compactMap { run in site.line(run.place).map { ($0, run) } }
        let (aisle, around) = (1.05, 0.8)
        let back = style.depth * 2 + aisle
        func isFree(_ middle: Double, _ length: Double) -> Bool {
            // Every point around it that people walk on must be in the room and not in a row.
            let (low, high) = (middle - length / 2 - around, middle + length / 2 + around)
            return stride(from: 0.0, through: 1, by: 0.05).allSatisfy { share in
                let x = low + (high - low) * share
                return [style.depth + 0.02, back - 0.3, back + style.seating + around].allSatisfy { depth in
                    let point = wall.point(x) + wall.normal * depth
                    return PlanGeometry.contains(outline, point)
                        && !fronts.contains { line, run in
                            let along = line.direction.dot(point - line.start)
                            let away = line.normal.dot(point - line.start)
                            return away > 0 && away < style.depth && along > run.start
                                && along < run.start + run.length
                        }
                }
            }
        }
        for length in [2.4, 2.1, 1.8, 1.6, 1.2] {
            let center = main.start + main.length / 2
            let places = stride(from: 0.0, through: 1.6, by: 0.1).flatMap { [center + $0, center - $0] }
            guard let middle = places.first(where: { isFree($0, length) }) else { continue }
            let (widths, _) = WallUnits.split(length)
            return Kitchen.Run(
                place: .free(
                    start: wall.point(middle + length / 2) + wall.normal * back, direction: -wall.direction),
                start: 0, lower: widths.map { .init($0 >= 0.6 ? .drawers : .doors, $0) })
        }
        return nil
    }

    /// A row that leaves the wall at the end of the last one.
    private func peninsula(for lines: [KitchenSite.Line], _ site: KitchenSite) -> KitchenSite.Line? {
        guard let last = lines.last, let end = last.stretches.last?.upperBound else { return nil }
        var line = KitchenSite.Line(
            place: .free(start: last.point(end), direction: last.normal), start: last.point(end),
            direction: last.normal, range: 0...2.45, windows: [], stretches: [0...2.45])
        // People need to get past its end.
        let outline = floor.outline(of: room, .finished)
        let middle = line.point(0.3) + line.normal * 0.3
        let free = outline.indices.compactMap { index -> Double? in
            let (a, b) = (outline[index], outline[(index + 1) % outline.count])
            let edge = b - a
            let speed = line.direction.cross(edge)
            guard abs(speed) > 1e-9 else { return nil }
            let distance = (a - middle).cross(edge) / speed
            let share = (a - middle).cross(line.direction) / speed
            return distance > 0 && (0...1).contains(share) ? distance + 0.3 : nil
        }.min()
        let length = min(2.45, ((((free ?? 0) - 0.9) / 0.05).rounded(.down)) * 0.05)
        guard length >= 1.25 else { return nil }
        line.stretches = [0...length]
        return KitchenSite.Line(
            place: line.place, start: line.start, direction: line.direction, range: 0...length, windows: [],
            stretches: line.stretches)
    }

    private func stretches(_ lines: [KitchenSite.Line], _ joints: [Int: Joint], _ site: KitchenSite)
        -> [KitchenFiller.Stretch]
    {
        let style = site.style
        let hidden = style.depth + KitchenFiller.cornerGap
        return lines.enumerated().flatMap { index, line in
            line.stretches.enumerated().compactMap { number, range in
                var stretch = KitchenFiller.Stretch(
                    line: index, range: range,
                    low: site.isClosed(line, at: range.lowerBound) ? .wall : .open,
                    high: site.isClosed(line, at: range.upperBound) ? .wall : .open,
                    windows: line.windows.map(\.range), isFree: line.isFree)
                if number == 0, let joint = joints[index - 1] {
                    switch joint {
                    case .firstGoesThrough:
                        stretch.low = .afterRow
                        stretch.range =
                            range.lowerBound
                            + style.depth...max(
                                range.upperBound, range.lowerBound + style.depth)
                    case .secondGoesThrough: stretch.low = .corner(hidden: hidden)
                    case .onlyFirst: return nil
                    case .onlySecond: break
                    }
                }
                if number == line.stretches.count - 1, let joint = joints[index] {
                    switch joint {
                    case .firstGoesThrough: stretch.high = .corner(hidden: hidden)
                    case .secondGoesThrough:
                        stretch.high = .afterRow
                        let end = max(range.upperBound - style.depth, stretch.range.lowerBound)
                        stretch.range = stretch.range.lowerBound...end
                    case .onlyFirst: break
                    case .onlySecond: return nil
                    }
                }
                return stretch
            }
        }
    }

    private func runs(
        _ lines: [KitchenSite.Line], _ stretches: [KitchenFiller.Stretch], _ rows: [[Kitchen.Unit]],
        _ site: KitchenSite, _ wishes: Kitchen.Wishes
    ) -> [Kitchen.Run] {
        lines.indices.compactMap { index in
            let line = lines[index]
            var lower: [Kitchen.Unit] = []
            var start: Double?
            for (stretch, row) in zip(stretches, rows) where stretch.line == index {
                guard row.contains(where: { $0.kind != .gap && $0.kind != .filler }) else { continue }
                if let start {
                    let end = start + lower.reduce(0) { $0 + $1.width }
                    lower.append(.init(.gap, stretch.range.lowerBound - end))
                } else {
                    start = stretch.range.lowerBound
                }
                lower += row
            }
            guard var start else { return nil }
            if lower.first?.kind == .gap { start += lower.removeFirst().width }
            if lower.last?.kind == .gap { lower.removeLast() }
            var run = Kitchen.Run(
                place: line.place, start: (start * 10000).rounded() / 10000, lower: Self.withDrawers(lower))
            WallUnits(site, line, site.style).fill(&run, wishes: wishes)
            return run
        }
    }

    /// Drawers are best next to the hob and in wide cabinets. Doors hide the pipes near the sink.
    private static func withDrawers(_ units: [Kitchen.Unit]) -> [Kitchen.Unit] {
        var units = units
        for index in units.indices where units[index].kind == .doors {
            let neighbours = [index - 1, index + 1].filter(units.indices.contains).map { units[$0].kind }
            let isAtHob = neighbours.contains { if case .hob = $0 { true } else { false } }
            if units[index].width >= 0.3, isAtHob || units[index].width >= 0.6 && !neighbours.contains(.sink)
            {
                units[index].kind = .drawers
            }
        }
        return units
    }
}
