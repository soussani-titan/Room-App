import Foundation
import SDCatalog
import SDCore
import SDDesign

/// The lists that come with a home.
public enum Schedules {
    /// Sizes of every room. `finished` counts from the surfaces after plaster, tiles and screed.
    public static func rooms(_ building: Building, finished: Bool = false) -> Table {
        let surface: SurfaceState = finished ? .finished : .raw
        var table = Table(
            title: "Rooms", sectionKind: "Floor",
            columns: [
                .init("Name", width: 2.4), .init("Floor area", .area), .init("Perimeter", .length),
                .init("Height", .length), .init("Wall area", .area),
            ], sections: [])
        for floor in building.floors where !floor.rooms.isEmpty {
            let rows = floor.rooms.map { room -> [Table.Cell] in
                [
                    .text(room.name), .area(floor.area(of: room, surface)),
                    .length(floor.sides(of: room, surface).reduce(0) { $0 + $1.length }),
                    .length(finished ? room.finishedHeight : room.ceilingHeight),
                    .area(wallArea(of: room, in: floor, surface)),
                ]
            }
            table.sections.append(.init(title: floor.name, rows: rows))
        }
        let all = building.floors.flatMap { floor in
            floor.rooms.map { (floor.area(of: $0, surface), wallArea(of: $0, in: floor, surface)) }
        }
        table.total = [
            .text("Total"), .area(all.reduce(0) { $0 + $1.0 }), .none, .none,
            .area(all.reduce(0) { $0 + $1.1 }),
        ]
        return table
    }

    /// What there is to paint or tile: solid walls without their doors and windows.
    public static func wallArea(of room: Room, in floor: Floor, _ surface: SurfaceState) -> Double {
        let isFinished = surface == .finished
        let low = isFinished ? room.floorBuildUp : 0
        let high = room.ceilingHeight - (isFinished ? room.ceilingBuildUp : 0)
        return wallArea(of: room, in: floor, surface, low...max(low, high)) { _ in true }
    }

    /// - Parameter heights: above the floor slab.
    private static func wallArea(
        of room: Room, in floor: Floor, _ surface: SurfaceState, _ heights: ClosedRange<Double>,
        of isIncluded: (Room.Edge) -> Bool
    ) -> Double {
        let (low, high) = (heights.lowerBound, heights.upperBound)
        return floor.sides(of: room, surface).reduce(0) { total, side in
            let walls = side.edges.compactMap { floor.wall($0.wall) }
            let lengths = walls.reduce(0) { $0 + $1.length }
            guard lengths > 0 else { return total }
            return total
                + side.edges.reduce(0) { sum, edge in
                    guard isIncluded(edge), let wall = floor.wall(edge.wall), wall.kind == .solid else {
                        return sum
                    }
                    // Together the walls are as long as the side, whatever their own lines do.
                    let share = wall.length / lengths * side.length
                    let holes = wall.openings.reduce(0) {
                        let height = min($1.sill + $1.height, high) - max($1.sill, low)
                        return $0 + $1.width * max(height, 0)
                    }
                    return sum + max(share * (min(wall.height, high) - low) - holes, 0)
                }
        }
    }

    /// What to paint, tile and lay in each room, and how much to order.
    public static func finishes(_ project: Project) -> Table {
        var table = Table(
            title: "Paint, Tiles and Flooring",
            columns: [
                .init("Surface", width: 1.1), .init("Material", width: 2.2), .init("Piece length", .length),
                .init("Piece width", .length), .init("Area", .area), .init("With waste", .area),
            ], sections: [])
        for floor in project.building.floors {
            for room in floor.rooms {
                let rows = finishes(of: room, in: floor, project.surfaces(of: room.id))
                if !rows.isEmpty { table.sections.append(.init(title: room.name, rows: rows)) }
            }
        }
        return table
    }

    /// What covers one room: surface, material, size of a piece, area, and area with offcuts.
    public static func finishes(
        of room: Room, in floor: Floor, _ surfaces: RoomSurfaces
    ) -> [[Table.Cell]] {
        coverings(of: room, in: floor, surfaces).map { amount in
            let pieces = amount.covering.pieces
            return [
                .text(amount.place), .text(Coverings.name(of: amount.covering)),
                pieces.map { .length($0.length) } ?? .none, pieces.map { .length($0.width) } ?? .none,
                .area(amount.area),
                amount.covering.waste > 0 ? .area(amount.area * (1 + amount.covering.waste)) : .none,
            ]
        }
    }

