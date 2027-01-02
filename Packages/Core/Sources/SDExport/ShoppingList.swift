import Foundation
import SDCatalog
import SDCore
import SDDesign

/// Everything to buy for a home: furniture, kitchens, doors, paint by the litre and tiles by the box.
public struct ShoppingList: Sendable, Equatable {
    public enum Group: Int, Sendable, CaseIterable {
        case furniture, kitchens, finishes, openings, connections

        public var name: String {
            switch self {
            case .furniture: "Furniture"
            case .kitchens: "Kitchens"
            case .finishes: "Paint, Tiles and Flooring"
            case .openings: "Doors and Windows"
            case .connections: "Sockets and Pipes"
            }
        }
    }

    /// What is counted or measured.
    public enum Unit: Sendable, Equatable { case piece, squareMetre, litre, metre }

    /// How much of it goes into one room.
    public struct Share: Sendable, Equatable {
        public let room: String
        public let amount: Double
    }

    public struct Line: Sendable, Equatable, Identifiable {
        /// Stays the same as long as the thing does, so that its price is found again.
        public let id: String
        public let group: Group
        public let name: String
        /// Of furniture, doors and tiles, in metres.
        public var size: SIMD3<Double>?
        public let unit: Unit
        /// With offcuts and all coats.
        public var amount: Double
        /// Of tiles and boards, with offcuts.
        public var pieces: Int?
        public var shares: [Share]
        public var note: Shopping.Note

        public var isThere: Bool { note.isThere == true }
        /// Whole packs. Nil when it is sold by the piece, metre or litre.
        public var packs: Int? {
            guard let pack = note.pack, pack > 0 else { return nil }
            return max(Int((amount / pack - 1e-6).rounded(.up)), 1)
        }
        public var cost: Double? { note.price.map { $0 * (packs.map(Double.init) ?? amount) } }
    }

    public let lines: [Line]
    public let currency: String
    private let rooms: [String]

    public init(_ project: Project) {
        let shopping = project.shopping ?? Shopping()
        currency = shopping.currency ?? Locale.current.currency?.identifier ?? "EUR"
        var collector = Collector(project, shopping)
        collector.collect()
        lines = collector.lines.sorted {
            ($0.group.rawValue, $0.name, $0.id) < ($1.group.rawValue, $1.name, $1.id)
        }
        rooms = project.building.floors.flatMap(\.rooms).map(\.name)
    }

    public func lines(_ group: Group) -> [Line] { lines.filter { $0.group == group } }

    public var total: Double { lines.reduce(0) { $0 + ($1.cost ?? 0) } }
    /// Without what is there already.
    public var toPay: Double { lines.filter { !$0.isThere }.reduce(0) { $0 + ($1.cost ?? 0) } }
    /// Things to buy that nobody has given a price.
    public var withoutPrice: Int { lines.count { !$0.isThere && $0.note.price == nil } }

    /// What each room costs. Packs that several rooms share are split by what each one needs.
    public var byRoom: [(room: String, cost: Double)] {
        var costs: [String: Double] = [:]
        for line in lines {
            let all = line.shares.reduce(0) { $0 + $1.amount }
            guard let cost = line.cost, all > 0 else { continue }
            for share in line.shares { costs[share.room, default: 0] += cost * share.amount / all }
        }
        var seen: Set<String> = []
        let order = (rooms + costs.keys.sorted()).filter { seen.insert($0).inserted }
        return order.compactMap { room in costs[room].map { (room, $0) } }
    }
}

// MARK: - Collecting

extension ShoppingList {
    /// Skirting boards are cut at every corner.
    private static let skirtingWaste = 0.1

    private struct Collector {
        let project: Project
        let shopping: Shopping
        var lines: [Line] = []

        init(_ project: Project, _ shopping: Shopping) {
            self.project = project
            self.shopping = shopping
        }

        mutating func collect() {
            for floor in project.building.floors {
                furniture(on: floor)
                openings(on: floor)
                for room in floor.rooms { finishes(of: room, in: floor) }
            }
        }

        private mutating func add(
            _ key: String, _ group: Group, _ name: String, size: SIMD3<Double>? = nil, _ unit: Unit = .piece,
            _ amount: Double = 1, pieces: Int? = nil, in room: String
        ) {
            guard let index = lines.firstIndex(where: { $0.id == key }) else {
                lines.append(
                    Line(
                        id: key, group: group, name: name, size: size, unit: unit, amount: amount,
                        pieces: pieces, shares: [.init(room: room, amount: amount)],
                        note: shopping.notes[key] ?? .init()))
                return
            }
            lines[index].amount += amount
            if let pieces { lines[index].pieces = (lines[index].pieces ?? 0) + pieces }
            if let share = lines[index].shares.firstIndex(where: { $0.room == room }) {
                let sum = lines[index].shares[share].amount + amount
                lines[index].shares[share] = .init(room: room, amount: sum)
            } else {
                lines[index].shares.append(.init(room: room, amount: amount))
            }
        }

