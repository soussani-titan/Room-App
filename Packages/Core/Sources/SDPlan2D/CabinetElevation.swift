import SDCore

/// A cabinet seen from the front, with its compartments and their sizes.
///
/// x runs from its left side and y down the page, with the floor at zero.
public struct CabinetElevation: Sendable {
    public struct Options: Sendable, Equatable {
        /// Points per metre.
        public var scale: Double
        public var units: UnitSystem
        public var selected: Cabinet.Cell?
        /// Draws doors that cover everything, instead of what is behind them.
        public var isClosed: Bool

        public init(
            scale: Double, units: UnitSystem = .metric, selected: Cabinet.Cell? = nil, isClosed: Bool = false
        ) {
            self.scale = scale
            self.units = units
            self.selected = selected
            self.isClosed = isClosed
        }
    }

    public struct Box: Sendable, Equatable {
        public let cell: Cabinet.Cell
        public let fill: Cabinet.Fill
        public let x: ClosedRange<Double>
        /// Above the floor.
        public let heights: ClosedRange<Double>
    }

    /// Points around the cabinet that sizes need: top-left and bottom-right.
    public static let margins: (PlanPoint, PlanPoint) = ([44, 12], [16, 60])

    /// Every compartment of a cabinet with the given width and height.
    public static func boxes(_ cabinet: Cabinet, width: Double, height: Double) -> [Box] {
        let base = cabinet.standHeight(height)
        let top = height - (cabinet.hasTop ? Cabinet.topThickness : 0)
        let total = cabinet.columns.reduce(0) { $0 + $1.width }
        var boxes: [Box] = []
        var left = 0.0
        for (index, column) in cabinet.columns.enumerated() {
            let right = left + column.width / max(total, 1e-9) * width
            let share = column.rows.reduce(0) { $0 + $1.height }
            var above = top
            for (row, cell) in column.rows.enumerated() {
                let below = max(above - cell.height / max(share, 1e-9) * (top - base), base)
                boxes.append(
                    .init(
                        cell: .init(column: index, row: row), fill: cell.fill, x: left...right,
                        heights: (cell.fill == .space ? 0 : below)...max(above, below)))
                above = below
            }
            left = right
        }
        return boxes
    }

    public static func drawing(
        _ cabinet: Cabinet, width: Double, height: Double, _ options: Options
    ) -> Drawing {
        var view = CabinetElevation(
            cabinet: cabinet, width: width, height: height, options: options,
            boxes: boxes(cabinet, width: width, height: height))
        view.draw()
        return view.drawing
    }

    private let cabinet: Cabinet
    private let width: Double
    private let height: Double
    private let options: Options
    private let boxes: [Box]
    private var drawing = Drawing()