    /// Everything that covers one room, without offcuts.
    static func coverings(
        of room: Room, in floor: Floor, _ surfaces: RoomSurfaces
    ) -> [(place: String, covering: Covering, area: Double)] {
        var amounts: [(place: String, covering: Covering, area: Double)] = []
        func add(_ place: String, _ covering: Covering?, _ area: Double) {
            guard let covering, area > 0.005 else { return }
            if let index = amounts.firstIndex(where: { $0.place == place && $0.covering == covering }) {
                amounts[index].area += area
            } else {
                amounts.append((place, covering, area))
            }
        }
        let low = room.floorBuildUp
        let high = max(room.ceilingHeight - room.ceilingBuildUp, low)
        for edge in room.boundary {
            let wall = surfaces.covering(of: edge)
            let split = wall.lower == nil ? low : min(max(low + wall.height, low), high)
            add("Walls", wall.lower, wallArea(of: room, in: floor, .finished, low...split) { $0 == edge })
            add("Walls", wall.upper, wallArea(of: room, in: floor, .finished, split...high) { $0 == edge })
        }
        let area = floor.area(of: room, .finished)
        add("Floor", surfaces.floor, area)
        if !room.type.isOutdoor {
            let lowered = surfaces.lowered
            let shape = lowered.flatMap { floor.shape(of: $0, in: room) }
            // Nobody paints what the boards hide.
            add("Ceiling", surfaces.ceiling, area - (shape?.area ?? 0))
            if let lowered, let shape {
                add(
                    "Ceiling", lowered.covering ?? surfaces.ceiling,
                    shape.area + shape.edgeLength * (shape.high - shape.low - lowered.slot))
            }
        }
        return amounts
    }

    /// Lowered ceilings, for whoever builds them.
    static func ceilings(_ project: Project) -> Table {
        var table = Table(
            title: "Lowered Ceilings",
            columns: [
                .init("Room", width: 1.3), .init("Form", width: 0.8), .init("Lowered by", .length),
                .init("Clear height", .length), .init("Width", .length), .init("Boards", .area),
                .init("Edge", .length), .init("LED strip", .length),
            ], sections: [])
        for floor in project.building.floors {
            let rows = floor.rooms.compactMap { room -> [Table.Cell]? in
                guard let lowered = project.surfaces(of: room.id).lowered,
                    let shape = floor.shape(of: lowered, in: room)
                else { return nil }
                return [
                    .text(room.name), .text(lowered.form == .border ? "Border" : "Panel"),
                    .exact(shape.high - shape.low), .exact(shape.low), .exact(shape.width),
                    .area(shape.area), .length(shape.edgeLength),
                    lowered.strip == nil ? .none : .length(shape.edgeLength),
                ]
            }
            if !rows.isEmpty { table.sections.append(.init(title: floor.name, rows: rows)) }
        }
        return table
    }

    /// Places that are too narrow, numbered as on the plan.
    static func check(_ findings: [Finding], _ project: Project, _ units: UnitSystem) -> Table {
        var table = Table(
            title: "Space Check",
            columns: [
                .init("No.", width: 0.4), .init("Where", width: 4.2), .init("There is", width: 0.9),
                .init("Comfortable", width: 1.5),
            ], sections: [])
        let rooms = project.building.floors.flatMap(\.rooms)
        for room in rooms.map(Optional.some) + [nil] {
            let rows = findings.enumerated().filter { $0.element.room == room?.id }.map { index, finding in
                let cells = finding.cells(units)
                return [
                    Table.Cell.count(index + 1), .text(cells.what), .text(cells.found), .text(cells.wanted),
                ]
            }
            if !rows.isEmpty {
                table.sections.append(.init(title: room?.name ?? "Outside the Rooms", rows: rows))
            }
        }
        return table
    }

