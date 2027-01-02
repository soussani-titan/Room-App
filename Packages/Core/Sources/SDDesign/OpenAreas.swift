import Foundation
import SDCore
import SDSolve

/// Splits an open space into the rooms it is used as: a kitchen that is open to the living room, or
/// a hallway with no door. An open line divides them, never a wall, because there is none.
public enum OpenAreas {
    private typealias Object = (category: String, footprint: [PlanPoint], center: PlanPoint)

    /// A place to divide a room, from one wall to another.
    private struct Cut {
        var ends: (PlanPoint, PlanPoint)
        /// How many of its ends are at a corner that sticks into the room.
        var corners: Int
        var halves: ([PlanPoint], [PlanPoint])
        var length: Double { (ends.0 - ends.1).length }
    }

    /// The same part of the same scan always gets the same ID, so names stay after more scanning.
    static func areaID(_ room: Room.ID, _ number: Int) -> Room.ID {
        var bytes = room.uuid
        bytes.15 ^= UInt8(truncatingIfNeeded: number)
        bytes.14 ^= 0xa5
        return UUID(uuid: bytes)
    }

    private static let mostAreas = 6

    /// The scanned room that an area is part of. The room itself when it isn't one.
    public static func scannedRoom(of id: Room.ID, among scanned: some Sequence<Room.ID>) -> Room.ID {
        scanned.first { room in (1...mostAreas).contains { areaID(room, $0) == id } } ?? id
    }

    /// Divides the rooms that `scans` show. Rooms that are already divided stay as they are.
    public static func divide(_ building: Building, with scans: [ScannedRoom]) -> Building {
        var building = building
        for index in building.floors.indices {
            for scan in scans {
                guard let room = building.floors[index].rooms.first(where: { $0.id == scan.id }) else {
                    continue
                }
                var names = RoomNames(
                    used: building.floors.flatMap(\.rooms).filter { $0.id != scan.id }.map(\.name))
                divide(room, of: scan, on: &building.floors[index], &names)
            }
        }
        return building
    }

    /// Takes the lines out again, so that the whole space can be replaced by a new scan.
    public static func join(_ room: Room.ID, in building: Building) -> Building {
        var building = building
        let areas = Set((1...mostAreas).map { areaID(room, $0) })
        for index in building.floors.indices {
            guard var old = building.floors[index].rooms.first(where: { $0.id == room }) else { continue }
            var isDone = false
            while !isDone {
                let floor = building.floors[index]
                isDone = true
                for wall in floor.walls where wall.kind == .open {
                    let beside = floor.roomsBeside(wall.id)
                    guard let a = beside.positive?.id, let b = beside.negative?.id,
                        [a, b].allSatisfy({ $0 == room || areas.contains($0) }),
                        building.floors[index].joinRooms(across: wall.id)
                    else { continue }
                    isDone = false
                    break
                }
            }
            // The largest part kept its own identity; the whole has the room's.
            let rooms = building.floors[index].rooms
            if !rooms.contains(where: { $0.id == room }),
                let whole = rooms.firstIndex(where: { areas.contains($0.id) })
            {
                old.boundary = rooms[whole].boundary
                building.floors[index].rooms[whole] = old
            }
        }
        return building
    }

    // MARK: One room

