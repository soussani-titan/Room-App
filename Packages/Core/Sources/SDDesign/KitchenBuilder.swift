import Foundation
import SDCatalog
import SDCore

/// Turns a kitchen's plan into furniture.
public struct KitchenBuilder {
    private let kitchen: Kitchen
    private let style: Kitchen.Style
    private let site: KitchenSite
    private let ceiling: Double
    private var pieces: [PlacedItem] = []

    private init(_ kitchen: Kitchen, _ floor: Floor, _ room: Room) {
        self.kitchen = kitchen
        style = kitchen.style
        site = KitchenSite(floor, room, kitchen.style)
        ceiling = room.type.isOutdoor ? 3 : room.finishedHeight
    }

    /// The kitchen's pieces, all in one group. Walls that are gone leave out their row.
    public static func pieces(of kitchen: Kitchen, in floor: Floor) -> [PlacedItem] {
        guard let room = floor.rooms.first(where: { $0.id == kitchen.room }) else { return [] }
        var builder = KitchenBuilder(kitchen, floor, room)
        for run in kitchen.runs {
            guard let line = builder.site.line(run.place) else { continue }
            builder.build(run, on: line)
        }
        return builder.pieces
    }

    // MARK: Placing

    /// The same piece keeps its identity when the kitchen changes, so it isn't built anew.
    private func id(_ number: Int) -> UUID {
        var bytes = kitchen.id.uuid
        bytes.14 ^= UInt8((number + 1) >> 8 & 0xff)
        bytes.15 ^= UInt8((number + 1) & 0xff)
        return UUID(uuid: bytes)
    }

    /// - Parameters:
    ///   - back: distance of its back from the line.
    ///   - size: width, height and depth.
    private mutating func put(
        _ catalogID: String, _ line: KitchenSite.Line, x: ClosedRange<Double>, back: Double = 0,
        elevation: Double = 0, height: Double, depth: Double, _ finishes: [Slot: Finish] = [:],
        _ joinery: Joinery? = nil
    ) {
        let middle = (x.lowerBound + x.upperBound) / 2
        var item = PlacedItem(
            id: id(pieces.count), catalogID: catalogID, floor: kitchen.floor,
            position: line.point(middle) + line.normal * (back + depth / 2), elevation: elevation,
            angle: atan2(-line.normal.x, line.normal.y),
            size: [x.upperBound - x.lowerBound, height, depth], group: kitchen.id, joinery: joinery)
        for (slot, finish) in finishes { item.setFinish(finish, of: slot) }
        pieces.append(item)
    }

    private var fronts: [Slot: Finish] {
        [.body: style.fronts, .front: style.fronts, .legs: style.fronts, .handles: style.handles]
    }

    /// Room for handles in front of the cabinets.
    private var handle: Double { style.handle == .none ? 0 : Cabinet.handleDepth }
    private var caseHeight: Double { style.counterHeight - style.worktopThickness }
    private var tallHeight: Double { min(style.tallHeight, ceiling - 0.02) }

    private func build(_ columns: [Cabinet.Column], _ base: Cabinet.Base = .plinth) -> Joinery {
        .cabinet(
            Cabinet(
                columns, base: base, handle: style.handle, baseHeight: base == .none ? nil : style.plinth))
    }

    // MARK: Rows

    private typealias Spot = (unit: Kitchen.Unit, x: ClosedRange<Double>)

    private static func spots(_ units: [Kitchen.Unit], from start: Double) -> [Spot] {
        var place = start
        return units.map { unit in
            defer { place += unit.width }
            return (unit, place...place + unit.width)
        }
    }

    private mutating func build(_ run: Kitchen.Run, on line: KitchenSite.Line) {
        let lower = Self.spots(run.lower, from: run.start)
        for (index, spot) in lower.enumerated() {
            buildLower(spot, line, isBesideTall: isTallFiller(index, lower))
        }
        for spot in Self.spots(run.upper, from: run.upperStart) { buildUpper(spot, line) }
        let tops = worktops(lower, run)
        for top in tops { buildWorktop(top, lower, line) }
        if run.isFree, let first = tops.first, let last = tops.last {
            put(
                "fitted-back", line, x: first.lowerBound...last.upperBound, back: -0.016, height: caseHeight,
                depth: 0.016, [.body: style.fronts])
        } else if style.splash != .none {
            for top in tops { buildSplash(top, run, line) }
        }
    }

