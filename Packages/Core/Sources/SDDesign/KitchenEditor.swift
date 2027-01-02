import Foundation
import SDCore

/// Changes single units of a planned kitchen. Every row keeps its length.
public struct KitchenEditor {
    private let floor: Floor
    private let room: Room

    public init(_ floor: Floor, _ room: Room) {
        self.floor = floor
        self.room = room
    }

    // MARK: Order

    /// Trades places with the next unit. Nil when that isn't possible.
    public func moving(_ index: Int, by step: Int, run: Int, in kitchen: Kitchen) -> Kitchen? {
        guard let row = row(run, kitchen), row.indices.contains(index), row.indices.contains(index + step),
            canMove(row[index]), canMove(row[index + step])
        else { return nil }
        var units = row
        units.swapAt(index, index + step)
        return replacing(units, run, kitchen)
    }

    private func canMove(_ unit: Kitchen.Unit) -> Bool {
        switch unit.kind {
        case .corner, .filler, .gap: false
        default: true
        }
    }

    // MARK: Kinds

    /// What else could be here, at this width.
    public func kinds(for position: (isUpper: Bool, index: Int), run: Int, in kitchen: Kitchen)
        -> [Kitchen.Unit.Kind]
    {
        guard kitchen.runs.indices.contains(run) else { return [] }
        if position.isUpper {
            guard let unit = kitchen.runs[run].upper.at(position.index), unit.kind.isWallCabinet else {
                return []
            }
            return [.wallDoors, .wallGlass, .wallOpen]
        }
        guard let unit = kitchen.runs[run].lower.at(position.index) else { return [] }
        switch unit.kind {
        case .doors, .drawers, .open, .pantry:
            let all: [Kitchen.Unit.Kind] = [.doors, .drawers, .open, .pantry]
            return all.filter { kind in
                kind == unit.kind
                    || setting(kind, at: position, run: run, in: kitchen) != nil
                        && (kind != .pantry || (0.3...0.6).contains(unit.width))
            }
        default: return []
        }
    }

    public func setting(
        _ kind: Kitchen.Unit.Kind, at position: (isUpper: Bool, index: Int), run: Int, in kitchen: Kitchen
    ) -> Kitchen? {
        guard kitchen.runs.indices.contains(run) else { return nil }
        if position.isUpper {
            guard kitchen.runs[run].upper.at(position.index) != nil else { return nil }
            var kitchen = kitchen
            kitchen.runs[run].upper[position.index].kind = kind
            return kitchen
        }
        var units = kitchen.runs[run].lower
        guard units.at(position.index) != nil else { return nil }
        units[position.index].kind = kind
        return replacing(units, run, kitchen)
    }

    // MARK: Widths

    /// Widths a cabinet can have if one of those beside it takes up the difference.
    public func widths(for index: Int, run: Int, in kitchen: Kitchen) -> [Double] {
        guard let row = row(run, kitchen), let unit = row.at(index), unit.kind.isCabinet else { return [] }
        return KitchenPlanner.widths.filter {
            $0 == unit.width || resizing(index, to: $0, run: run, in: kitchen) != nil
        }
    }

    public func resizing(_ index: Int, to width: Double, run: Int, in kitchen: Kitchen) -> Kitchen? {
        guard let row = row(run, kitchen), let unit = row.at(index), unit.kind.isCabinet else { return nil }
        for other in [index + 1, index - 1] {
            guard let neighbour = row.at(other), neighbour.kind.isCabinet else { continue }
            let rest = ((neighbour.width + unit.width - width) * 1000).rounded() / 1000
            var units = row
            units[index].width = width
            if KitchenPlanner.widths.contains(rest) {
                units[other].width = rest
            } else if abs(rest) < 1e-6 {
                units.remove(at: other)
            } else {
                continue
            }
            if let changed = replacing(units, run, kitchen) { return changed }
        }
        return nil
    }

    /// Two narrower cabinets in place of one.
    public func splitting(_ index: Int, run: Int, in kitchen: Kitchen) -> Kitchen? {
        guard let row = row(run, kitchen), let unit = row.at(index), unit.kind.isCabinet else { return nil }
        let widths = KitchenPlanner.widths
        let half = widths.filter { first in
            first >= unit.width / 2 && widths.contains(((unit.width - first) * 1000).rounded() / 1000)
        }.min()
        guard let half else { return nil }
        var units = row
        units[index].width = half
        units.insert(.init(unit.kind, unit.width - half), at: index + 1)
        return replacing(units, run, kitchen)
    }

    // MARK: Checking

    private func row(_ run: Int, _ kitchen: Kitchen) -> [Kitchen.Unit]? {
        kitchen.runs.indices.contains(run) ? kitchen.runs[run].lower : nil
    }

    /// The kitchen with another row, unless something in it would be in the way.
    private func replacing(_ units: [Kitchen.Unit], _ index: Int, _ kitchen: Kitchen) -> Kitchen? {
        var kitchen = kitchen
        let site = KitchenSite(floor, room, kitchen.style)
        guard let line = site.line(kitchen.runs[index].place) else { return nil }
        var place = kitchen.runs[index].start
        for unit in units {
            let range = place + 0.005...place + unit.width - 0.005
            if unit.kind.isTall, line.windows.contains(where: { $0.range.overlaps(range) }) { return nil }
            place += unit.width
        }
        let isChanged = units != kitchen.runs[index].lower
        kitchen.runs[index].lower = units
        if isChanged {
            WallUnits(site, line, kitchen.style).fill(&kitchen.runs[index], wishes: kitchen.wishes)
        }
        return kitchen
    }
}

extension Kitchen.Unit.Kind {
    /// A plain cabinet below the worktop, which can have any width.
    public var isCabinet: Bool { self == .doors || self == .drawers || self == .open }
    public var isWallCabinet: Bool { self == .wallDoors || self == .wallGlass || self == .wallOpen }
}

extension Array {
    fileprivate func at(_ index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
