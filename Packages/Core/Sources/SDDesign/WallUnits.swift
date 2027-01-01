import Foundation
import SDCore

/// Hangs cabinets and a hood above a row, in line with the cabinets below.
struct WallUnits {
    private let site: KitchenSite
    private let line: KitchenSite.Line
    private let style: Kitchen.Style

    init(_ site: KitchenSite, _ line: KitchenSite.Line, _ style: Kitchen.Style) {
        self.site = site
        self.line = line
        self.style = style
    }

    private struct Block {
        let range: ClosedRange<Double>
        let unit: Kitchen.Unit?
    }

    func fill(_ run: inout Kitchen.Run, wishes: Kitchen.Wishes = .init()) {
        run.upperStart = run.start
        run.upper = []
        guard !run.isFree else { return }
        var place = run.start
        var edges = [place]
        var blocks: [Block] = []
        var hob: ClosedRange<Double>?
        for unit in run.lower {
            let range = place...place + unit.width
            if unit.kind.isTall || unit.kind == .gap { blocks.append(.init(range: range, unit: nil)) }
            if case .hob = unit.kind { hob = range }
            place = range.upperBound
            edges.append(place)
        }
        let (bottom, top) = (style.wallBottom, style.wallBottom + style.wallHeight)
        for window in line.windows {
            let opening = window.opening
            guard opening.sill < top, opening.sill + opening.height > bottom else { continue }
            blocks.append(
                .init(range: window.range.lowerBound - 0.02...window.range.upperBound + 0.02, unit: nil))
        }
        // In a corner, wall cabinets are less deep than the ones below.
        var start = run.start
        if run.lower.first?.kind == .filler,
            line.stretches.first.map({ run.start - $0.lowerBound }) ?? 0 > 0.3
        {
            start -= style.depth - style.wallDepth
        }
        var end = place
        if run.lower.last?.kind == .filler, line.stretches.last.map({ $0.upperBound - place }) ?? 0 > 0.3 {
            end += style.depth - style.wallDepth
        }
        run.upperStart = start
        if wishes.hasHood, let hob {
            let wide = hob.upperBound - hob.lowerBound > 0.62 ? 0.9 : 0.6
            let middle = (hob.lowerBound + hob.upperBound) / 2
            let range = middle - wide / 2...middle + wide / 2
            let isFree = range.lowerBound >= start - 1e-6 && range.upperBound <= end + 1e-6
            if isFree, !blocks.contains(where: { $0.range.reaches(into: range) }) {
                blocks.append(.init(range: range, unit: .init(.hood, wide)))
            }
        }
        var units: [Kitchen.Unit] = []
        var at = start
        for block in blocks.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) + [
            .init(range: end...end, unit: nil)
        ] {
            let (low, high) = (min(max(block.range.lowerBound, at), end), min(block.range.upperBound, end))
            if low > at + 1e-6 {
                units += cabinets(
                    from: at, to: low, edges, wishes,
                    isAtWall: (
                        at == start && isAtWall(run.lower.first), low == end && isAtWall(run.lower.last)
                    ))
                at = low
            }
            guard high > at + 1e-6 else { continue }
            units.append(block.unit ?? .init(.gap, high - at))
            at = high
        }
        run.upper = units
    }

    private func isAtWall(_ unit: Kitchen.Unit?) -> Bool {
        switch unit?.kind {
        case .filler, .corner: true
        default: false
        }
    }

    /// Fills a free part of the wall. Cabinets end where those below do, as far as that works.
    private func cabinets(
        from low: Double, to high: Double, _ edges: [Double], _ wishes: Kitchen.Wishes,
        isAtWall: (low: Bool, high: Bool)
    ) -> [Kitchen.Unit] {
        guard wishes.hasWallUnits, high - low >= 0.295 else { return [.init(.gap, high - low)] }
        var cuts = [low] + edges.filter { $0 > low + 0.295 && $0 < high - 0.295 } + [high]
        cuts = cuts.reduce(into: []) { kept, cut in
            if let last = kept.last, cut - last < 0.145 { return }
            kept.append(cut)
        }
        cuts[cuts.count - 1] = high
        var units: [Kitchen.Unit] = []
        for (number, (a, b)) in zip(cuts, cuts.dropFirst()).enumerated() {
            let (widths, rest) = Self.split(b - a)
            var part = widths.map { Kitchen.Unit(.wallDoors, $0) }
            if rest > 0.0005 {
                let isFirst = number == 0
                let isLast = number == cuts.count - 2
                let atStart = isFirst && isAtWall.low || isFirst && !isLast
                let isBoard =
                    rest >= 0.005 && (!isFirst && !isLast || (atStart ? isAtWall.low : isAtWall.high))
                part.insert(.init(isBoard ? .filler : .gap, rest), at: atStart ? 0 : part.count)
            }
            units += part
        }
        return units
    }

    /// Standard widths that come closest to a length, with as few cabinets as possible.
    static func split(_ length: Double) -> (widths: [Double], rest: Double) {
        let total = Int((length * 1000).rounded())
        let sizes = KitchenPlanner.widths.map { Int(($0 * 1000).rounded()) }.filter { $0 <= 1000 }.reversed()
        var best: (widths: [Int], cost: Int) = ([], total * 2)
        func search(_ widths: [Int], _ left: Int) {
            let cost = left + widths.reduce(0) { $0 + 60 + max(300 - $1, 0) / 2 }
            if cost < best.cost { best = (widths, cost) }
            guard widths.count < 4 else { return }
            for size in sizes where size <= left && size <= widths.last ?? .max {
                search(widths + [size], left - size)
            }
        }
        search([], total)
        return (
            best.widths.map { Double($0) / 1000 }, Double(total - best.widths.reduce(0, +)) / 1000
        )
    }
}

extension ClosedRange<Double> {
    /// Overlaps by more than a shared end.
    fileprivate func reaches(into other: ClosedRange<Double>) -> Bool {
        lowerBound < other.upperBound - 1e-6 && other.lowerBound < upperBound - 1e-6
    }
}
