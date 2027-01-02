import Foundation
import SDCatalog
import SDCore

/// Places heating pipes under the floor of a whole room.
public enum FloorHeating {
    /// Pipes stay this far from the walls.
    static let edge = 0.1

    /// The largest rectangle that fits the room. In an L-shaped room, the rest needs a second one.
    public static func fitted(_ item: CatalogItem, in room: Room, of floor: Floor) -> PlacedItem? {
        let outline = floor.outline(of: room, .finished)
        guard outline.count > 2 else { return nil }
        let sides = zip(outline, outline.dropFirst() + outline.prefix(1)).map { $1 - $0 }
        guard let longest = sides.max(by: { $0.length < $1.length }), longest.length > 0.5 else { return nil }
        let along = longest / longest.length
        let across = PlanPoint(x: -along.y, y: along.x)
        let places = outline.map { PlanPoint(x: $0.dot(along), y: $0.dot(across)) }
        guard let bounds = PlanGeometry.bounds(places) else { return nil }

        let cell = max((bounds.max - bounds.min).max() / 120, 0.05)
        let columns = Int((bounds.max.x - bounds.min.x) / cell)
        let rows = Int((bounds.max.y - bounds.min.y) / cell)
        guard columns > 0, rows > 0 else { return nil }
        /// For each column, how many free cells there are up to this row.
        var heights = [Int](repeating: 0, count: columns)
        var best = (area: 0, column: 0, row: 0, width: 0, height: 0)
        for row in 0..<rows {
            for column in 0..<columns {
                let middle = PlanPoint(x: Double(column) + 0.5, y: Double(row) + 0.5) * cell + bounds.min
                heights[column] = PlanGeometry.contains(places, middle) ? heights[column] + 1 : 0
            }
            for first in 0..<columns where heights[first] > 0 {
                var height = heights[first]
                for last in first..<columns {
                    height = min(height, heights[last])
                    guard height > 0 else { break }
                    let area = height * (last - first + 1)
                    if area > best.area {
                        best = (area, first, row - height + 1, last - first + 1, height)
                    }
                }
            }
        }
        let size = PlanPoint(x: Double(best.width), y: Double(best.height)) * cell
        guard size.min() > 2 * edge + 0.2 else { return nil }
        let middle = bounds.min + PlanPoint(x: Double(best.column), y: Double(best.row)) * cell + size / 2
        var placed = item.placed(on: floor.id, at: along * middle.x + across * middle.y)
        placed.angle = atan2(along.y, along.x)
        placed.size.x = size.x - 2 * edge
        placed.size.z = size.y - 2 * edge
        return placed
    }
}
