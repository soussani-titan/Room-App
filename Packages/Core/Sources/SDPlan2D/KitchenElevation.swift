import Foundation
import SDCore

/// A row of a kitchen seen from the front, with the sizes of its cabinets.
///
/// x runs from the left end of the row and y down the page, with the floor at zero.
public struct KitchenElevation: Sendable {
    public struct Options: Sendable, Equatable {
        /// Points per metre.
        public var scale: Double
        public var units: UnitSystem
        public var selected: Position?

        public init(scale: Double, units: UnitSystem = .metric, selected: Position? = nil) {
            self.scale = scale
            self.units = units
            self.selected = selected
        }
    }

    /// Which unit of a row.
    public struct Position: Sendable, Equatable, Hashable {
        public var isUpper: Bool
        public var index: Int
        public init(isUpper: Bool, index: Int) {
            self.isUpper = isUpper
            self.index = index
        }
    }

    public struct Box: Sendable, Equatable {
        public let position: Position
        public let unit: Kitchen.Unit
        public let x: ClosedRange<Double>
        public let heights: ClosedRange<Double>
    }

    /// Points around the row that sizes need: top-left and bottom-right.
    public static let margins: (PlanPoint, PlanPoint) = ([44, 62], [16, 84])

    /// Width and height in metres, without the margins.
    public static func size(_ run: Kitchen.Run, _ style: Kitchen.Style) -> PlanPoint {
        [(boxes(run, style).map(\.x.upperBound).max() ?? 1), style.tallHeight]
    }

    /// Everything in the row that isn't a gap, from left to right.
    public static func boxes(_ run: Kitchen.Run, _ style: Kitchen.Style) -> [Box] {
        let left = run.upper.isEmpty ? run.start : min(run.start, run.upperStart)
        let caseTop = style.counterHeight - style.worktopThickness
        func row(_ units: [Kitchen.Unit], _ start: Double, _ isUpper: Bool) -> [Box] {
            var place = start - left
            return units.enumerated().map { index, unit in
                defer { place += unit.width }
                let heights: ClosedRange<Double> =
                    switch unit.kind {
                    case .hood: style.counterHeight + 0.65...style.tallHeight
                    case _ where isUpper: style.wallBottom...style.tallHeight
                    case _ where unit.kind.isTall: 0...style.tallHeight
                    case .filler where isTallFiller(index, units): 0...style.tallHeight
                    default: 0...caseTop
                    }
                return Box(
                    position: .init(isUpper: isUpper, index: index), unit: unit,
                    x: place...place + unit.width, heights: heights)
            }
        }
        return (row(run.lower, run.start, false) + row(run.upper, run.upperStart, true)).filter {
            $0.unit.kind != .gap
        }
    }

    private static func isTallFiller(_ index: Int, _ units: [Kitchen.Unit]) -> Bool {
        let others = [index - 1, index + 1].filter(units.indices.contains).map { units[$0].kind }
        return others.contains(where: \.isTall) && !others.contains(where: \.hasWorktop)
    }

    /// The unit at a point of the drawing.
    public static func position(at point: PlanPoint, _ run: Kitchen.Run, _ style: Kitchen.Style) -> Position?
    {
        boxes(run, style).filter { $0.x.contains(point.x) && $0.heights.contains(-point.y) }.min {
            $0.unit.width < $1.unit.width
        }?.position
    }

    public static func drawing(_ run: Kitchen.Run, _ style: Kitchen.Style, _ options: Options) -> Drawing {
        var elevation = KitchenElevation(run, style, options)
        elevation.draw()
        return elevation.drawing
    }

    private let style: Kitchen.Style
    private let options: Options
    private let boxes: [Box]
    private var drawing = Drawing()

    private init(_ run: Kitchen.Run, _ style: Kitchen.Style, _ options: Options) {
        self.style = style
        self.options = options
        boxes = Self.boxes(run, style)
    }

    private var sizing: Drawing.Sizing { .init(scale: options.scale, units: options.units, isExact: true) }

