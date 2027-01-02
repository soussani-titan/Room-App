import Foundation
import SDCatalog
import SDCore
import SDPlan2D

/// What is where on one floor, prepared for asking how much space is left.
struct Surveyor {
    struct Body {
        let item: PlacedItem
        let solids: [Solid]
        let room: Room.ID?
        /// Not the thing itself but the opening that stairs from below need in this floor.
        var isOpening = false
    }

    struct Side {
        let room: Room.ID
        let from: PlanPoint
        let to: PlanPoint
    }

    let floor: Floor
    let around: Surroundings
    let lowered: [LoweredShape]
    /// Stairs that come up to this floor.
    let arriving: [StairWell]
    /// Everything but rugs and curtains.
    let bodies: [Body]
    /// Solid stretches of wall, without doors and passages.
    let walls: [Side]
    /// The same with doors closed.
    let closedWalls: [Side]

    init(
        _ floor: Floor, _ items: [PlacedItem], _ lowered: [LoweredShape] = [], wells: [StairWell] = []
    ) {
        self.floor = floor
        self.lowered = lowered
        let around = Surroundings(floor, items)
        self.around = around
        arriving = wells.filter { $0.above == floor.id }
        bodies =
            around.items.filter { !$0.isSoft }.map {
                Body(item: $0, solids: $0.solids, room: around.room(at: $0.position)?.id)
            } + arriving.map { Self.opening(of: $0, around) }
        closedWalls = around.faces.map {
            Side(
                room: $0.room, from: $0.point(at: $0.range.lowerBound), to: $0.point(at: $0.range.upperBound))
        }
        walls = around.faces.flatMap { face in
            let doors = face.holes.filter { $0.opening.kind != .window }.map(\.range)
            return KitchenSite.subtract(doors, from: face.range).map {
                Side(room: face.room, from: face.point(at: $0.lowerBound), to: face.point(at: $0.upperBound))
            }
        }
    }

    static func opening(of well: StairWell, _ around: Surroundings) -> Body {
        Body(
            item: well.item, solids: well.holes.map { Solid(polygon: $0, heights: 0...1) },
            room: around.room(at: well.exit + well.exitDirection * 0.3)?.id, isOpening: true)
    }

    func bodies(in room: Room.ID) -> [Body] { bodies.filter { $0.room == room } }

    /// Free space from a point to the next wall or thing, and the thing.
    func reach(
        from point: PlanPoint, along direction: PlanPoint, ignoring: (PlacedItem) -> Bool
    ) -> (distance: Double, item: PlacedItem?) {
        var nearest = (distance: Double.infinity, item: PlacedItem?.none)
        for side in walls {
            if let hit = Solid.hit(from: point, along: direction, side.from, side.to), hit < nearest.distance
            {
                nearest = (hit, nil)
            }
        }
        for body in bodies where !ignoring(body.item) {
            for solid in body.solids where solid.blocksWay {
                if let hit = solid.hit(from: point, along: direction), hit < nearest.distance {
                    nearest = (hit, body.item)
                }
            }
        }
        return nearest
    }

    /// Free space in front of one side of an item, where most of it is free.
    /// - Parameters:
    ///   - direction: one of the item's own four.
    ///   - part: which part of that side counts, from 0 to 1.
    func space(
        beside item: PlacedItem, towards direction: PlanPoint, part: ClosedRange<Double> = 0...1,
        ignoring: @escaping (PlacedItem) -> Bool = { _ in false }
    ) -> (distance: Double, item: PlacedItem?, mark: [PlanPoint]) {
        let across = PlanPoint(x: direction.y, y: -direction.x)
        let half = item.reach(along: across)
        let edge = item.position + direction * item.reach(along: direction)
        let count = 11
        let (low, high) = (part.lowerBound * 2 - 1, part.upperBound * 2 - 1)
        let hits = (0..<count).map { index -> (distance: Double, item: PlacedItem?) in
            let share = low + (high - low) * (Double(index) + 0.5) / Double(count)
            // From just inside the item, because its side may touch a wall.
            let inside = 0.03
            var hit = reach(from: edge + across * (share * half) - direction * inside, along: direction) {
                $0.id == item.id || ignoring($0)
            }
            hit.distance = max(hit.distance - inside, 0)
            return hit
        }
        // In the corner of a kitchen, one row ends at the front of the other.
        .filter { $0.distance > 0.05 || $0.item?.group == nil || $0.item?.group != item.group }
        // Something narrow at the edge doesn't matter.
        let counted = hits.sorted { $0.distance < $1.distance }.dropFirst(2).first ?? (.infinity, nil)
        let (a, b) = (edge + across * (low * half), edge + across * (high * half))
        let depth = max(min(counted.distance, 3), 0.04)
        return (counted.distance, counted.item, [a, b, b + direction * depth, a + direction * depth])
    }
}