    /// Every socket, switch, light and pipe with the sizes to mark it on the wall, numbered as on the plan.
    /// Heights count from the finished floor and distances from finished corners. Lights on the ceiling
    /// have their distances from two walls.
    public static func connections(_ project: Project, _ units: UnitSystem) -> Table {
        var table = Table(
            title: "Electricity, Water and Heating",
            columns: [
                .init("No.", width: 0.45), .init("What", width: 2), .init("Where", width: 2.6),
                .init("Height", .length, width: 0.9), .init("From left", .length, width: 0.9),
                .init("From right", .length, width: 0.9),
            ], sections: [])
        let list = ConnectionList(project.building, project.items)
        for floor in project.building.floors {
            for room in floor.rooms.map(Optional.some) + [nil] {
                let rows = list.entries.filter { $0.item.floor == floor.id && $0.room == room?.id }.map {
                    row($0, units)
                }
                guard !rows.isEmpty else { continue }
                let name = room?.name ?? "Outside the Rooms"
                let isOne = project.building.floors.count == 1
                table.sections.append(.init(title: isOne ? name : "\(name), \(floor.name)", rows: rows))
            }
        }
        return table
    }

    private static func row(_ entry: ConnectionList.Entry, _ units: UnitSystem) -> [Table.Cell] {
        let place =
            switch entry.item.mount {
            case .ceiling: "Ceiling"
            case .wall: entry.wall.map { "Wall \($0)" } ?? "Wall"
            case .floor, .surface: "Floor"
            }
        let away = entry.distances.map { "\($0.wall) \(units.length($0.length))" }
        return [
            .count(entry.number), .text(entry.item.name), .text(([place] + away).joined(separator: ", ")),
            entry.item.mount == .wall ? .exact(entry.item.middleHeight) : .none,
            entry.fromLeft.map { .exact($0) } ?? .none, entry.fromRight.map { .exact($0) } ?? .none,
        ]
    }

    /// How many of each, for whoever buys them.
    public static func connectionCounts(_ project: Project) -> Table {
        var table = Table(
            title: "Connections to Order", sectionKind: "Trade",
            columns: [.init("What", width: 3), .init("Count", .count)], sections: [])
        let floors = Set(project.building.floors.map(\.id))
        let items = project.items.connections.filter { !$0.isHidden && floors.contains($0.floor) }
        for trade in Connection.Trade.allCases {
            let own = items.filter { $0.connection?.trade == trade }
            let counts = Dictionary(grouping: own, by: \.catalogID)
            // In the order of the catalog.
            let rows = Catalog.items.compactMap { item in
                counts[item.id].map { [Table.Cell.text(item.name), .count($0.count)] }
            }
            if !rows.isEmpty { table.sections.append(.init(title: trade.name, rows: rows)) }
        }
        return table
    }

    public static func openings(_ building: Building) -> Table {
        var table = Table(
            title: "Doors and Windows", sectionKind: "Floor",
            columns: [
                .init("Type"), .init("Between", width: 2.2), .init("Look", width: 1.8),
                .init("Width", .length), .init("Height", .length), .init("Above floor", .length),
            ], sections: [])
        for floor in building.floors {
            let rows = floor.walls.flatMap { wall -> [(order: String, row: [Table.Cell])] in
                let rooms = Wall.Side.allCases.compactMap { side in
                    floor.rooms.first { $0.boundary.contains(.init(wall: wall.id, side: side)) }?.name
                }
                let place = (rooms + (rooms.count == 1 ? ["outside"] : [])).joined(separator: " and ")
                return wall.openings.map { opening in
                    let kind =
                        switch opening.kind {
                        case .door: "Door"
                        case .window: "Window"
                        case .passage: "Passage"
                        }
                    return (
                        "\(kind) \(place)",
                        [
                            .text(kind), .text(place), .text(look(of: opening)), .length(opening.width),
                            .length(opening.height),
                            opening.kind == .window ? .length(opening.sill) : .none,
                        ]
                    )
                }
            }
            guard !rows.isEmpty else { continue }
            table.sections.append(
                .init(title: floor.name, rows: rows.sorted { $0.order < $1.order }.map(\.row)))
        }
        return table
    }

