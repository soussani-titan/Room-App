import Foundation
import SDCatalog
import SDCore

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
        return floor.sides(of: room, surface).reduce(0) { total, side in
            let walls = side.edges.compactMap { floor.wall($0.wall) }
            let lengths = walls.reduce(0) { $0 + $1.length }
            guard lengths > 0 else { return total }
            return total
                + walls.reduce(0) { sum, wall in
                    guard wall.kind == .solid else { return sum }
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

    public static func openings(_ building: Building) -> Table {
        var table = Table(
            title: "Doors and Windows", sectionKind: "Floor",
            columns: [
                .init("Type"), .init("Between", width: 2.6), .init("Width", .length),
                .init("Height", .length), .init("Above floor", .length),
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
                            .text(kind), .text(place), .length(opening.width), .length(opening.height),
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
            let items = project.items.filter { $0.floor == floor.id && !$0.isHidden }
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
        let count = project.items.count { item in
            !item.isHidden && project.building.floors.contains { $0.id == item.floor }
        }
        table.total = [.text("Total"), .count(count), .none, .none, .none]
        return table
    }
}