    private static func divide(
        _ room: Room, of scan: ScannedRoom, on floor: inout Floor, _ names: inout RoomNames
    ) {
        guard let frame = floor.scanFrame, ![.bathroom, .toilet].contains(room.type) else { return }
        let objects = scan.objects.map { object -> Object in
            let along = PlanFrame.turn(object.direction, by: -frame.angle).normalized * (object.size.x / 2)
            let across = along.normalized.perpendicular * (object.size.z / 2)
            let center = frame.toPlan(object.center)
            let corners = [along + across, across - along, -along - across, along - across]
            return (object.category, corners.map { center + $0 }, center)
        }
        let hints = hints(of: scan, objects, frame)
        var parts = [room.id]
        var number = 0
        func split(_ part: Int, _ cut: Cut) -> Bool {
            number += 1
            let new = Room(
                id: areaID(room.id, number), name: "", type: .other, boundary: [], ceilingHeight: 2.7)
            guard number <= mostAreas,
                floor.cut(parts[part], from: cut.ends.0, to: cut.ends.1, thickness: nil, new: new)
            else { return false }
            parts.append(new.id)
            return true
        }

        // Kitchen, living room and so on.
        var types: [Room.ID: RoomType] = [:]
        var part = 0
        while part < parts.count {
            let outline = outline(of: parts[part], floor)
            let inside = hints.filter { PlanGeometry.contains(outline, $0.center) }
            guard let first = inside.first, let second = inside.first(where: { $0.type != first.type }),
                let cut = cuts(through: parts[part], floor)
                    .filter({ separates($0, first.center, second.center) })
                    .min(by: {
                        cost($0, first, second, objects) < cost($1, first, second, objects)
                    }),
                split(part, cut)
            else {
                part += 1
                continue
            }
        }
        for part in parts {
            let outline = outline(of: part, floor)
            types[part] = hints.first { PlanGeometry.contains(outline, $0.center) }?.type
        }

        // Hallways.
        if [.living, .kitchen, .other].contains(room.type) {
            for index in parts.indices {
                guard let (cut, inside) = hallway(in: parts[index], floor, objects),
                    split(index, cut)
                else { continue }
                let new = parts[parts.count - 1]
                let isNew = PlanGeometry.contains(outline(of: new, floor), inside)
                if isNew {
                    types[new] = .hallway
                } else {
                    types[new] = types[parts[index]]
                    types[parts[index]] = .hallway
                }
            }
        }

        guard parts.count > 1 else { return }
        for index in floor.rooms.indices where parts.contains(floor.rooms[index].id) {
            let type = types[floor.rooms[index].id] ?? (floor.rooms[index].id == room.id ? room.type : .other)
            floor.rooms[index].type = type
            floor.rooms[index].name = names.next(for: type)
        }
    }

    private static func outline(of room: Room.ID, _ floor: Floor) -> [PlanPoint] {
        floor.rooms.first { $0.id == room }.map { floor.outline(of: $0, .centerline) } ?? []
    }

    /// What the space is used as, and where. RoomPlan names parts of a room, but not every time, so
    /// the furniture counts too.
    private static func hints(
        of scan: ScannedRoom, _ objects: [Object], _ frame: PlanFrame
    ) -> [ScannedRoom.Area] {
        func middle(_ categories: Set<String>, needs: Set<String>) -> PlanPoint? {
            let found = objects.filter { categories.contains($0.category) }
            guard found.contains(where: { needs.contains($0.category) }) else { return nil }
            return found.reduce(.zero) { $0 + $1.center } / Double(found.count)
        }
        var result: [ScannedRoom.Area] = []
        let named = (scan.areas ?? []).map {
            ScannedRoom.Area(type: $0.type, center: frame.toPlan($0.center))
        }
        let isBath = objects.contains { ["toilet", "bathtub"].contains($0.category) }
        if !isBath,
            let center = middle(
                ["stove", "oven", "dishwasher", "refrigerator", "sink"],
                needs: ["stove", "oven", "dishwasher"])
        {
            result.append(.init(type: .kitchen, center: center))
        }
        if let center = middle(["sofa", "television"], needs: ["sofa"]),
            scan.suggestedType != .bedroom, !named.contains(where: { $0.type == .bedroom })
        {
            result.append(.init(type: .living, center: center))
        }
        for area in named where !result.contains(where: { $0.type == area.type }) { result.append(area) }
        return result
    }

    // MARK: Where to cut

