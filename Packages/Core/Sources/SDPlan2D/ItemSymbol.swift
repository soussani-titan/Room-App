import Foundation
import SDCatalog
import SDCore

/// Furniture as seen from above, the way architects draw it.
struct ItemSymbol {
    /// In the item's own axes: x to the right as seen from the front's left, y towards the front.
    private var shapes: [Drawing.Shape] = []
    private let fill: Drawing.Ink?
    private let line: Drawing.Stroke
    private let w: Double
    private let d: Double

    /// What hangs higher than this is above the cut, so it is only hinted at.
    private static let cut = 1.3

    static func shapes(of item: PlacedItem) -> [Drawing.Shape] {
        let isAbove = item.elevation >= cut || item.mount == .ceiling
        var symbol = ItemSymbol(item, isAbove: isAbove)
        symbol.draw(item.shape, isAbove: isAbove)
        func place(_ point: PlanPoint) -> PlanPoint {
            item.position + item.along * (item.isMirrored ? -point.x : point.x) + item.front * point.y
        }
        return symbol.shapes.map { shape in
            switch shape {
            case .polygon(let corners, let fill, let stroke):
                .polygon(corners.map(place), fill: fill, stroke: stroke)
            case .line(let a, let b, let stroke): .line(place(a), place(b), stroke)
            default: shape
            }
        }
    }

    private init(_ item: PlacedItem, isAbove: Bool) {
        fill = isAbove ? nil : .furniture
        line = .init(.furnitureLine, 0.75, dash: isAbove ? [3, 3] : [])
        (w, d) = (item.size.x, item.size.z)
    }

    // MARK: Pieces

    /// A rectangle given by shares of the item: 0 is left or back, 1 is right or front.
    private mutating func box(
        _ x: ClosedRange<Double>, _ y: ClosedRange<Double>, round: Double = 0, filled: Bool = true
    ) {
        boxMetres(
            (x.lowerBound - 0.5) * w, (x.upperBound - 0.5) * w, (y.lowerBound - 0.5) * d,
            (y.upperBound - 0.5) * d, round: round, filled: filled)
    }

    private mutating func boxMetres(
        _ x0: Double, _ x1: Double, _ y0: Double, _ y1: Double, round: Double = 0, filled: Bool = true
    ) {
        guard x1 > x0, y1 > y0 else { return }
        let r = min(round, (x1 - x0) / 2, (y1 - y0) / 2)
        var corners: [PlanPoint] = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
        if r > 0.005 {
            let centers: [(PlanPoint, Double)] = [
                ([x0 + r, y0 + r], .pi), ([x1 - r, y0 + r], 1.5 * .pi), ([x1 - r, y1 - r], 0),
                ([x0 + r, y1 - r], .pi / 2),
            ]
            corners = centers.flatMap { center, start in
                (0...4).map { step in
                    let angle = start + Double(step) * .pi / 8
                    return center + [cos(angle) * r, sin(angle) * r]
                }
            }
        }
        shapes.append(.polygon(corners, fill: filled ? fill : nil, stroke: line))
    }

    private mutating func ellipse(
        _ x: Double = 0.5, _ y: Double = 0.5, width: Double, depth: Double, filled: Bool = true
    ) {
        let center = PlanPoint(x: (x - 0.5) * w, y: (y - 0.5) * d)
        let corners = (0..<28).map { step -> PlanPoint in
            let angle = Double(step) * 2 * .pi / 28
            return center + [cos(angle) * width / 2, sin(angle) * depth / 2]
        }
        shapes.append(.polygon(corners, fill: filled ? fill : nil, stroke: line))
    }

    private mutating func stroke(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) {
        shapes.append(.line([(x0 - 0.5) * w, (y0 - 0.5) * d], [(x1 - 0.5) * w, (y1 - 0.5) * d], line))
    }

    private mutating func cross() {
        stroke(0, 0, 1, 1)
        stroke(0, 1, 1, 0)
    }

    // MARK: Shapes

    /// Solid up to where the plan is cut and dashed above, with an arrow that points up.
    private mutating func stairs(_ stairs: Stairs) {
        let above = Drawing.Stroke(.furnitureLine, 0.75, dash: [3, 3])
        for step in stairs.steps {
            let (x, z) = (step.area.x, step.area.z)
            let corners: [PlanPoint] = [
                [x.lowerBound, z.lowerBound], [x.upperBound, z.lowerBound], [x.upperBound, z.upperBound],
                [x.lowerBound, z.upperBound],
            ]
            let isCut = step.top > Self.cut
            shapes.append(.polygon(corners, fill: isCut ? nil : fill, stroke: isCut ? above : line))
        }
        arrow(Self.way(up: stairs))
    }