    private mutating func box(
        _ x: ClosedRange<Double>, _ heights: ClosedRange<Double>, _ fill: Drawing.Ink?, _ width: Double = 1,
        layer: Drawing.Layer = .furniture, ink: Drawing.Ink = .furnitureLine
    ) {
        drawing.add(
            layer,
            .polygon(
                [
                    [x.lowerBound, -heights.upperBound], [x.upperBound, -heights.upperBound],
                    [x.upperBound, -heights.lowerBound], [x.lowerBound, -heights.lowerBound],
                ], fill: fill, stroke: .init(ink, width)))
    }

    private mutating func line(_ a: PlanPoint, _ b: PlanPoint) {
        drawing.add(.furniture, .line(a, b, .init(.furnitureLine, 0.75)))
    }

    // MARK: Drawing

    private mutating func draw() {
        guard let right = boxes.map(\.x.upperBound).max() else { return }
        let point = 1 / options.scale
        drawing.add(.walls, .line([-10 * point, 0], [right + 10 * point, 0], .init(.wall, 3)))
        for box in boxes { draw(box) }
        for top in joined(
            boxes.filter { $0.heights.upperBound < style.counterHeight && !$0.position.isUpper })
        {
            box(top, style.counterHeight - style.worktopThickness...style.counterHeight, .wall, 0.5)
        }
        if let selected = boxes.first(where: { $0.position == options.selected }) {
            box(selected.x, selected.heights, nil, 3, layer: .marks, ink: .selection)
        }
        drawSizes(right)
    }

    /// Ranges without breaks.
    private func joined(_ boxes: [Box]) -> [ClosedRange<Double>] {
        boxes.reduce(into: []) { ranges, box in
            if let last = ranges.last, abs(last.upperBound - box.x.lowerBound) < 1e-6 {
                ranges[ranges.count - 1] = last.lowerBound...box.x.upperBound
            } else {
                ranges.append(box.x)
            }
        }
    }

    private mutating func draw(_ unit: Box) {
        let (x, kind) = (unit.x, unit.unit.kind)
        let (left, right) = (x.lowerBound, x.upperBound)
        let middle = (left + right) / 2
        let top = unit.heights.upperBound
        func isPlinthed() -> Bool {
            switch kind {
            case .washer, .dishwasher(isBuiltIn: false), .fridge(isBuiltIn: false): false
            default: !unit.position.isUpper
            }
        }
        let low = unit.heights.lowerBound + (isPlinthed() ? style.plinth : 0)
        if isPlinthed() { box(x, 0...style.plinth, .furniture, 0.75) }
        if kind != .hood { box(x, low...top, .furniture) }
        /// Lines meet where the hinges are not, the way makers draw doors.
        func door(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>, opensRight: Bool) {
            let hinge = opensRight ? x.upperBound : x.lowerBound
            let handle = opensRight ? x.lowerBound : x.upperBound
            line([handle, -y.upperBound], [hinge, -(y.lowerBound + y.upperBound) / 2])
            line([handle, -y.lowerBound], [hinge, -(y.lowerBound + y.upperBound) / 2])
        }
        func doors(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) {
            guard x.upperBound - x.lowerBound > 0.62 else { return door(x, y, opensRight: false) }
            let middle = (x.lowerBound + x.upperBound) / 2
            line([middle, -y.lowerBound], [middle, -y.upperBound])
            door(x.lowerBound...middle, y, opensRight: false)
            door(middle...x.upperBound, y, opensRight: true)
        }
        func drawers(_ shares: [Double], from top: Double, to low: Double) {
            var y = top
            for share in shares.dropLast() {
                y -= share / shares.reduce(0, +) * (top - low)
                line([left, -y], [right, -y])
            }
        }
        func appliance(_ y: ClosedRange<Double>) {
            box(x, y, .furniture)
            let inset = min(0.07, (y.upperBound - y.lowerBound) / 5)
            box(
                left + inset...right - inset, y.lowerBound + inset...y.upperBound - inset * 2, .opening, 0.75)
        }
        switch kind {
        case .doors, .sink, .wallDoors: doors(x, low...top)
        case .corner(let hidden, let atStart):
            let edge = atStart ? left + hidden : right - hidden
            line([edge, -low], [edge, -top])
            doors(atStart ? edge...right : left...edge, low...top)
        case .drawers, .hob(hasOven: false): drawers([0.5, 1, 1], from: top, to: low)
        case .hob(hasOven: true): appliance(top - 0.595...top)
        case .open, .wallOpen: line([left, -(low + top) / 2], [right, -(low + top) / 2])
        case .wallGlass: box(left + 0.05...right - 0.05, low + 0.05...top - 0.05, .opening, 0.75)
        case .dishwasher(let isBuiltIn):
            if !isBuiltIn { line([left, -(top - 0.12)], [right, -(top - 0.12)]) }
            mark("Dishwasher", at: [middle, -(low + top) / 2], x, top - low)
        case .washer:
            let r = min(0.17, (right - left) * 0.3)
            let ring = (0..<24).map { step -> PlanPoint in
                let angle = Double(step) * .pi / 12
                return [middle + cos(angle) * r, -0.42 + sin(angle) * r]
            }
            drawing.add(.furniture, .polygon(ring, fill: .opening, stroke: .init(.furnitureLine, 0.75)))
        case .pantry, .fridge:
            let split = low + (top - low) * 0.37
            line([left, -split], [right, -split])
            if case .fridge = kind {
                mark("Fridge", at: [middle, -(split + top) / 2], x, top - split)
            } else {
                doors(x, split...top)
                doors(x, low...split)
            }
        case .ovenTower:
            drawers([1, 1], from: low + 0.64, to: low)
            line([left, -(low + 0.64)], [right, -(low + 0.64)])
            appliance(low + 0.64...low + 1.235)
            appliance(low + 1.235...low + 1.69)
        case .hood:
            let skirt = low + 0.05
            box(x, low...skirt, .furniture)
            box(middle - 0.13...middle + 0.13, skirt...top, .furniture)
        case .filler, .gap: break
        }
        if kind == .sink { mark("Sink", at: [middle, -(top + 0.22)], x, 0.4) }
        if case .hob = kind { mark("Hob", at: [middle, -(top + 0.22)], x, 0.4) }
    }