    /// Every straight line across the room that runs along its walls and misses doors and windows.
    private static func cuts(through id: Room.ID, _ floor: Floor) -> [Cut] {
        guard let room = floor.rooms.first(where: { $0.id == id }) else { return [] }
        let corners = PlanGeometry.removingStraightPoints(floor.outline(of: room, .centerline))
        guard corners.count > 3 else { return [] }
        let count = corners.count
        let edges = corners.indices.map { (corners[$0], corners[($0 + 1) % count]) }
        /// Corners that stick into the room: a natural place for an area to end.
        let inner = corners.indices.filter { index in
            let before = corners[index] - corners[(index + count - 1) % count]
            return before.normalized.cross((corners[(index + 1) % count] - corners[index]).normalized) < -0.5
        }
        .map { corners[$0] }
        var directions: [PlanPoint] = []
        for (a, b) in edges where (b - a).length > 0.5 {
            let direction = (b - a).normalized
            if directions.allSatisfy({ abs($0.cross(direction)) > 0.1 }) { directions.append(direction) }
        }
        let blocked = room.boundary.compactMap { floor.wall($0.wall) }.flatMap { wall in
            wall.openings.map { opening in
                (
                    wall.start + wall.direction * (opening.range.lowerBound - 0.05),
                    wall.start + wall.direction * (opening.range.upperBound + 0.05)
                )
            }
        }

        var result: [Cut] = []
        for direction in directions {
            let normal = direction.perpendicular
            let places = corners.map(normal.dot)
            guard let low = places.min(), let high = places.max() else { continue }
            let steps = Array(stride(from: low + 0.8, through: high - 0.8, by: 0.1))
            for place in inner.map(normal.dot) + steps {
                // Where the line crosses the outline, and where it touches a corner.
                var hits: [Double] = []
                for (a, b) in edges {
                    let (from, to) = (normal.dot(a) - place, normal.dot(b) - place)
                    if abs(from) < 0.02 { hits.append(direction.dot(a)) }
                    if min(from, to) < -0.02, max(from, to) > 0.02 {
                        hits.append(direction.dot(a + (b - a) * (from / (from - to))))
                    }
                }
                hits.sort()
                for (from, to) in zip(hits, hits.dropFirst()) where to - from > 0.5 {
                    let base = normal * place
                    let ends = (base + direction * from, base + direction * to)
                    guard PlanGeometry.contains(corners, (ends.0 + ends.1) / 2),
                        !edges.contains(where: {
                            PlanGeometry.distance(from: (ends.0 + ends.1) / 2, toSegment: $0.0, $0.1) < 0.1
                        }),
                        ![ends.0, ends.1].contains(where: { end in
                            blocked.contains {
                                PlanGeometry.distance(from: end, toSegment: $0.0, $0.1) < 0.02
                            }
                        }),
                        let cut = cut(corners, ends, inner)
                    else { continue }
                    result.append(cut)
                }
            }
        }
        return result
    }

    private static func cut(_ corners: [PlanPoint], _ ends: (PlanPoint, PlanPoint), _ inner: [PlanPoint])
        -> Cut?
    {
        /// The corner at a point or, in the middle of a side, a new one. Too near a corner is neither.
        func place(_ point: PlanPoint, _ corners: inout [PlanPoint]) -> PlanPoint? {
            if let corner = corners.first(where: { ($0 - point).length < 0.03 }) { return corner }
            if corners.contains(where: { ($0 - point).length < 0.15 }) { return nil }
            for index in corners.indices {
                let next = corners[(index + 1) % corners.count]
                if PlanGeometry.distance(from: point, toSegment: corners[index], next) < 1e-3 {
                    corners.insert(point, at: index + 1)
                    return point
                }
            }
            return nil
        }
        var all = corners
        guard let a = place(ends.0, &all), let b = place(ends.1, &all), let i = all.firstIndex(of: a),
            let j = all.firstIndex(of: b), i != j
        else { return nil }
        let (low, high) = (min(i, j), max(i, j))
        let halves = (Array(all[low...high]), Array(all[high...]) + Array(all[...low]))
        guard halves.0.count > 2, halves.1.count > 2 else { return nil }
        let touched = inner.count { ($0 - a).length < 0.03 || ($0 - b).length < 0.03 }
        return Cut(ends: (a, b), corners: touched, halves: halves)
    }

