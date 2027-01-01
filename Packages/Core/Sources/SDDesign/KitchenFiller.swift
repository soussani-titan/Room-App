import Foundation
import SDCore

/// Finds the best order of units for the free stretches of a kitchen.
///
/// Walks along them in steps of 5 cm, which all standard widths are multiples of, and keeps the
/// best few rows for every set of appliances placed so far. Costs are in points: 10 is about as
/// bad as one more cabinet.
struct KitchenFiller {
    enum End: Equatable {
        case wall, open
        /// Another row goes through to the wall here.
        case afterRow
        /// This row goes through, and the last bit of it is behind the other one.
        case corner(hidden: Double)
    }

    struct Stretch {
        let line: Int
        var range: ClosedRange<Double>
        var low: End
        var high: End
        let windows: [ClosedRange<Double>]
        let isFree: Bool
    }

    /// Keeps doors and drawers around an inside corner from hitting each other.
    static let cornerGap = 0.05
    private static let step = 50
    /// Rows to keep for each place and set of appliances.
    private static let breadth = 16

    private enum Last: UInt8 {
        case wall, open, afterRow, corner, base, sink, dishwasher, hob, narrowAtEnd, narrowAtHob
        /// A group of tall units that began at the end of a row, and one that did not.
        case tallAtEnd, tallInside
    }

    private enum Part: Int, CaseIterable {
        case sink, hob, fridge, dishwasher, oven, washer, pantry

        var missing: KitchenPlanner.Missing { .allCases[rawValue] }
        /// Points for leaving it out.
        var worth: Int { [6000, 5000, 3000, 1200, 1500, 900, 120][rawValue] }
        var isTall: Bool { self == .fridge || self == .oven || self == .pantry }
    }

    private struct Option {
        let part: Part
        let kind: Kitchen.Unit.Kind
        let steps: Int
        let cost: Int
    }

    private struct Node {
        var cost: Int
        var last: Last
        /// Free worktop since the sink (1...12) or the hob (13...24), in steps. 0 without either.
        var since: Int
        let parent: Int
        let unit: Kitchen.Unit?
        let stretch: Int
    }

    private let stretches: [Stretch]
    private let options: [Option]
    private let hasWindows: Bool
    private let seed: Int
    private var nodes: [Node] = []

    init(_ stretches: [Stretch], _ wishes: Kitchen.Wishes, windows: Bool, seed: Int) {
        self.stretches = stretches
        self.seed = seed
        hasWindows = windows
        func option(_ part: Part, _ kind: Kitchen.Unit.Kind, _ cm: Int, _ cost: Int = 0) -> Option {
            Option(part: part, kind: kind, steps: cm / 5, cost: cost)
        }
        var options = [
            option(.sink, .sink, 80), option(.sink, .sink, 60, 3), option(.sink, .sink, 50, 10),
            option(.hob, .hob(hasOven: wishes.oven == .underHob), 60, 2),
        ]
        if wishes.oven != .underHob { options.append(option(.hob, .hob(hasOven: false), 80)) }
        switch wishes.fridge {
        case .none: break
        case .builtIn: options.append(option(.fridge, .fridge(isBuiltIn: true), 60))
        case .freestanding: options.append(option(.fridge, .fridge(isBuiltIn: false), 65))
        }
        if wishes.dishwasher != .none {
            let kind = Kitchen.Unit.Kind.dishwasher(isBuiltIn: wishes.dishwasher == .builtIn)
            options += [option(.dishwasher, kind, 60), option(.dishwasher, kind, 45, 12)]
        }
        if wishes.oven == .tower { options.append(option(.oven, .ovenTower, 60)) }
        if wishes.hasWasher { options.append(option(.washer, .washer, 60)) }
        if wishes.hasPantry {
            options += [
                option(.pantry, .pantry, 60), option(.pantry, .pantry, 40, 6),
                option(.pantry, .pantry, 30, 9),
            ]
        }
        self.options = options
    }

    struct Result {
        /// Units for each stretch, from its start to its end.
        var rows: [[Kitchen.Unit]]
        var missing: [KitchenPlanner.Missing]
        var cost: Int
    }

    private static func cabinetCost(_ steps: Int) -> Int {
        switch steps {
        case 3: 26
        case 4: 22
        case 6: 16
        case 8: 13
        case 9, 10: 12
        case 12, 16, 18: 10
        case 20: 13
        default: 18
        }
    }