        private static func millimetres(_ values: Double...) -> String {
            values.map { "\(Int(($0 * 1000).rounded()))" }.joined(separator: "x")
        }

        private mutating func furniture(on floor: Floor) {
            let kitchens = Dictionary(
                project.kitchens.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var built: Set<Kitchen.ID> = []
            for item in project.items where item.floor == floor.id && !item.isHidden {
                let room = floor.room(at: item.position)?.name ?? "Elsewhere"
                let category = item.catalogItem?.category
                if let id = item.group, kitchens[id] != nil, category == .kitchen {
                    // Kitchens have one price, from one maker.
                    guard built.insert(id).inserted else { continue }
                    add("kitchen \(id)", .kitchens, "Fitted Kitchen, \(room)", in: room)
                } else if item.isConnection {
                    // Heating pipes are laid by the square metre.
                    if item.connection == .floorHeating {
                        add(
                            "point \(item.catalogID)", .connections, item.name, .squareMetre,
                            item.size.x * item.size.z, in: room)
                    } else {
                        add("point \(item.catalogID)", .connections, item.name, in: room)
                    }
                } else {
                    let size = Self.millimetres(item.size.x, item.size.z, item.size.y)
                    add("item \(item.catalogID) \(size)", .furniture, item.name, size: item.size, in: room)
                }
            }
        }

        private mutating func openings(on floor: Floor) {
            for wall in floor.walls {
                let room = Wall.Side.allCases.lazy.compactMap { side in
                    floor.rooms.first { $0.boundary.contains(.init(wall: wall.id, side: side)) }?.name
                }.first
                for opening in wall.openings where opening.kind != .passage {
                    let size = Self.millimetres(opening.width, opening.height)
                    let look = Schedules.look(of: opening)
                    let kind = opening.kind == .door ? "Door" : "Window"
                    add(
                        "\(kind) \(size) \(look)", .openings, "\(kind), \(look)",
                        size: [opening.width, opening.height, 0], in: room ?? "Elsewhere")
                }
            }
        }

        private mutating func finishes(of room: Room, in floor: Floor) {
            for amount in Schedules.coverings(of: room, in: floor, project.surfaces(of: room.id)) {
                let covering = amount.covering
                let name = Coverings.name(of: covering)
                let key = "\(covering.kind.rawValue) \(name)"
                guard covering.kind != .paint else {
                    let litres = amount.area * Double(max(shopping.coats, 1)) / max(shopping.coverage, 1)
                    add(key, .finishes, name, .litre, litres, in: room.name)
                    continue
                }
                let area = amount.area * (1 + covering.waste)
                var count: Int?
                var size: SIMD3<Double>?
                if let pieces = covering.pieces, covering.kind == .tiles || covering.kind == .wood {
                    count = Int((area / (pieces.length * pieces.width)).rounded(.up))
                    size = [pieces.length, pieces.width, 0]
                }
                let format = size.map { " " + Self.millimetres($0.x, $0.y) } ?? ""
                add(
                    key + format, .finishes, name, size: size, .squareMetre, area, pieces: count,
                    in: room.name)
            }
            let skirting = Self.skirting(of: room, in: floor, project.surfaces(of: room.id))
            if skirting > 0 { add("skirting", .finishes, "Skirting Boards", .metre, skirting, in: room.name) }
        }

        /// Along the walls of rooms with a floor, but not behind tiles in the bathroom.
        private static func skirting(of room: Room, in floor: Floor, _ surfaces: RoomSurfaces) -> Double {
            guard surfaces.floor != nil, !room.type.isOutdoor, room.type != .bathroom, room.type != .toilet
            else { return 0 }
            let sides = floor.sides(of: room, .finished)
            let length = sides.reduce(0) { sum, side in
                let walls = side.edges.compactMap { floor.wall($0.wall) }
                guard walls.contains(where: { $0.kind == .solid }) else { return sum }
                let gaps = walls.flatMap(\.openings).filter { $0.kind != .window || $0.sill < 0.05 }
                return sum + max(side.length - gaps.reduce(0) { $0 + $1.width }, 0)
            }
            return length * (1 + skirtingWaste)
        }
    }
}

// MARK: - As tables

extension Schedules {
    /// What to buy, with prices where there are some.
    public static func shopping(_ project: Project, _ units: UnitSystem) -> Table {
        let list = ShoppingList(project)
        let money = list.currency
        var table = Table(
            title: "Shopping List", sectionKind: "Group",
            columns: [
                .init("Item", width: 3.5), .init("Amount", .number, width: 0.7), .init("Unit", width: 0.9),
                .init("Price (\(money))", .money, width: 1.1), .init("Cost (\(money))", .money, width: 1.1),
                .init("Note", width: 1.5), .init("Link", width: 1.2),
            ], sections: [])
        for group in ShoppingList.Group.allCases {
            let rows = list.lines(group).map { line -> [Table.Cell] in
                let note = [line.isThere ? "Already there" : nil, line.note.text].compactMap { $0 }
                let (amount, unit) = line.toBuy(units)
                return [
                    .text(line.title(units)), .number(amount), .text(unit),
                    line.price(units).map { .money($0) } ?? .none, line.cost.map { .money($0) } ?? .none,
                    .text(note.joined(separator: ", ")), line.note.link.map { .link($0) } ?? .none,
                ]
            }
            if !rows.isEmpty { table.sections.append(.init(title: group.name, rows: rows)) }
        }
        if list.total > 0 {
            table.total = [.text("Total"), .none, .none, .none, .money(list.total), .none, .none]
        }
        return table
    }