    /// What a carpenter has to know besides the size.
    static func look(of opening: Opening) -> String {
        let style = opening.shownStyle
        switch opening.kind {
        case .passage: return style.casing == nil ? "Open" : "Framed"
        case .window:
            let parts = style.sashes == 1 ? "1 part" : "\(style.sashes) parts"
            return style.bars == .none ? parts : "\(parts), glazing bars"
        case .door:
            let motion =
                switch style.motion {
                case .hinged: "Hinged"
                case .double: "Double"
                case .sliding: "Sliding"
                }
            let leaf =
                switch style.leaf {
                case .flat: "flat"
                case .grooved: "grooved"
                case .panels: "panels"
                case .glassAbove: "half glass"
                case .glass: "glass"
                case .grid: "glass with bars"
                }
            return "\(motion), \(leaf)"
        }
    }

    /// What to order for each kitchen, from the cabinets to the last filler.
    public static func cabinets(_ project: Project) -> Table {
        var table = Table(
            title: "Kitchen Cabinets", sectionKind: "Kitchen",
            columns: [
                .init("Item", width: 2.6), .init("Count", .count, width: 0.7), .init("Width", .length),
                .init("Depth", .length), .init("Height", .length),
            ], sections: [])
        for kitchen in project.kitchens {
            let floor = project.building.floors.first { $0.id == kitchen.floor }
            guard let room = floor?.rooms.first(where: { $0.id == kitchen.room }) else { continue }
            // In the order they were built: cabinets along each row, then worktops and boards.
            var rows: [(name: String, size: SIMD3<Int>, count: Int)] = []
            for item in project.items where item.group == kitchen.id && !item.isHidden {
                // Makers give depths without handles.
                let depth = item.size.z - (item.joinery?.handleDepth ?? 0)
                let size = SIMD3<Int>(
                    Int((item.size.x * 1000).rounded()), Int((item.size.y * 1000).rounded()),
                    Int((depth * 1000).rounded()))
                if let index = rows.firstIndex(where: { $0.name == item.name && $0.size == size }) {
                    rows[index].count += 1
                } else {
                    rows.append((item.name, size, 1))
                }
            }
            guard !rows.isEmpty else { continue }
            table.sections.append(
                .init(
                    title: room.name,
                    rows: rows.map { row in
                        [
                            .text(row.name), .count(row.count), .exact(Double(row.size.x) / 1000),
                            .exact(Double(row.size.z) / 1000), .exact(Double(row.size.y) / 1000),
                        ]
                    }))
        }
        return table
    }

    /// Furniture room by room. The same thing twice is one row.
    public static func furniture(_ project: Project) -> Table {
        struct Key: Hashable {
            let name: String
            let size: SIMD3<Int>
            let colors: [Slot: Tint]
            let materials: [Slot: Finish.Material]?
            let joinery: Joinery?
        }
        var table = Table(
            title: "Furniture",
            columns: [
                .init("Item", width: 2.6), .init("Count", .count, width: 0.7), .init("Width", .length),
                .init("Depth", .length), .init("Height", .length),
            ], sections: [])
        for floor in project.building.floors {
            let items = project.items.furniture.filter { $0.floor == floor.id && !$0.isHidden }
            let rooms = items.map { floor.room(at: $0.position)?.id }
            for room in floor.rooms.map(Optional.some) + [nil] {
                var counts: [Key: Int] = [:]
                for (item, place) in zip(items, rooms) where place == room?.id {
                    let size = SIMD3<Int>(
                        Int((item.size.x * 1000).rounded()), Int((item.size.y * 1000).rounded()),
                        Int((item.size.z * 1000).rounded()))
                    let key = Key(
                        name: item.name, size: size, colors: item.colors, materials: item.materials,
                        joinery: item.joinery)
                    counts[key, default: 0] += 1
                }
                guard !counts.isEmpty else { continue }
                let sorted = counts.sorted {
                    ($0.key.name, $0.key.size.x, $0.key.size.z) < ($1.key.name, $1.key.size.x, $1.key.size.z)
                }
                table.sections.append(
                    .init(
                        title: room?.name ?? "Elsewhere, \(floor.name)",
                        rows: sorted.map { key, count in
                            [
                                .text(key.name), .count(count), .length(Double(key.size.x) / 1000),
                                .length(Double(key.size.z) / 1000), .length(Double(key.size.y) / 1000),
                            ]
                        }))
            }
        }
        let count = project.items.furniture.count { item in
            !item.isHidden && project.building.floors.contains { $0.id == item.floor }
        }
        table.total = [.text("Total"), .count(count), .none, .none, .none]
        return table
    }
}