    mutating func solve() -> Result? {
        nodes = [Node(cost: 0, last: .wall, since: 0, parent: -1, unit: nil, stretch: -1)]
        /// The best row so far for each set of appliances.
        var starts: [Int: Int] = [0: 0]
        for index in stretches.indices { starts = walk(index, from: starts) }
        let wanted = Set(options.map(\.part))
        func missing(_ mask: Int) -> [Part] {
            Part.allCases.filter { wanted.contains($0) && mask >> $0.rawValue & 1 == 0 }
        }
        func total(_ mask: Int, _ node: Int) -> Int {
            nodes[node].cost + missing(mask).reduce(0) { $0 + $1.worth }
        }
        guard
            let best = starts.min(by: {
                (total($0.key, $0.value), $0.key) < (total($1.key, $1.value), $1.key)
            })
        else { return nil }
        var rows = stretches.map { _ in [Kitchen.Unit]() }
        var node = best.value
        while node > 0 {
            if let unit = nodes[node].unit { rows[nodes[node].stretch].append(unit) }
            node = nodes[node].parent
        }
        for index in rows.indices { rows[index] = finished(rows[index].reversed(), index) }
        return Result(
            rows: rows, missing: missing(best.key).map(\.missing), cost: total(best.key, best.value))
    }

    // MARK: Remainders

    /// Room for units in steps, and what is left over at each end, in millimetres.
    private func measure(_ stretch: Stretch) -> (steps: Int, low: Int, high: Int) {
        func hidden(_ end: End) -> Int {
            switch end {
            case .corner(let hidden): Int((hidden * 1000).rounded())
            case .afterRow: Self.step
            case .wall, .open: 0
            }
        }
        let length = Int(((stretch.range.upperBound - stretch.range.lowerBound) * 1000).rounded())
        var (low, high) = (hidden(stretch.low), hidden(stretch.high))
        var steps = (length - low - high) / Self.step
        guard steps > 0 else { return (0, 0, length) }
        var rest = length - low - high - steps * Self.step
        // Next to a wall, a filler narrower than 2 cm is hard to cut, and 5 mm are sealed.
        let isSealed = rest < 5
        if stretch.high == .afterRow {
            high += rest
        } else if stretch.low == .afterRow {
            low += rest
        } else {
            let isAtWall = stretch.high == .wall || stretch.low == .wall
            if isAtWall, !isSealed, rest < 20 {
                steps -= 1
                rest += Self.step
            }
            if stretch.high == .open || stretch.low != .open && stretch.high == .wall {
                high += rest
            } else if stretch.low == .open || stretch.low == .wall {
                low += rest
            } else {
                high += rest
            }
        }
        return (steps, low, high)
    }

    /// Adds fillers, and turns the cabinets in the corners into corner cabinets.
    private func finished(_ units: [Kitchen.Unit], _ index: Int) -> [Kitchen.Unit] {
        let stretch = stretches[index]
        let (_, low, high) = measure(stretch)
        var units = units
        guard !units.isEmpty else {
            return [.init(.gap, stretch.range.upperBound - stretch.range.lowerBound)]
        }
        func close(_ end: End, _ rest: Int, atStart: Bool) {
            guard rest > 0 else { return }
            let width = Double(rest) / 1000
            let at = atStart ? 0 : units.count - 1
            if case .corner = end {
                if units[at].kind == .doors {
                    units[at] = .init(.corner(hidden: width, atStart: atStart), units[at].width + width)
                } else {
                    units.insert(.init(.gap, width), at: atStart ? 0 : units.count)
                }
                return
            }
            let isFiller = end != .open && rest >= 5 && units[at].kind != .gap
            units.insert(.init(isFiller ? .filler : .gap, width), at: atStart ? 0 : units.count)
        }
        close(stretch.low, low, atStart: true)
        close(stretch.high, high, atStart: false)
        // Two boards or two gaps next to each other are one.
        return units.reduce(into: []) { row, unit in
            if let last = row.last, last.kind == unit.kind, unit.kind == .filler || unit.kind == .gap {
                row[row.count - 1] = .init(unit.kind, last.width + unit.width)
            } else {
                row.append(unit)
            }
        }
    }

    // MARK: Walking