    /// Up the middle of the flights, around the landing.
    static func way(up stairs: Stairs) -> [PlanPoint] {
        let flights = stairs.flights
        let end = stairs.exit.middle - stairs.exit.direction * (stairs.tread * 0.4)
        guard let landing = stairs.landing, flights.count > 1 else { return [flights[0].start, end] }
        let middle = (landing.area.z.lowerBound + landing.area.z.upperBound) / 2
        let turn = PlanPoint(x: flights[0].start.x, y: middle)
        return stairs.form == .half
            ? [flights[0].start, turn, [flights[1].start.x, middle], end] : [flights[0].start, turn, end]
    }

    private mutating func arrow(_ path: [PlanPoint]) {
        for (a, b) in zip(path, path.dropFirst()) { shapes.append(.line(a, b, line)) }
        for (a, b) in Self.head(path) { shapes.append(.line(a, b, line)) }
    }

    /// The two short lines of an arrow's point.
    static func head(_ path: [PlanPoint]) -> [(PlanPoint, PlanPoint)] {
        guard let tip = path.last, path.count > 1 else { return [] }
        let back = (path[path.count - 2] - tip).normalized * 0.14
        return [0.6, -0.6].map { (tip, tip + back + back.perpendicular * $0) }
    }

    private mutating func draw(_ shape: Shape, isAbove: Bool) {
        switch shape {
        case .connection: break  // See `ConnectionPlan`.
        case .own(let id):
            let outline = Catalog.ownPiece(id)?.outline ?? []
            guard outline.count > 2 else { return box(0...1, 0...1) }
            shapes.append(
                .polygon(
                    outline.map { PlanPoint(($0.x - 0.5) * w, ($0.y - 0.5) * d) }, fill: fill, stroke: line))
        case .sofa(let sofa): self.sofa(sofa)
        case .bed(let bed): self.bed(pillows: bed.pillows)
        case .bunkBed: bed(pillows: 1)
        case .crib:
            box(0...1, 0...1)
            box(0.06...0.94, 0.1...0.9, round: 0.05)
        case .table(let table):
            switch table.top {
            case .rectangle: box(0...1, 0...1)
            case .rounded: box(0...1, 0...1, round: min(w, d) * 0.12)
            case .oval: ellipse(width: w, depth: d)
            }
        case .chair, .officeChair:
            box(0.04...0.96, 0.1...1, round: 0.08)
            box(0...1, 0...0.16, round: 0.03)
        case .stool, .pouf: ellipse(width: w, depth: d)
        case .ottoman: box(0...1, 0...1, round: 0.06)
        case .bench(let hasBack):
            box(0...1, 0...1, round: 0.02)
            if hasBack { stroke(0, 0.14, 1, 0.14) }
        case .lounger:
            box(0...1, 0...1, round: 0.04)
            stroke(0, 0.3, 1, 0.3)
        case .cabinet(let cabinet):
            box(0...1, 0...1)
            let total = cabinet.columns.map(\.width).reduce(0, +)
            var x = 0.0
            for column in cabinet.columns.dropLast() {
                x += column.width / max(total, 1e-6)
                stroke(x, 0, x, 1)
            }
            if d > 0.2 { stroke(0, 1 - 0.03 / d, 1, 1 - 0.03 / d) }
        case .fridge, .oven, .dishwasher, .washer, .microwave:
            box(0...1, 0...1)
            if !isAbove { appliance(shape) }
        case .hob(let zones):
            box(0...1, 0...1, round: 0.01)
            burners(zones)
        case .kitchenSink(let bowls):
            box(0...1, 0...1)
            for index in 0..<max(bowls, 1) {
                let width = 0.9 / Double(max(bowls, 1))
                let x = 0.05 + width * Double(index)
                box(x + 0.02...x + width - 0.02, 0.2...0.88, round: 0.05, filled: false)
            }
            ellipse(0.5, 0.12, width: 0.04, depth: 0.04, filled: false)
        case .insetSink(let bowls):
            for index in 0..<max(bowls, 1) {
                let width = 1 / Double(max(bowls, 1))
                box(
                    width * Double(index) + 0.02...width * Double(index + 1) - 0.02, 0.16...0.98,
                    round: 0.04)
            }
            ellipse(0.5, 0.08, width: 0.04, depth: 0.04, filled: false)
        case .worktop: box(0...1, 0...1)
        case .stairs(let stairs): self.stairs(stairs)
        case .hood:
            box(0...1, 0...1)
            cross()
        case .toilet(let isWallHung):
            if !isWallHung { box(0.05...0.95, 0...0.28, round: 0.03) }
            let back = isWallHung ? 0.0 : 0.26
            ellipse(0.5, (1 + back) / 2, width: w * 0.94, depth: d * (1 - back))
            ellipse(0.5, (1 + back) / 2 + 0.03, width: w * 0.6, depth: d * (1 - back) * 0.66, filled: false)
        case .bidet:
            box(0...1, 0...1, round: min(w, d) * 0.45)
            ellipse(0.5, 0.58, width: w * 0.62, depth: d * 0.6, filled: false)
        case .washbasin: basins(1)
        case .vanity(let count): basins(count)
        case .bathtub(let isFreestanding):
            box(0...1, 0...1, round: isFreestanding ? min(w, d) * 0.5 : 0.02)
            boxMetres(
                -w / 2 + 0.07, w / 2 - 0.07, -d / 2 + 0.07, d / 2 - 0.07, round: min(w, d) * 0.4,
                filled: false)
            ellipse(0.5 + 0.35 * (w >= d ? 1 : 0), 0.5, width: 0.05, depth: 0.05, filled: false)
        case .shower:
            box(0...1, 0...1)
            cross()
            ellipse(width: 0.1, depth: 0.1)
        case .rug(let isRound):
            if isRound {
                ellipse(width: w, depth: d)
                ellipse(width: w - 0.16, depth: d - 0.16, filled: false)
            } else {
                box(0...1, 0...1)
                boxMetres(-w / 2 + 0.08, w / 2 - 0.08, -d / 2 + 0.08, d / 2 - 0.08, filled: false)
            }
        case .lamp(let lamp): self.lamp(lamp)
        case .plant:
            ellipse(width: w, depth: d)
            for step in 0..<7 {
                let angle = Double(step) * 2 * .pi / 7
                stroke(0.5, 0.5, 0.5 + 0.42 * cos(angle), 0.5 + 0.42 * sin(angle))
            }
        case .planter:
            box(0...1, 0...1)
            boxMetres(-w / 2 + 0.03, w / 2 - 0.03, -d / 2 + 0.03, d / 2 - 0.03, filled: false)
        case .parasol:
            ellipse(width: w, depth: d)
            cross()
        case .curtain:
            let folds = max(Int(w / 0.12), 4)
            for index in 0..<folds {
                let (a, b) = (Double(index) / Double(folds), Double(index + 1) / Double(folds))
                stroke(a, index % 2 == 0 ? 0 : 1, b, index % 2 == 0 ? 1 : 0)
            }
        case .piano(let style): piano(style)
        case .fireplace:
            box(0...1, 0...1)
            box(0.22...0.78, 0.35...1, filled: false)
        case .vase, .clock: ellipse(width: w, depth: d)
        case .television(let stand):
            if stand == .none { box(0...1, 0...1) } else { box(0...1, 0.4...0.6) }
        case .cooker(let zones):
            box(0...1, 0...1)
            burners(zones)
            stroke(0, 1 - 0.05 / d, 1, 1 - 0.05 / d)
        case .waterHeater, .ornament(.basket), .ornament(.fireBowl), .gadget(.speakerSmall):
            ellipse(width: w, depth: d)
        case .ornament(.tree):
            ellipse(width: w, depth: d)
            cross()
        case .sport(let sport): self.sport(sport)
        case .highChair:
            box(0...1, 0...1, round: 0.05)
            box(0.1...0.9, 0.6...0.95, round: 0.03, filled: false)
        case .pet(let pet):
            box(0...1, 0...1, round: pet == .bed ? min(w, d) * 0.3 : 0.02)
            if pet == .bed { box(0.14...0.86, 0.14...0.86, round: min(w, d) * 0.2, filled: false) }
        case .gadget, .ornament: box(0...1, 0...1, round: 0.01)
        case .coatRack, .picture, .blind, .towelRadiator, .radiator, .airConditioner, .grill, .box:
            box(0...1, 0...1)
        }
    }