    private init(cabinet: Cabinet, width: Double, height: Double, options: Options, boxes: [Box]) {
        self.cabinet = cabinet
        self.width = width
        self.height = height
        self.options = options
        self.boxes = boxes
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

    private mutating func line(_ a: PlanPoint, _ b: PlanPoint, _ width: Double = 0.75) {
        drawing.add(.furniture, .line(a, b, .init(.furnitureLine, width)))
    }

    // MARK: Drawing

    private mutating func draw() {
        let point = 1 / options.scale
        drawing.add(.walls, .line([-10 * point, 0], [width + 10 * point, 0], .init(.wall, 3)))
        drawStand()
        for box in boxes where box.fill != .space { self.box(box.x, box.heights, .furniture) }
        if options.isClosed, cabinet.doors != nil {
            drawDoors()
        } else {
            for box in boxes { draw(box) }
        }
        if cabinet.columns.contains(where: \.hasSpace) {
            // Sides that go down to the floor.
            for x in [0, width] { line([x, 0], [x, -height], 1.5) }
        }
        if cabinet.hasTop { box(0...width, height - Cabinet.topThickness...height, .wall, 0.5) }
        if let selected = boxes.first(where: { $0.cell == options.selected }) {
            box(selected.x, selected.heights, nil, 3, layer: .marks, ink: .selection)
        }
        drawSizes()
    }

    private mutating func drawStand() {
        let base = cabinet.standHeight(height)
        guard base > 0 else { return }
        for (index, column) in cabinet.columns.enumerated() where !column.hasSpace {
            guard let box = boxes.first(where: { $0.cell.column == index }) else { continue }
            if cabinet.base == .plinth {
                self.box(box.x, 0...base, .furniture, 0.75)
            } else if index == 0 || index == cabinet.columns.count - 1 {
                let x = index == 0 ? box.x.lowerBound + 0.05 : box.x.upperBound - 0.05
                line([x, 0], [x, -base], 2)
            }
        }
    }

    private mutating func draw(_ box: Box) {
        let (left, right) = (box.x.lowerBound, box.x.upperBound)
        let (low, high) = (box.heights.lowerBound, box.heights.upperBound)
        switch box.fill {
        case .open, .panel, .space: break
        case .door: doors(box.x, box.heights)
        case .glassDoor:
            let rim = min(0.045, (right - left) / 5, (high - low) / 5)
            self.box(left + rim...right - rim, low + rim...high - rim, .opening, 0.75)
            doors(box.x, box.heights)
        case .drawer:
            let half = min(0.07, (right - left) / 5)
            let grip = high - min(0.05, (high - low) / 3)
            line([(left + right) / 2 - half, -grip], [(left + right) / 2 + half, -grip], 1.5)
        case .rail:
            let y = high - min(0.07, (high - low) / 3)
            line([left, -y], [right, -y], 2)
        }
        let text = sizing.text(high - low)
        let space = (right - left) * options.scale
        let isDrawer = box.fill == .drawer
        guard (high - low) * options.scale > (isDrawer ? 24 : 15),
            FloorPlan.width(of: text, size: 10) + 8 < space,
            !(options.isClosed && cabinet.doors != nil)
        else { return }
        drawing.add(
            .dimensions,
            .text(
                .init(
                    text, at: [(left + right) / 2, -(low + high) / 2 + (isDrawer ? 3 / options.scale : 0)],
                    size: 10, ink: .secondary)))
    }

    /// Lines meet where the hinges are, the way makers draw doors.
    private mutating func doors(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) {
        func door(_ x: ClosedRange<Double>, hingesRight: Bool) -> [(PlanPoint, PlanPoint)] {
            let hinge = hingesRight ? x.upperBound : x.lowerBound
            let handle = hingesRight ? x.lowerBound : x.upperBound
            let middle = -(y.lowerBound + y.upperBound) / 2
            return [
                ([handle, -y.upperBound], [hinge, middle]), ([handle, -y.lowerBound], [hinge, middle]),
            ]
        }
        let middle = (x.lowerBound + x.upperBound) / 2
        var lines: [(PlanPoint, PlanPoint)]
        if Cabinet.leaves(x.upperBound - x.lowerBound) == 2 {
            lines = door(x.lowerBound...middle, hingesRight: false)
            lines += door(middle...x.upperBound, hingesRight: true)
            lines.append(([middle, -y.lowerBound], [middle, -y.upperBound]))
        } else {
            lines = door(x, hingesRight: false)
        }
        for (a, b) in lines { line(a, b) }
    }

    private mutating func drawDoors() {
        let base = cabinet.standHeight(height)
        let top = height - (cabinet.hasTop ? Cabinet.topThickness : 0)
        switch cabinet.doors {
        case nil: break
        case .hinged:
            for box in boxes where box.cell.row == 0 {
                self.box(box.x, base...top, .furniture)
                doors(box.x, base...top)
            }
        case .sliding:
            let count = Cabinet.slidingDoors(width)
            let leaf = width / Double(count)
            for index in 0..<count {
                let x = Double(index) * leaf
                box(x...x + leaf, base...top, .furniture)
                // An arrow in the way it slides.
                let (from, to) = index == count - 1 ? (0.7, 0.3) : (0.3, 0.7)
                let y = -(base + top) / 2
                let (a, b) = (x + leaf * from, x + leaf * to)
                let head = (a - b) * 0.2
                line([a, y], [b, y], 1)
                for side in [-1.0, 1.0] { line([b, y], [b + head, y + side * abs(head) * 0.6], 1) }
            }
        }
    }

    private mutating func drawSizes() {
        let point = 1 / options.scale
        var widths = boxes.filter { $0.cell.row == 0 }.map(\.x)
        if options.isClosed, cabinet.doors == .sliding {
            let count = Cabinet.slidingDoors(width)
            let leaf = width / Double(count)
            widths = (0..<count).map { Double($0) * leaf...Double($0 + 1) * leaf }
        }
        guard let first = widths.first else { return }
        var depth = 0.0
        if widths.count > 1 {
            depth = drawing.addChain([first.lowerBound] + widths.map(\.upperBound), row: 18 * point, sizing)
        }
        let row = (widths.count > 1 ? 18 + max(depth, 8) + 14 : 18) * point
        drawing.addLine([0, row], [width, row], tick: [0, 4], .estimate, sizing)
        drawing.addLength(width, at: [width / 2, row], space: width, isBold: true, sizing)
        let side = -22 * point
        drawing.addLine([side, 0], [side, -height], tick: [4, 0], .estimate, sizing)
        drawing.addLength(
            height, at: [side, -height / 2], space: height, isVertical: true, isBold: true, sizing)
    }
}
