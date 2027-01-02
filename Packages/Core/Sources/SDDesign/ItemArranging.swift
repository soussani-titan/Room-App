import Foundation
import SDCatalog
import SDCore

/// Changes to furniture that are made with buttons and numbers.
public enum ItemArranging {
    public enum Line: Sendable, CaseIterable { case backs, fronts, leftSides, rightSides, centers }

    /// Lines items up with the first one, seen from its front.
    public static func lineUp(_ items: [PlacedItem], _ line: Line) -> [PlacedItem] {
        guard let first = items.first else { return [] }
        let direction = line == .leftSides || line == .rightSides ? first.along : first.front
        let side: Double =
            switch line {
            case .backs, .leftSides: -1
            case .fronts, .rightSides: 1
            case .centers: 0
            }
        let goal = direction.dot(first.position) + side * first.reach(along: direction)
        return items.map { item in
            var item = item
            let now = direction.dot(item.position) + side * item.reach(along: direction)
            item.position += direction * (goal - now)
            return item
        }
    }

    /// Makes the gaps between items equal. The outer two stay.
    public static func spaceEvenly(_ items: [PlacedItem]) -> [PlacedItem] {
        guard items.count > 2, let first = items.first else { return items }
        // Along the direction they are spread in most.
        func spread(_ direction: PlanPoint) -> Double {
            let places = items.map { direction.dot($0.position) }
            return places.max()! - places.min()!
        }
        let direction = spread(first.along) >= spread(first.front) ? first.along : first.front
        let order = items.indices.sorted {
            direction.dot(items[$0].position) < direction.dot(items[$1].position)
        }
        let widths = order.map { 2 * items[$0].reach(along: direction) }
        let start = direction.dot(items[order[0]].position) - widths[0] / 2
        let end = direction.dot(items[order.last!].position) + widths.last! / 2
        let gap = (end - start - widths.reduce(0, +)) / Double(items.count - 1)
        var result = items
        var place = start
        for (index, width) in zip(order, widths) {
            let now = direction.dot(items[index].position)
            result[index].position += direction * (place + width / 2 - now)
            place += width + gap
        }
        return result
    }

    /// Copies, beside the originals if there is space.
    public static func duplicate(_ items: [PlacedItem], in floor: Floor, all: [PlacedItem]) -> [PlacedItem] {
        guard let first = items.first else { return [] }
        let around = Surroundings(floor, all)
        let room = around.room(at: first.position)?.id
        let places = items.map { first.along.dot($0.position) }
        let low = zip(places, items).map { $0 - $1.reach(along: first.along) }.min()!
        let high = zip(places, items).map { $0 + $1.reach(along: first.along) }.max()!
        let width = first.along * (high - low)
        let depth = first.front * (2 * first.reach(along: first.front))
        func isFree(_ shift: PlanPoint) -> Bool {
            items.allSatisfy { item in
                var copy = item
                copy.position += shift
                guard
                    copy.footprint.allSatisfy({
                        around.room(at: $0 + (copy.position - $0) * 0.02)?.id == room
                    })
                else { return false }
                return !around.items.contains {
                    $0.catalogItem?.isRug != true && $0.overlaps(copy)
                        && $0.heights.lowerBound < copy.heights.upperBound - 1e-3
                        && copy.heights.lowerBound < $0.heights.upperBound - 1e-3
                }
            }
        }
        let shift = [width, -width, depth, -depth].first(where: isFree) ?? [0.3, 0.3]
        var groups: [UUID: UUID] = [:]
        return items.map { item in
            var copy = PlacedItem(
                catalogID: item.catalogID, floor: item.floor, position: item.position + shift,
                elevation: item.elevation, angle: item.angle, size: item.size, colors: item.colors,
                isMirrored: item.isMirrored, joinery: item.joinery)
            copy.materials = item.materials
            if let group = item.group {
                copy.group = groups[group] ?? UUID()
                groups[group] = copy.group
            }
            return copy
        }
    }

    /// Gives an item another size. Against a wall, it grows away from it.
    public static func resize(_ item: PlacedItem, to size: SIMD3<Double>, in floor: Floor) -> PlacedItem {
        let around = Surroundings(floor, [])
        let contacts = WallContacts(of: item, in: around)
        var changed = item
        changed.size = item.catalogItem?.clamped(size) ?? size
        // A lamp keeps hanging from the ceiling.
        if item.mount == .ceiling { changed.elevation = max(item.heights.upperBound - changed.size.y, 0) }
        return contacts.restore(changed, in: around)
    }

    /// Makes an item something else in the same place, for example when a scan took a piano for a
    /// cabinet. It keeps the size as far as the new kind comes in it.
    public static func replace(_ item: PlacedItem, with kind: CatalogItem, in floor: Floor) -> PlacedItem {
        let around = Surroundings(floor, [])
        let contacts = WallContacts(of: item, in: around)
        var changed = kind.placed(on: item.floor, at: item.position)
        changed = PlacedItem(
            id: item.id, catalogID: kind.id, floor: item.floor, position: item.position,
            elevation: changed.elevation, angle: item.angle, size: kind.clamped(item.size), group: item.group)
        // What hangs or stands on something stays at its height.
        if kind.mount != .floor, kind.mount != .ceiling, item.elevation > 0 {
            changed.elevation = item.elevation
        }
        changed.position -= item.front * ((item.size.z - changed.size.z) / 2)
        return contacts.restore(changed, in: around)
    }

    /// Turns items around their common middle, with what stands on them. An item on its own stays
    /// out of the walls.
    public static func turn(
        _ items: [PlacedItem], by angle: Double, in floor: Floor, all: [PlacedItem]
    ) -> [PlacedItem] {
        var editor = ItemEditor()
        editor.select(Set(items.map(\.id)))
        guard editor.beginTurn(towards: 0, in: floor, all) else { return [] }
        editor.turn(towards: angle)
        return editor.end()
    }
}
