import Foundation
import SDCatalog
import SDCore

/// The walls an item stands against, so it can stay there when they move or its size changes.
struct WallContacts {
    private struct Contact {
        let face: Surroundings.Face
        let distance: Double
        let isBack: Bool
    }

    /// What is closer than this to a wall belongs there.
    private static let close = 0.03

    private var contacts: [Contact] = []

    init(of item: PlacedItem, in around: Surroundings) {
        let faces =
            item.mount == .wall
            ? around.nearestFace(to: item.position).map { [$0] } ?? []
            : around.faces(of: around.room(at: item.position)?.id)
        contacts = faces.compactMap { face in
            let place = face.place(of: item.position)
            let half = item.reach(along: face.direction)
            let distance = face.distance(to: item.position) - item.reach(along: face.normal)
            guard abs(sin(2 * (face.angle - item.angle))) < 0.02, abs(distance) < Self.close,
                place + half > face.range.lowerBound, place - half < face.range.upperBound
            else { return nil }
            return Contact(face: face, distance: distance, isBack: face.normal.dot(item.front) > 0.9)
        }
        // The back matters most, and of two opposite walls only one can be kept.
        contacts.sort { $0.face.normal.dot(item.front) > $1.face.normal.dot(item.front) }
        contacts = contacts.reduce(into: []) { kept, contact in
            if kept.allSatisfy({ abs($0.face.normal.dot(contact.face.normal)) < 0.5 }) {
                kept.append(contact)
            }
        }
    }

    /// True when its back is against a wall.
    var hasBack: Bool { contacts.contains { $0.isBack } }

    /// Puts an item back against its walls, wherever those are now.
    func restore(_ item: PlacedItem, in around: Surroundings) -> PlacedItem {
        var item = item
        for contact in contacts {
            guard
                let now = around.faces.first(where: {
                    $0.room == contact.face.room && $0.edge == contact.face.edge
                })
            else { continue }
            item.angle += contact.face.direction.angle(to: now.direction)
            let wanted = item.reach(along: now.normal) + contact.distance
            item.position += now.normal * (wanted - now.distance(to: item.position))
        }
        return item
    }
}

extension PlanPoint {
    func angle(to other: PlanPoint) -> Double { atan2(cross(other), dot(other)) }
}

/// Keeps furniture in place when the home around it changes.
public enum ItemFollower {
    /// - Returns: the items that have to move, in their new places.
    public static func follow(_ items: [PlacedItem], from old: Building, to new: Building) -> [PlacedItem] {
        var changed: [PlacedItem] = []
        for floor in new.floors {
            let own = items.filter { $0.floor == floor.id }
            guard !own.isEmpty, let before = old.floors.first(where: { $0.id == floor.id }), before != floor
            else { continue }
            let moved = follow(own, from: before, to: floor)
            changed += zip(own, moved).filter { $0 != $1 }.map(\.1)
        }
        return changed
    }

    private static func follow(_ items: [PlacedItem], from old: Floor, to new: Floor) -> [PlacedItem] {
        if let frame = movement(from: old, to: new) {
            return items.map { item in
                var item = item
                item.position = frame.toWorld(item.position)
                item.angle += frame.angle
                return item
            }
        }
        let (before, after) = (Surroundings(old, items), Surroundings(new, items))
        var result = items.map { item in
            var moved = WallContacts(of: item, in: before).restore(item, in: after)
            // Lamps keep their distance from the ceiling.
            if item.mount == .ceiling, let was = before.room(at: item.position),
                let now = after.room(at: moved.position)
            {
                moved.elevation = max(item.elevation + now.finishedHeight - was.finishedHeight, 0)
            }
            return moved
        }
        for (index, item) in items.enumerated() where item.carriesThings {
            let shift = PlanFrame(
                origin: result[index].position
                    - PlanFrame.turn(item.position, by: result[index].angle - item.angle),
                angle: result[index].angle - item.angle)
            let standing = items.standing(on: [item.id])
            for small in items.indices where standing.contains(items[small].id) {
                result[small].position = shift.toWorld(items[small].position)
                result[small].angle = items[small].angle + shift.angle
            }
        }
        return result
    }

    /// How a floor moved, when all of it moved the same way.
    private static func movement(from old: Floor, to new: Floor) -> PlanFrame? {
        guard old.walls.map(\.id) == new.walls.map(\.id), let first = old.walls.first,
            let now = new.walls.first
        else { return nil }
        let angle = first.direction.angle(to: now.direction)
        let frame = PlanFrame(origin: now.start - PlanFrame.turn(first.start, by: angle), angle: angle)
        guard abs(angle) > 1e-9 || frame.origin.length > 1e-9 else { return nil }
        let isRigid = zip(old.walls, new.walls).allSatisfy { a, b in
            (frame.toWorld(a.start) - b.start).length < 1e-6 && (frame.toWorld(a.end) - b.end).length < 1e-6
        }
        return isRigid ? frame : nil
    }
}

extension PlacedItem {
    fileprivate var carriesThings: Bool { catalogItem?.carries == true }
}

extension Project {
    /// What keeps the furniture of every design in place after the home changed. Nil when nothing moves.
    public func furnitureFollowing(_ old: Building) -> Edit? {
        var designs = designs
        var moved: [PlacedItem] = []
        for index in designs.indices {
            let changed = ItemFollower.follow(designs[index].items, from: old, to: building)
            if designs[index].id == activeDesign { moved = changed }
            let new = Dictionary(changed.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            designs[index].items = designs[index].items.map { new[$0.id] ?? $0 }
        }
        guard designs != self.designs else { return nil }
        let othersStay = zip(designs, self.designs).allSatisfy { $0 == $1 || $0.id == activeDesign }
        return othersStay ? .changeItems(moved, removed: []) : .replaceDesigns(designs, active: activeDesign)
    }
}
