import Foundation
import SDCatalog
import SDCore

/// Sockets, switches, pipes and light points as installers draw them.
///
/// The real things are too small for a plan, so their symbols have a size of their own and stand in
/// front of the wall. Those above each other on the wall are in a row away from it, the lowest first.
public struct ConnectionPlan: Sendable {
    public struct Symbol: Sendable, Equatable {
        public let item: PlacedItem
        public let center: PlanPoint
        /// Where it comes out of the wall. Nil for what is on the floor or the ceiling.
        public let root: PlanPoint?
        /// Away from the wall.
        let front: PlanPoint
        let along: PlanPoint
    }

    public let symbols: [Symbol]
    /// Of the symbols, in metres.
    public let radius: Double
    private let scale: Double

    /// - Parameter scale: points per metre.
    public init(_ items: [PlacedItem], scale: Double) {
        self.scale = scale
        let radius = min(max(7 / scale, 0.05), 0.16)
        self.radius = radius
        var symbols: [Symbol] = []
        func isFree(_ point: PlanPoint) -> Bool {
            symbols.allSatisfy { ($0.center - point).length > radius * 2.05 }
        }
        let own = items.filter { $0.isConnection && !$0.isHidden }
        for item in own where item.mount != .wall {
            symbols.append(
                .init(item: item, center: item.position, root: nil, front: item.front, along: item.along))
        }
        for item in own.filter({ $0.mount == .wall }).sorted(by: { $0.elevation < $1.elevation }) {
            let root = item.position - item.front * (item.size.z / 2)
            let centers = (0..<6).map { (place: Int) -> PlanPoint in
                let away: Double = radius * (1.5 + 2.2 * Double(place))
                return root + item.front * away
            }
            symbols.append(
                .init(
                    item: item, center: centers.first(where: isFree) ?? centers[0], root: root,
                    front: item.front, along: item.along))
        }
        self.symbols = symbols
    }

    /// The symbol under a finger.
    public func item(at point: PlanPoint, reach: Double) -> PlacedItem? {
        symbols.filter {
            ($0.center - point).length < max(radius, reach) && $0.item.connection != .floorHeating
        }
        .min { ($0.center - point).length < ($1.center - point).length }?.item
    }

    /// - Parameter numbers: written next to the symbols.
    public func drawing(numbers: [PlacedItem.ID: Int] = [:]) -> Drawing {
        var drawing = Drawing()
        for symbol in symbols {
            for shape in shapes(symbol) { drawing.add(.connections, shape) }
            guard let number = numbers[symbol.item.id] else { continue }
            let away = symbol.root == nil ? PlanPoint(x: 1, y: 0) : symbol.along
            drawing.add(
                .connections,
                .text(
                    .init(
                        "\(number)", at: symbol.center + away * radius,
                        offset: away * (number > 9 ? 7 : 5), size: 7.5, ink: .label, isBold: true)))
        }
        return drawing
    }

    /// One symbol for a legend, in a drawing of its own around zero.
    public static func sample(of item: CatalogItem, scale: Double) -> Drawing {
        var placed = item.placed(on: UUID(), at: .zero)
        if item.connection == .floorHeating { placed.size = [0.3, 0.01, 0.2] }
        let plan = ConnectionPlan([placed], scale: scale)
        guard let symbol = plan.symbols.first else { return Drawing() }
        var drawing = Drawing()
        drawing.add(plan.drawing(), at: -symbol.center, scale: 1)
        return drawing
    }

    // MARK: Shapes