    private static func separates(_ cut: Cut, _ a: PlanPoint, _ b: PlanPoint) -> Bool {
        let (first, second) = cut.halves
        return PlanGeometry.contains(first, a) && PlanGeometry.contains(second, b)
            || PlanGeometry.contains(first, b) && PlanGeometry.contains(second, a)
    }

    private static let kitchenThings: Set = ["stove", "oven", "dishwasher", "refrigerator", "sink"]
    private static let livingThings: Set = ["sofa", "television"]

    /// Short lines between corners are best, with room to stand in front of the kitchen and nothing cut
    /// in two.
    private static func cost(
        _ cut: Cut, _ a: ScannedRoom.Area, _ b: ScannedRoom.Area, _ objects: [Object]
    ) -> Double {
        var cost = cut.length * 0.5 - Double(cut.corners) * 1.5
        let direction = (cut.ends.1 - cut.ends.0).normalized
        func distances(_ object: Object) -> [Double] {
            object.footprint.map { direction.cross($0 - cut.ends.0) }
        }
        for object in objects {
            let sides = distances(object)
            let along = direction.dot(object.center - cut.ends.0)
            guard let low = sides.min(), let high = sides.max(), along > -0.3, along < cut.length + 0.3 else {
                continue
            }
            if low < -0.1, high > 0.1 { cost += 3 }
        }
        for (area, things) in [(RoomType.kitchen, kitchenThings), (.living, livingThings)] {
            guard let hint = [a, b].first(where: { $0.type == area }) else { continue }
            let isFirst = PlanGeometry.contains(cut.halves.0, hint.center)
            let own = isFirst ? cut.halves.0 : cut.halves.1
            let mine = objects.filter { things.contains($0.category) }
            cost += 2 * Double(mine.count { !PlanGeometry.contains(own, $0.center) })
            if area == .kitchen {
                let gap = mine.flatMap(distances).map(abs).min() ?? 1.2
                cost += max(1 - gap, 0) * 2 + max(gap - 1.4, 0) * 0.5
            }
        }
        return cost
    }

    // MARK: Hallways

    private static let hallwayWidth = 1.9
    private static let furniture: Set = [
        "bed", "sofa", "table", "television", "stove", "oven", "dishwasher", "refrigerator",
    ]

    /// A narrow arm with a door in it and no furniture to sit or sleep on.
    private static func hallway(in id: Room.ID, _ floor: Floor, _ objects: [Object]) -> (Cut, PlanPoint)? {
        guard let room = floor.rooms.first(where: { $0.id == id }) else { return nil }
        let doors = room.boundary.compactMap { floor.wall($0.wall) }.flatMap { wall in
            wall.openings.filter { $0.kind != .window }.map { wall.start + wall.direction * $0.center }
        }
        var best: (cut: Cut, inside: PlanPoint, area: Double)?
        for cut in cuts(through: id, floor) where cut.corners > 0 && cut.length < hallwayWidth {
            let direction = (cut.ends.1 - cut.ends.0).normalized
            for (arm, rest) in [cut.halves, (cut.halves.1, cut.halves.0)] {
                let area = abs(PlanGeometry.signedArea(arm))
                let depth = arm.map { abs(direction.cross($0 - cut.ends.0)) }.max() ?? 0
                guard area > 1.5, area < 0.6 * abs(PlanGeometry.signedArea(rest)), area > best?.area ?? 0,
                    depth > 1.3 * cut.length, area / depth < hallwayWidth,
                    !objects.contains(where: {
                        furniture.contains($0.category) && PlanGeometry.contains(arm, $0.center)
                    }),
                    doors.contains(where: { door in
                        zip(arm, arm.dropFirst() + arm.prefix(1)).contains {
                            PlanGeometry.distance(from: door, toSegment: $0, $1) < 0.1
                        }
                    })
                else { continue }
                best = (cut, PlanGeometry.labelPoint(in: arm), area)
            }
        }
        return best.map { ($0.cut, $0.inside) }
    }
}