    /// Nothing when there are no prices.
    public static func costs(_ project: Project) -> Table {
        let list = ShoppingList(project)
        var table = Table(
            title: "Cost by Room",
            columns: [.init("Room", width: 3), .init("Cost (\(list.currency))", .money)], sections: [])
        let rows = list.byRoom.map { [Table.Cell.text($0.room), .money($0.cost)] }
        guard !rows.isEmpty else { return table }
        table.sections = [.init(title: nil, rows: rows)]
        table.total = [.text("Total"), .money(list.total)]
        if list.toPay < list.total - 0.005 {
            table.sections[0].rows.append([.text("Of this, already there"), .money(list.total - list.toPay)])
        }
        return table
    }
}

extension ShoppingList.Unit {
    /// How many of the units people buy in make one of ours.
    public func factor(_ units: UnitSystem) -> Double {
        guard units == .imperial else { return 1 }
        return switch self {
        case .piece: 1
        case .squareMetre: 1 / 0.09290304
        case .litre: 1 / 3.785411784
        case .metre: 1 / 0.3048
        }
    }

    public func symbol(_ units: UnitSystem) -> String {
        switch self {
        case .piece: "pcs"
        case .squareMetre: units == .metric ? "m²" : "sq ft"
        case .litre: units == .metric ? "l" : "gal"
        case .metre: units == .metric ? "m" : "ft"
        }
    }

    /// "4.2 l", "21 m²" or "3 pcs".
    public func text(_ amount: Double, _ units: UnitSystem) -> String {
        let number = ShoppingList.number(amount * factor(units))
        return "\(number) \(self == .piece && number == "1" ? "pc" : symbol(units))"
    }
}

extension ShoppingList {
    /// Reads "1299", "1.299,50" and "1,299.50". The last mark is the decimal one.
    /// - Parameter isPrice: no price has three decimals, so "1,299" is more than a thousand. A pack of
    ///   flooring with 2.131 m² is not.
    public static func parse(_ text: String, isPrice: Bool = false) -> Double? {
        let text = text.filter { $0.isNumber || $0 == "." || $0 == "," }
        guard text.contains(where: \.isNumber) else { return nil }
        guard let last = text.lastIndex(where: { $0 == "." || $0 == "," }) else { return Double(text) }
        let whole = text[..<last].filter(\.isNumber)
        let rest = text[text.index(after: last)...]
        if isPrice, rest.count == 3, let whole = Double(whole), whole > 0 {
            return Double(text.filter(\.isNumber))
        }
        return Double("\(whole.isEmpty ? "0" : whole).\(rest.isEmpty ? "0" : rest)")
    }

    static func number(_ value: Double) -> String {
        guard abs(value - value.rounded()) > 0.005 else { return String(format: "%.0f", value) }
        let text = String(format: value < 10 ? "%.2f" : "%.1f", value)
        return text.contains(".") && text.hasSuffix("0") ? String(text.dropLast()) : text
    }
}

extension ShoppingList.Line {
    /// "Two-Seat Sofa, 180 × 90 × 80 cm".
    public func title(_ units: UnitSystem) -> String {
        guard let size else { return name }
        let sides = (group == .furniture ? [size.x, size.z, size.y] : [size.x, size.y]).map(units.smallLength)
        guard units == .metric else { return "\(name), \(sides.joined(separator: " × "))" }
        let numbers = sides.map { $0.replacingOccurrences(of: " cm", with: "") }
        return "\(name), \(numbers.joined(separator: " × ")) cm"
    }

    /// Packs where there are some: 3 of "2.5 l".
    func toBuy(_ units: UnitSystem) -> (amount: Double, unit: String) {
        if let packs, let pack = note.pack { return (Double(packs), "× \(unit.text(pack, units))") }
        let amount = self.amount * unit.factor(units)
        return (unit == .piece ? amount : (amount * 10).rounded(.up) / 10, unit.symbol(units))
    }

    /// For one pack or one unit, as someone reads it on a price tag.
    public func price(_ units: UnitSystem) -> Double? {
        note.price.map { note.pack == nil ? $0 / unit.factor(units) : $0 }
    }
}