    /// A filler beside something tall goes up as high, unless there is worktop on its other side.
    private func isTallFiller(_ index: Int, _ row: [Spot]) -> Bool {
        guard row[index].unit.kind == .filler else { return false }
        let others = [index - 1, index + 1].filter(row.indices.contains).map { row[$0].unit.kind }
        return others.contains(where: \.isTall) && !others.contains(where: \.hasWorktop)
    }

    private func worktops(_ row: [Spot], _ run: Kitchen.Run) -> [ClosedRange<Double>] {
        var tops: [ClosedRange<Double>] = []
        for (index, spot) in row.enumerated()
        where spot.unit.kind.hasWorktop && !isTallFiller(index, row) {
            if let last = tops.last, abs(last.upperBound - spot.x.lowerBound) < 1e-6 {
                tops[tops.count - 1] = last.lowerBound...spot.x.upperBound
            } else {
                tops.append(spot.x)
            }
        }
        // The worktop of the row that goes through reaches past its fronts.
        for index in tops.indices {
            var (low, high) = (tops[index].lowerBound, tops[index].upperBound)
            if meetsRow(at: low, of: run) { low += style.overhang }
            if meetsRow(at: high, of: run) { high -= style.overhang }
            tops[index] = low...max(high, low)
        }
        return tops
    }

    /// The fronts of another row are at this end.
    private func meetsRow(at place: Double, of run: Kitchen.Run) -> Bool {
        guard let line = site.line(run.place) else { return false }
        let point = line.point(place) + line.normal * (style.depth / 2)
        return kitchen.runs.contains { other in
            guard other.place != run.place, let line = site.line(other.place) else { return false }
            let along = line.direction.dot(point - line.start)
            return abs(line.normal.dot(point - line.start) - style.depth) < 0.01
                && along > other.start - 0.01 && along < other.start + other.length + 0.01
        }
    }

    // MARK: Below

    private mutating func buildLower(
        _ spot: Spot, _ line: KitchenSite.Line, isBesideTall: Bool
    ) {
        typealias Row = Cabinet.Row
        var finishes = fronts
        if spot.unit.kind == .open { finishes[.body] = style.bodies }
        let depth = style.depth + (spot.unit.kind == .open ? 0 : handle)
        let x = spot.x
        func column(_ rows: [Row]) -> [Cabinet.Column] { [.init(rows)] }
        var id = "fitted-doors"
        var columns = column([Row(.door)])
        var height = caseHeight
        let tall = tallHeight - style.plinth
        switch spot.unit.kind {
        case .gap, .wallDoors, .wallGlass, .wallOpen, .hood: return
        case .filler:
            let top = isBesideTall ? tallHeight : caseHeight
            return put(
                "fitted-filler", line, x: x, back: style.depth - 0.016, elevation: style.plinth,
                height: top - style.plinth, depth: 0.016, [.body: style.fronts])
        case .washer:
            return put("washing-machine", line, x: x, back: 0.02, height: min(0.85, caseHeight), depth: 0.6)
        case .dishwasher(isBuiltIn: false):
            return put(
                x.upperBound - x.lowerBound < 0.5 ? "dishwasher-45" : "dishwasher-60", line, x: x,
                back: 0.02, height: min(0.85, caseHeight), depth: 0.6)
        case .fridge(isBuiltIn: false):
            let middle = (x.lowerBound + x.upperBound) / 2
            return put(
                "fridge-60", line, x: middle - 0.3...middle + 0.3, back: 0.03, height: min(2, ceiling - 0.05),
                depth: 0.67)
        case .doors: break
        case .drawers:
            id = "fitted-drawers"
            columns = column([Row(.drawer, 0.5), Row(.drawer), Row(.drawer)])
        case .open:
            id = "fitted-open"
            columns = column([Row(.open), Row(.open)])
        case .corner(let hidden, let atStart):
            id = "fitted-corner"
            let door = Cabinet.Column([Row(.door)], width: spot.unit.width - hidden)
            let blind = Cabinet.Column([Row(.panel)], width: hidden)
            columns = atStart ? [blind, door] : [door, blind]
        case .sink: id = "fitted-sink"
        case .hob(let hasOven):
            id = hasOven ? "fitted-hob" : "fitted-drawers"
            columns = column(
                hasOven
                    ? [Row(.open, 0.595), Row(.drawer, max(height - style.plinth - 0.595, 0.05))]
                    : [Row(.drawer, 0.5), Row(.drawer), Row(.drawer)])
        case .dishwasher:
            id = "fitted-dishwasher"
            columns = column([Row(.drawer)])
        case .fridge, .pantry:
            id = spot.unit.kind == .pantry ? "fitted-pantry" : "fitted-fridge"
            height = tallHeight
            columns = column([Row(.door, tall * 0.63), Row(.door, tall * 0.37)])
        case .ovenTower:
            id = "fitted-oven-tower"
            height = tallHeight
            columns = column([
                Row(.door, max(tall - 1.05 - 0.64, 0.1)), Row(.open, 0.455), Row(.open, 0.595),
                Row(.drawer, 0.32), Row(.drawer, 0.32),
            ])
        }
        var joinery = build(columns)
        if spot.unit.kind == .sink, case .cabinet(var cabinet) = joinery {
            cabinet.isOpenAbove = true
            joinery = .cabinet(cabinet)
        }
        put(id, line, x: x, height: height, depth: depth, finishes, joinery)
        buildInside(spot, line)
    }