    private mutating func burners(_ zones: Int) {
        let columns = Double(max((zones + 1) / 2, 1))
        for index in 0..<zones {
            let x = (Double(index / 2) + 0.5) / columns
            let size = min(w / columns, d / 2) * (index % 3 == 0 ? 0.75 : 0.6)
            ellipse(x, index % 2 == 0 ? 0.28 : 0.72, width: size, depth: size, filled: false)
        }
    }

    private mutating func sport(_ sport: Shape.Sport) {
        switch sport {
        case .treadmill:
            box(0...1, 0...1, round: 0.03)
            box(0.16...0.84, 0.2...0.97, filled: false)
        case .poolTable:
            box(0...1, 0...1, round: 0.03)
            boxMetres(-w / 2 + 0.12, w / 2 - 0.12, -d / 2 + 0.12, d / 2 - 0.12, filled: false)
        case .tableTennis:
            box(0...1, 0...1)
            stroke(0.5, 0, 0.5, 1)
            stroke(0, 0.5, 1, 0.5)
        case .swing:
            ellipse(width: w, depth: d)
            ellipse(0.5, 0.55, width: w * 0.66, depth: d * 0.66, filled: false)
        case .bike, .rower, .weightBench:
            box(0.06...0.94, 0...0.08, round: 0.01)
            box(0.06...0.94, 0.92...1, round: 0.01)
            box(0.36...0.64, 0.04...0.96, round: 0.03)
        case .dumbbells: box(0...1, 0...1)
        }
    }