    private func shapes(_ symbol: Symbol) -> [Drawing.Shape] {
        guard let kind = symbol.item.connection else { return [] }
        let ink = Drawing.Ink.connection(kind.trade)
        let line = Drawing.Stroke(ink, 1.1)
        let (r, count) = (radius, symbol.item.catalogItem?.gangs ?? 1)
        /// By shares of the radius, with the wall behind.
        func at(_ x: Double, _ y: Double) -> PlanPoint {
            symbol.center + symbol.along * (x * r) + symbol.front * (y * r)
        }
        func stroke(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Drawing.Shape {
            .line(at(x0, y0), at(x1, y1), line)
        }
        func circle(_ size: Double, fill: Drawing.Ink?) -> Drawing.Shape {
            .polygon(
                (0..<24).map { step in
                    let angle = Double(step) / 24 * 2 * .pi
                    return at(cos(angle) * size, sin(angle) * size)
                }, fill: fill, stroke: line)
        }
        func box(_ x: Double, _ y: Double, fill: Drawing.Ink?) -> Drawing.Shape {
            .polygon([at(-x, -y), at(x, -y), at(x, y), at(-x, y)], fill: fill, stroke: line)
        }
        let cup = (0...12).map { step -> PlanPoint in
            let angle = Double.pi + Double(step) / 12 * .pi
            return at(cos(angle), sin(angle) + 0.6)
        }

        var shapes: [Drawing.Shape] = []
        if let root = symbol.root {
            shapes.append(.line(root, at(0, kind == .lightSwitch ? -0.9 : -0.6), line))
        }
        switch kind {
        case .socket, .floorSocket:
            if kind == .floorSocket { shapes.append(box(1.1, 1.1, fill: .opening)) }
            shapes += zip(cup, cup.dropFirst()).map { .line($0, $1, line) }
            shapes.append(stroke(-0.9, -0.4, 0.9, -0.4))
            // One for each place to plug in.
            for index in 0..<count where count > 1 {
                let x = (Double(index) - Double(count - 1) / 2) * 0.45
                shapes.append(stroke(x, 0, x, 0.7))
            }
        case .lightSwitch:
            shapes.append(
                .polygon(
                    (0..<12).map { step in
                        let angle = Double(step) / 12 * 2 * .pi
                        return at(cos(angle) * 0.35, sin(angle) * 0.35 - 0.6)
                    }, fill: ink, stroke: line))
            shapes.append(stroke(0.1, -0.5, 1, 0.8))
            for index in 0..<count {
                let (x, y) = (1 - Double(index) * 0.22, 0.8 - Double(index) * 0.32)
                shapes.append(stroke(x, y, x - 0.5, y + 0.35))
            }
        case .ceilingLight, .wallLight:
            let edge = 0.5.squareRoot()
            shapes.append(circle(1, fill: .opening))
            shapes += [stroke(-edge, -edge, edge, edge), stroke(-edge, edge, edge, -edge)]
        case .panel:
            shapes.append(box(1.5, 0.7, fill: .opening))
            shapes.append(.polygon([at(-1.5, -0.7), at(1.5, 0.7), at(-1.5, 0.7)], fill: ink, stroke: line))
        case .drain: shapes += [circle(1, fill: .opening), circle(0.45, fill: ink)]
        case .floorDrain: shapes += [box(1, 1, fill: .opening), circle(0.6, fill: ink)]
        case .floorHeating: shapes = heating(symbol.item, line)
        default:
            shapes.append(circle(1, fill: .opening))
            // Too small to read otherwise. The colour still says what kind it is.
            if let letters = kind.letters, r * scale > 4.5 {
                let size = r * scale * (letters.count > 1 ? 0.95 : 1.25)
                shapes.append(.text(.init(letters, at: symbol.center, size: size, ink: ink, isBold: true)))
            }
        }
        return shapes
    }

    /// The pipe as it runs under the floor, back and forth.
    private func heating(_ item: PlacedItem, _ line: Drawing.Stroke) -> [Drawing.Shape] {
        let (w, d) = (item.size.x, item.size.z)
        func at(_ x: Double, _ y: Double) -> PlanPoint { item.position + item.along * x + item.front * y }
        let thin = Drawing.Stroke(line.ink, 0.6)
        var shapes: [Drawing.Shape] = [
            .polygon(item.footprint, fill: nil, stroke: .init(line.ink, 0.8, dash: [5, 3]))
        ]
        let gap = max(0.2, 8 / scale)
        let rows = max(Int(d / gap) - 1, 1)
        let edge = min(0.1, w / 6)
        for row in 0..<rows {
            let y = (Double(row) - Double(rows - 1) / 2) * gap
            shapes.append(.line(at(-w / 2 + edge, y), at(w / 2 - edge, y), thin))
            guard row + 1 < rows else { continue }
            let x = row.isMultiple(of: 2) ? w / 2 - edge : -w / 2 + edge
            shapes.append(.line(at(x, y), at(x, y + gap), thin))
        }
        return shapes
    }
}