    /// Appliances with a place inside or on top of a cabinet.
    private mutating func buildInside(_ spot: Spot, _ line: KitchenSite.Line) {
        let middle = (spot.x.lowerBound + spot.x.upperBound) / 2
        func around(_ width: Double) -> ClosedRange<Double> { middle - width / 2...middle + width / 2 }
        // Their handles stick out 4 cm.
        let back = style.depth + 0.04 - 0.57
        switch spot.unit.kind {
        case .sink:
            let isDouble = spot.unit.width > 0.85
            put(
                isDouble ? "fitted-sink-bowl-double" : "fitted-sink-bowl", line, x: around(sinkWidth(spot)),
                back: 0.06, elevation: style.counterHeight - 0.1885, height: 0.5, depth: 0.5)
        case .hob(let hasOven):
            let isWide = spot.unit.width > 0.7
            put(
                isWide ? "hob-80" : "hob-60", line, x: around(isWide ? 0.78 : 0.59), back: 0.05,
                elevation: style.counterHeight - 0.044, height: 0.05, depth: 0.52)
            if hasOven {
                put(
                    "oven", line, x: spot.x, back: back, elevation: caseHeight - 0.593, height: 0.59,
                    depth: 0.57)
            }
        case .ovenTower:
            let low = style.plinth + 0.64
            put("oven", line, x: spot.x, back: back, elevation: low + 0.0025, height: 0.59, depth: 0.57)
            put(
                "oven-compact", line, x: spot.x, back: back, elevation: low + 0.5975, height: 0.45,
                depth: 0.57)
        default: break
        }
    }

    private func sinkWidth(_ spot: Spot) -> Double {
        spot.unit.width > 0.85 ? 0.8 : min(spot.unit.width - 0.08, 0.56)
    }

    private mutating func buildWorktop(_ top: ClosedRange<Double>, _ row: [Spot], _ line: KitchenSite.Line) {
        let behind = line.isFree ? style.seating : 0
        let holes = row.filter { $0.unit.kind == .sink && $0.x.overlaps(top) }.map { spot -> Worktop.Hole in
            let middle = (spot.x.lowerBound + spot.x.upperBound) / 2 - top.lowerBound
            // The sink's rim covers the edges of the hole.
            let half = sinkWidth(spot) / 2 - 0.01
            return .init(x: middle - half...middle + half, z: behind + 0.07...behind + 0.55)
        }
        put(
            "fitted-worktop", line, x: top, back: -behind, elevation: caseHeight,
            height: style.worktopThickness, depth: behind + style.depth + style.overhang,
            [.top: style.worktop], .worktop(.init(holes: holes)))
    }