    /// A name inside a space: turned when that is narrow, left out when it still doesn't fit.
    private mutating func mark(
        _ text: String, at point: PlanPoint, _ x: ClosedRange<Double>, _ height: Double
    ) {
        let needed = (FloorPlan.width(of: text, size: 11) + 4) / options.scale
        let isUpright = needed > x.upperBound - x.lowerBound
        if isUpright && needed > height { return }
        drawing.add(
            .labels,
            .text(.init(text, at: point, size: 11, angle: isUpright ? -.pi / 2 : 0, ink: .secondary)))
    }

    private mutating func drawSizes(_ right: Double) {
        let point = 1 / options.scale
        func stops(_ boxes: [Box]) -> [Double] {
            boxes.flatMap { [$0.x.lowerBound, $0.x.upperBound] }.sorted().reduce(into: []) { stops, stop in
                if let last = stops.last, stop - last < 0.005 { return }
                stops.append(stop)
            }
        }
        let lower = stops(boxes.filter { !$0.position.isUpper })
        let depth = drawing.addChain(lower, row: 20 * point, sizing)
        if let first = lower.first, let last = lower.last {
            let row = (20 + max(depth, 10) + 14) * point
            drawing.addLine([first, row], [last, row], tick: [0, 4], .estimate, sizing)
            drawing.addLength(
                last - first, at: [(first + last) / 2, row], space: last - first, isBold: true, sizing)
        }
        let upper = stops(boxes.filter { $0.position.isUpper })
        if upper.count > 1 {
            _ = drawing.addChain(upper, row: -style.tallHeight - 20 * point, turnsUp: true, sizing)
        }
        let x = -24 * point
        let heights =
            [0, style.counterHeight] + (upper.isEmpty ? [] : [style.wallBottom])
            + (upper.isEmpty && !boxes.contains { $0.unit.kind.isTall } ? [] : [style.tallHeight])
        for (low, high) in zip(heights, heights.dropFirst()) {
            drawing.addLine([x, -low], [x, -high], tick: [4, 0], .estimate, sizing)
            drawing.addLength(
                high - low, at: [x, -(low + high) / 2], space: high - low, isVertical: true, sizing)
        }
    }
}