    private mutating func sofa(_ sofa: Shape.Sofa) {
        // Like the 3D shape: the long seat reaches the front, the rest is one seat deep.
        let depth = (sofa.chaise == nil ? d : min(d, 0.95)) / d
        let arm =
            switch sofa.arms {
            case .none: 0.0
            case .slim: 0.1 / w
            case .wide: 0.2 / w
            case .round: 0.16 / w
            }
        let seat = (1 - 2 * arm) / Double(max(sofa.seats, 1))
        let back = 0.22 / d
        if let chaise = sofa.chaise {
            box(chaise == .left ? 0...arm + seat : 1 - arm - seat...1, 0...1, round: 0.05)
        }
        box(0...1, 0...depth, round: 0.05)
        box(arm...1 - arm, 0...back, round: 0.03)
        for index in 0..<sofa.seats {
            let isLong =
                sofa.chaise == .left && index == 0 || sofa.chaise == .right && index == sofa.seats - 1
            let x = arm + seat * Double(index)
            box(x...x + seat, back...(isLong ? 1 : depth) - 0.01, round: 0.05)
        }
    }

    private mutating func bed(pillows: Int) {
        box(0...1, 0...1, round: 0.03)
        let (count, head) = (Double(max(pillows, 1)), 0.1 / d)
        for index in 0..<pillows {
            let x = (Double(index) + 0.5) / count
            let half = min(0.35 / w, 0.42 / count)
            box(x - half...x + half, head...head + 0.4 / d, round: 0.06)
        }
        let fold = head + 0.5 / d
        if fold < 0.8 {
            box(0.02...0.98, fold...0.99, round: 0.03)
            stroke(0.02, min(fold + 0.25 / d, 0.95), 0.98, min(fold + 0.25 / d, 0.95))
        }
    }

    private mutating func piano(_ style: Shape.PianoStyle) {
        guard style == .grand else {
            box(0...1, 0...1)
            let keys = 1 - min(0.15 / d, 0.45)
            box(0.03...0.97, keys...0.98, filled: false)
            return
        }
        let corners = Shape.grandPiano(w, d).map { PlanPoint($0.x, $0.y) }
        shapes.append(.polygon(corners, fill: fill, stroke: line))
        box(0.04...0.96, 1 - 0.17 / d...1 - 0.02 / d, filled: false)
    }

    private mutating func basins(_ count: Int) {
        box(0...1, 0...1, round: 0.02)
        for index in 0..<max(count, 1) {
            let x = (Double(index) + 0.5) / Double(max(count, 1))
            ellipse(
                x, 0.57, width: min(w / Double(max(count, 1)) * 0.75, 0.5), depth: d * 0.6, filled: false)
            ellipse(x, 0.13, width: 0.035, depth: 0.035, filled: false)
        }
    }

    private mutating func appliance(_ shape: Shape) {
        stroke(0, 1 - 0.05 / d, 1, 1 - 0.05 / d)
        switch shape {
        case .washer: ellipse(0.5, 0.48, width: min(w, d) * 0.6, depth: min(w, d) * 0.6, filled: false)
        case .fridge:
            stroke(0, 0, 1, 1 - 0.05 / d)
            stroke(0, 1 - 0.05 / d, 1, 0)
        default: break
        }
    }

    private mutating func lamp(_ lamp: Shape.Lamp) {
        switch lamp {
        case .bar, .spots, .wall, .panel, .upDown, .overPicture, .strip: box(0...1, 0...1)
        default:
            ellipse(width: w, depth: d)
            stroke(0.5, 0.2, 0.5, 0.8)
            stroke(0.2, 0.5, 0.8, 0.5)
        }
    }
}

extension FloorPlan {
    /// From the floor up, so what stands on top is drawn last.
    static func order(_ items: [PlacedItem]) -> [PlacedItem] {
        items.sorted { a, b in
            func level(_ item: PlacedItem) -> (Int, Double) {
                (
                    item.catalogItem?.isRug == true ? 0 : item.mount == .ceiling ? 2 : 1,
                    item.heights.upperBound
                )
            }
            return level(a) < level(b)
        }
    }
}