    // MARK: Above

    private mutating func buildUpper(_ spot: Spot, _ line: KitchenSite.Line) {
        let height = min(style.wallHeight, ceiling - 0.02 - style.wallBottom)
        guard height > 0.2 else { return }
        if spot.unit.kind == .hood {
            let low = style.counterHeight + 0.65
            put(
                spot.unit.width > 0.7 ? "hood-90" : "hood-60", line, x: spot.x, elevation: low,
                height: min(max(ceiling - low, 0.4), 1.2), depth: 0.48)
            return
        }
        let (id, rows): (String, [Cabinet.Row])
        switch spot.unit.kind {
        case .wallDoors: (id, rows) = ("fitted-wall-doors", [.init(.door)])
        case .wallGlass: (id, rows) = ("fitted-wall-glass", [.init(.glassDoor)])
        case .wallOpen: (id, rows) = ("fitted-wall-open", [.init(.open), .init(.open)])
        case .filler:
            return put(
                "fitted-filler", line, x: spot.x, back: style.wallDepth - 0.016, elevation: style.wallBottom,
                height: height, depth: 0.016, [.body: style.fronts])
        default: return
        }
        var finishes = fronts
        if rows[0].fill != .door { finishes[.body] = style.bodies }
        put(
            id, line, x: spot.x, elevation: style.wallBottom, height: height,
            depth: style.wallDepth + (rows[0].fill == .open ? 0 : handle), finishes,
            build([.init(rows)], Cabinet.Base.none))
    }

    /// Covers the wall from the worktop to the wall cabinets, around windows.
    private mutating func buildSplash(
        _ top: ClosedRange<Double>, _ run: Kitchen.Run, _ line: KitchenSite.Line
    ) {
        let low = style.counterHeight
        let usual = style.splash == .low ? low + 0.1 : style.wallBottom
        let hoods = Self.spots(run.upper, from: run.upperStart).filter { $0.unit.kind == .hood }
        let windows = line.windows.filter {
            $0.opening.sill < low + 0.65 && $0.opening.sill + $0.opening.height > low
        }
        let cuts =
            ([top.lowerBound, top.upperBound]
            + (hoods.map(\.x) + windows.map(\.range)).flatMap { [$0.lowerBound, $0.upperBound] })
            .filter { $0 >= top.lowerBound && $0 <= top.upperBound }.sorted()
        for (a, b) in zip(cuts, cuts.dropFirst()) where b - a > 0.01 {
            let middle = (a + b) / 2
            var high = usual
            if style.splash == .full, hoods.contains(where: { $0.x.contains(middle) }) { high = low + 0.65 }
            if let window = windows.first(where: { $0.range.contains(middle) }) {
                high = min(high, window.opening.sill)
            }
            guard high - low > 0.03 else { continue }
            put(
                "fitted-splash", line, x: a...b, elevation: low, height: high - low, depth: 0.01,
                [.body: style.backsplash])
        }
    }
}

extension Kitchen {
    /// Which way its longest row faces, and from which side nothing stands in front of it.
    public func view(in floor: Floor) -> (angle: Double, isFromLeft: Bool)? {
        guard let room = floor.rooms.first(where: { $0.id == self.room }),
            let main = runs.filter({ !$0.isFree }).max(by: { $0.length < $1.length }) ?? runs.first
        else { return nil }
        let site = KitchenSite(floor, room, style)
        guard let line = site.line(main.place) else { return nil }
        // Rows at a right angle to it stand on its right or on its left.
        let right = runs.reduce(0) { sum, run in
            guard run.place != main.place, let other = site.line(run.place) else { return sum }
            return sum - other.normal.dot(line.direction) * run.length
        }
        return (atan2(-line.normal.x, line.normal.y), right >= 0)
    }
}