    private mutating func walk(_ index: Int, from starts: [Int: Int]) -> [Int: Int] {
        let stretch = stretches[index]
        let (steps, low, _) = measure(stretch)
        let origin = stretch.range.lowerBound + Double(low) / 1000
        var ends = starts.mapValues { node in
            // Nothing stands here at all. In a corner that leaves the other row without its end.
            add(
                Node(
                    cost: nodes[node].cost + steps * 3 + (isCorner(stretch) ? 400 : 0), last: .wall, since: 0,
                    parent: node, unit: nil, stretch: index))
        }
        guard steps > 2 else { return ends }
        // Nodes for each place, by what has been placed and then by what matters for the rest.
        var open = Array(repeating: [Int: [Int: Int]](), count: steps + 1)
        let first: Last =
            switch stretch.low {
            case .wall: .wall
            case .open: .open
            case .afterRow: .afterRow
            case .corner: .corner
            }
        for (mask, node) in starts.sorted(by: { $0.key < $1.key }) {
            for skipped in 0...(stretch.low == .open ? min(steps, 10) : 0) {
                let unit = Kitchen.Unit(.gap, Double(skipped * Self.step) / 1000)
                let new = Node(
                    cost: nodes[node].cost + skipped * 4, last: first, since: 0, parent: node,
                    unit: skipped == 0 ? nil : unit, stretch: index)
                keep(new, mask, at: skipped, in: &open)
            }
        }
        for place in 0...steps {
            // Sorted, so that the same room always gets the same kitchen.
            for (mask, rows) in open[place].sorted(by: { $0.key < $1.key }) {
                let best = rows.values.sorted { (nodes[$0].cost, $0) < (nodes[$1].cost, $1) }
                for node in best.prefix(Self.breadth) {
                    finish(node, mask, steps - place, stretch, index, &ends)
                    for option in options where place + option.steps <= steps {
                        guard mask >> option.part.rawValue & 1 == 0 else { continue }
                        let left = origin + Double(place * Self.step) / 1000
                        let span = left...left + Double(option.steps * Self.step) / 1000
                        guard
                            let new = placing(
                                option, after: node, mask, span, stretch, index)
                        else { continue }
                        keep(new, mask | 1 << option.part.rawValue, at: place + option.steps, in: &open)
                    }
                    for width in KitchenPlanner.widths {
                        let wide = Int((width * 1000).rounded()) / Self.step
                        guard place + wide <= steps else { break }
                        guard let new = cabinet(wide, after: node, index) else { continue }
                        keep(new, mask, at: place + wide, in: &open)
                    }
                }
            }
        }
        return ends
    }

    private func isCorner(_ stretch: Stretch) -> Bool {
        if case .corner = stretch.low { return true }
        if case .corner = stretch.high { return true }
        return false
    }

    private mutating func add(_ node: Node) -> Int {
        nodes.append(node)
        return nodes.count - 1
    }

    private mutating func keep(_ node: Node, _ mask: Int, at place: Int, in open: inout [[Int: [Int: Int]]]) {
        let key = Int(node.last.rawValue) * 32 + node.since
        if let old = open[place][mask]?[key], nodes[old].cost <= node.cost { return }
        open[place][mask, default: [:]][key] = add(node)
    }

    /// Ends the row here and leaves the rest of the stretch.
    private mutating func finish(
        _ node: Int, _ mask: Int, _ rest: Int, _ stretch: Stretch, _ index: Int, _ ends: inout [Int: Int]
    ) {
        let (last, width) = (nodes[node].last, nodes[node].unit?.width ?? 0)
        guard nodes[node].unit != nil, nodes[node].unit?.kind != .gap else { return }
        var cost = nodes[node].cost
        var unit: Kitchen.Unit?
        if case .corner = stretch.high {
            // The door of a corner cabinet needs 40 cm. Wider ones only hide more.
            guard rest == 0, last == .base, (0.4...0.6).contains(width) else { return }
        } else if rest > 0 {
            let width = Double(rest * Self.step) / 1000
            switch stretch.high {
            case .open:
                cost += rest * 4
                unit = .init(.gap, width)
            case .wall, .afterRow, .corner:
                cost += rest <= 2 ? 25 * rest : 60 + 8 * rest
                unit = .init(rest <= 2 ? .filler : .gap, width)
            }
        }
        switch last {
        case .hob: cost += stretch.high == .open ? 30 : 80
        case .narrowAtHob: cost += 35
        case .dishwasher where stretch.high == .afterRow: cost += 50
        case .tallInside, .tallAtEnd:
            // Something tall in the corner cuts off the worktop.
            if stretch.high == .afterRow { cost += 150 }
        default: break
        }
        let new = Node(cost: cost, last: last, since: 0, parent: node, unit: unit, stretch: index)
        if let old = ends[mask], nodes[old].cost <= cost { return }
        ends[mask] = add(new)
    }

    private func cabinet(_ steps: Int, after node: Int, _ index: Int) -> Node? {
        let before = nodes[node]
        var cost = before.cost + Self.cabinetCost(steps)
        var last = Last.base
        switch before.last {
        case .corner:
            guard (8...12).contains(steps) else { return nil }
        case .wall, .tallAtEnd, .afterRow: if steps < 6 { last = .narrowAtEnd }
        case .hob: if steps < 6 { last = .narrowAtHob }
        case .tallInside: cost += 90
        default: break
        }
        return Node(
            cost: cost, last: last, since: further(before.since, steps), parent: node,
            unit: .init(.doors, Double(steps * Self.step) / 1000), stretch: index)
    }

    private func further(_ since: Int, _ steps: Int) -> Int {
        switch since {
        case 0: 0
        case ...12: min(since + steps, 12)
        default: min(since + steps, 24)
        }
    }

    /// Points for too little worktop between water and fire.
    private func squeeze(_ since: Int, _ partner: ClosedRange<Int>) -> Int {
        guard partner.contains(since) else { return 0 }
        let steps = since - partner.lowerBound
        return steps < 8 ? 120 - steps * 5 : steps < 11 ? 15 : 0
    }

    private func placing(
        _ option: Option, after node: Int, _ mask: Int, _ span: ClosedRange<Double>, _ stretch: Stretch,
        _ index: Int
    ) -> Node? {
        let before = nodes[node]
        if before.last == .corner { return nil }
        let atWindow = stretch.windows.filter { $0.overlaps(span) }
        if option.part.isTall, !atWindow.isEmpty { return nil }
        var cost = before.cost + option.cost + wobble(option, span, index)
        // Water and gas don't reach rows that stand free without a lot of work.
        if stretch.isFree { cost += option.part.isTall ? 400 : 60 }
        var last = Last.base
        var since = further(before.since, option.steps)
        if before.last == .tallInside, !option.part.isTall { cost += 90 }
        func has(_ part: Part) -> Bool { mask >> part.rawValue & 1 == 1 }
        switch option.part {
        case .sink:
            last = .sink
            cost += squeeze(before.since, 13...24)
            since = 1
            if has(.dishwasher), before.last != .dishwasher { cost += 60 }
            let middle = (span.lowerBound + span.upperBound) / 2
            let off = atWindow.map { abs(($0.lowerBound + $0.upperBound) / 2 - middle) }.min()
            if let off { cost += min(Int(off * 20), 12) } else if hasWindows { cost += 25 }
            if before.last == .wall || before.last == .tallAtEnd { cost += 8 }
        case .hob:
            last = .hob
            cost += squeeze(before.since, 1...12)
            since = 13
            if !atWindow.isEmpty { cost += 200 }
            switch before.last {
            case .wall, .afterRow, .tallAtEnd, .tallInside: cost += 80
            case .open: cost += 30
            case .narrowAtEnd: cost += 35
            default: break
            }
        case .dishwasher:
            last = .dishwasher
            if has(.sink), before.last != .sink { cost += 60 }
            if before.last == .afterRow { cost += 50 }
        case .washer:
            if before.last == .afterRow { cost += 50 }
        case .fridge, .oven, .pantry:
            since = 0
            switch before.last {
            case .wall, .open: last = .tallAtEnd
            case .tallAtEnd: last = .tallAtEnd
            case .tallInside: last = .tallInside
            case .afterRow:
                last = .tallAtEnd
                cost += 150
            case .hob:
                last = .tallInside
                cost += 80
            case .narrowAtHob:
                last = .tallInside
                cost += 35
            default: last = .tallInside
            }
            if before.last != .tallAtEnd, before.last != .tallInside { cost += 12 }
        }
        return Node(
            cost: cost, last: last, since: since, parent: node,
            unit: .init(option.kind, Double(option.steps * Self.step) / 1000), stretch: index)
    }

    /// Makes other places more or less attractive in each variant, and nothing in the first.
    private func wobble(_ option: Option, _ span: ClosedRange<Double>, _ index: Int) -> Int {
        guard seed > 0 else { return 0 }
        var hash = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15
        for value in [option.part.rawValue, index, Int(span.lowerBound / 0.8)] {
            hash = (hash ^ UInt64(value + 1)) &* 0xBF58_476D_1CE4_E5B9
            hash ^= hash >> 29
        }
        return Int(hash % 60)
    }
}
