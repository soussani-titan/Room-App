import Foundation
import SDCatalog
import SDCore

/// Finds the widest way from a room's door to its other doors and to its furniture, and where it is
/// narrowest.
struct WalkwayCheck {
    let survey: Surveyor
    let room: Room
    private let outline: [PlanPoint]
    private let solids: [(item: PlacedItem, solid: Solid)]
    private let sides: [Surveyor.Side]
    private let doors: [Door]
    private let low: PlanPoint
    private let columns: Int
    private let rows: Int

    private struct Door {
        let middle: PlanPoint
        let inward: PlanPoint
        let width: Double
        /// In front of the door, its frame is narrower than the way but nobody can change that.
        func contains(_ point: PlanPoint) -> Bool {
            let depth = inward.dot(point - middle)
            return depth >= -0.01 && depth < 0.45 && abs(inward.perpendicular.dot(point - middle)) < width / 2
        }
    }

    private let step: Double
    /// Half the width that is always enough.
    private static let plenty = 0.45

    /// - Parameter isRough: looks at a quarter of the places. Enough to compare hundreds of layouts, but
    ///   it can miss a way by a few centimetres.
    init(survey: Surveyor, room: Room, isRough: Bool = false) {
        step = isRough ? 0.08 : 0.04
        self.survey = survey
        self.room = room
        outline = survey.floor.outline(of: room, .finished)
        let bounds = PlanGeometry.bounds(outline) ?? (.zero, .zero)
        solids = survey.bodies.filter { body in
            let reach = body.item.radius + Self.plenty
            return body.room == room.id
                || (body.item.position.x > bounds.min.x - reach && body.item.position.x < bounds.max.x + reach
                    && body.item.position.y > bounds.min.y - reach
                    && body.item.position.y < bounds.max.y + reach)
        }.flatMap { body in body.solids.filter(\.blocksWay).map { (body.item, $0) } }
        sides = survey.walls.filter { $0.room == room.id }
        doors =
            survey.around.faces(of: room.id).flatMap { face in
                face.holes.filter { $0.opening.kind != .window }.map {
                    Door(middle: face.point(at: $0.center), inward: face.normal, width: $0.opening.width)
                }
            } + Self.openSides(of: room, survey.floor)
            + survey.arriving.filter { well in
                survey.around.room(at: well.exit + well.exitDirection * 0.3)?.id == room.id
            }.map {
                // One comes up the stairs here.
                Door(middle: $0.exit, inward: $0.exitDirection, width: $0.item.stairs?.width ?? 0.9)
            }
        low = bounds.min + PlanPoint(x: step / 2, y: step / 2)
        columns = max(Int(((bounds.max.x - bounds.min.x) / step).rounded()), 0)
        rows = max(Int(((bounds.max.y - bounds.min.y) / step).rounded()), 0)
    }

    /// Where a room goes over into the next one without a wall.
    private static func openSides(of room: Room, _ floor: Floor) -> [Door] {
        floor.sides(of: room, .finished).compactMap { side in
            guard side.edges.allSatisfy({ floor.wall($0.wall)?.kind != .solid }), side.length > 0.6 else {
                return nil
            }
            return Door(middle: (side.start + side.end) / 2, inward: side.inward, width: side.length)
        }
    }

    // MARK: Map

    private func point(_ cell: Int) -> PlanPoint {
        low + PlanPoint(x: Double(cell % columns), y: Double(cell / columns)) * step
    }

    private func toWalls(_ point: PlanPoint) -> Double {
        sides.map { PlanGeometry.distance(from: point, toSegment: $0.from, $0.to) }.min() ?? .infinity
    }

    /// At most `plenty`, because most things are farther away than that.
    private func toThings(_ point: PlanPoint) -> Double {
        var nearest = Self.plenty
        for (item, solid) in solids where (item.position - point).length - item.radius < nearest {
            nearest = min(nearest, solid.distance(to: point))
        }
        return nearest
    }

    private struct Map {
        /// Distance to the nearest wall or thing, at most `plenty`. Zero outside the room.
        var free: [Double]
        /// Without the furniture.
        var empty: [Double]
    }

    private func makeMap() -> Map {
        var map = Map(free: [], empty: [])
        map.free.reserveCapacity(columns * rows)
        map.empty.reserveCapacity(columns * rows)
        for cell in 0..<columns * rows {
            let point = point(cell)
            guard PlanGeometry.contains(outline, point) else {
                map.free.append(0)
                map.empty.append(0)
                continue
            }
            let isAtDoor = doors.contains { $0.contains(point) }
            let empty = isAtDoor ? Self.plenty : min(toWalls(point), Self.plenty)
            map.empty.append(empty)
            map.free.append(min(empty, toThings(point)))
        }
        return map
    }

    /// The widest way to every cell, as half of its width, and the cell where it is narrowest.
    private func widest(from start: Int, _ free: [Double]) -> (width: [Double], narrowest: [Int]) {
        var width = [Double](repeating: -1, count: free.count)
        var narrowest = [Int](repeating: start, count: free.count)
        var isDone = [Bool](repeating: false, count: free.count)
        let slots = 200
        func slot(_ value: Double) -> Int { min(Int(value / Self.plenty * Double(slots)), slots) }
        var waiting = [[Int]](repeating: [], count: slots + 1)
        width[start] = free[start]
        waiting[slot(free[start])].append(start)
        for level in stride(from: slots, through: 0, by: -1) {
            while let cell = waiting[level].popLast() {
                guard !isDone[cell] else { continue }
                isDone[cell] = true
                for next in neighbours(of: cell) where !isDone[next] && free[next] > 0 {
                    let value = min(width[cell], free[next])
                    guard value > width[next] else { continue }
                    width[next] = value
                    narrowest[next] = free[next] < width[cell] ? next : narrowest[cell]
                    waiting[min(slot(value), level)].append(next)
                }
            }
        }
        return (width, narrowest)
    }

    private func neighbours(of cell: Int) -> [Int] {
        let (x, y) = (cell % columns, cell / columns)
        var result: [Int] = []
        for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)]
        where x + dx >= 0 && x + dx < columns && y + dy >= 0 && y + dy < rows {
            result.append(cell + dx + dy * columns)
        }
        return result
    }

    // MARK: Findings

    private struct Goal {
        let cells: [Int]
        let guidance: Guidance
        let item: PlacedItem?
    }

    var findings: [Finding] {
        guard columns > 2, rows > 2, !doors.isEmpty, !solids.isEmpty else { return [] }
        let map = makeMap()
        let cells = Array(map.empty.indices.filter { map.empty[$0] > 0 })
        /// The place in front of a door that is the most free.
        func cellsIn(front door: Door) -> [Int] {
            cells.filter { cell in
                let point = point(cell)
                return door.contains(point) && door.inward.dot(point - door.middle) > 0.2
            }
        }
        var blocked: [Finding] = []
        var open: [(door: Door, cells: [Int], start: Int)] = []
        for door in doors {
            let zone = cellsIn(front: door)
            guard let start = zone.max(by: { map.free[$0] < map.free[$1] }) else { continue }
            if map.free[start] < 0.2, let finding = blockedDoor(door, start) {
                blocked.append(finding)
            } else {
                open.append((door, zone, start))
            }
        }
        guard let first = open.first else { return blocked }
        let ways = widest(from: first.start, map.free)
        let empty = widest(from: first.start, map.empty)
        var goals = open.dropFirst().map { Goal(cells: [$0.start], guidance: .walkway, item: nil) }
        goals += targets(cells)
        var found: [(finding: Finding, place: PlanPoint)] = []
        for goal in goals {
            guard let best = goal.cells.max(by: { ways.width[$0] < ways.width[$1] }),
                let most = goal.cells.map({ empty.width[$0] }).max()
            else { continue }
            guard let (finding, place) = narrow(goal, best, ways, most) else { continue }
            if !found.contains(where: { ($0.place - place).length < 0.4 }) { found.append((finding, place)) }
        }
        return blocked + found.map(\.finding)
    }

    private func blockedDoor(_ door: Door, _ cell: Int) -> Finding? {
        guard let nearest = nearest(to: point(cell)) else { return nil }
        let side = door.inward.perpendicular * (door.width / 2)
        return Finding(
            .doorway, .problem, in: room, on: survey.floor, [nearest], nearest.name,
            .plain("It stands in front of a door."),
            marks: [
                [
                    door.middle - side, door.middle + side, door.middle + side + door.inward * 0.45,
                    door.middle - side + door.inward * 0.45,
                ]
            ], value: 0)
    }

    private func nearest(to point: PlanPoint) -> PlacedItem? {
        solids.min { $0.solid.distance(to: point) < $1.solid.distance(to: point) }?.item
    }

    /// Things people walk up to. Doors come first, because more people use them.
    private func targets(_ cells: [Int]) -> [Goal] {
        survey.bodies(in: room.id).compactMap { body in
            guard !body.isOpening, body.item.mount == .floor, !body.item.isLight, Self.isVisited(body.item)
            else { return nil }
            let near = cells.filter { cell in
                let point = point(cell)
                return body.item.contains(point, margin: 0.4)
                    && body.solids.contains { $0.distance(to: point) < 0.4 }
            }
            return Goal(cells: near, guidance: .access, item: body.item)
        }
    }

    private static func isVisited(_ item: PlacedItem) -> Bool {
        switch item.shape {
        case .sofa, .bed, .bunkBed, .crib, .table, .toilet, .bathtub, .shower, .washer, .fridge, .worktop,
            .stairs:
            true
        case .cabinet: item.size.y > 0.8
        default: false
        }
    }

    private func narrow(
        _ goal: Goal, _ cell: Int, _ ways: (width: [Double], narrowest: [Int]), _ most: Double
    ) -> (Finding, PlanPoint)? {
        let guidance = goal.guidance
        // Nobody can do anything about a narrow hallway.
        let wanted = min(guidance.wanted, most * 2) - 0.02
        guard ways.width[cell] * 2 < wanted else { return nil }
        guard ways.width[cell] > 0 else { return unreachable(goal) }
        let (place, across, half) = middle(of: point(ways.narrowest[cell]))
        guard half * 2 < wanted else { return nil }
        let items = solids.filter { $0.solid.distance(to: place) < half + 0.05 }.map(\.item)
        // A kitchen is one thing.
        var unique: [PlacedItem] = []
        for item in items
        where !unique.contains(where: { $0.id == item.id || $0.group != nil && $0.group == item.group }) {
            unique.append(item)
        }
        guard let first = unique.first else { return nil }
        let along = across.perpendicular * 0.15
        let mark = [
            place - across * half - along, place + across * half - along, place + across * half + along,
            place - across * half + along,
        ]
        let title =
            unique.count > 1 ? "Between \(unique[0].name) and \(unique[1].name)" : "Past \(first.name)"
        return (
            Finding(
                .walkway, half * 2 < guidance.least - 0.02 ? .problem : .tight, in: room, on: survey.floor,
                unique, title,
                .free(
                    half * 2, guidance,
                    goal: unique.contains { $0.id == goal.item?.id } ? nil : goal.item?.name),
                marks: [mark], value: half * 2, guidance), place
        )
    }

    private func unreachable(_ goal: Goal) -> (Finding, PlanPoint)? {
        guard let item = goal.item else {
            return (
                Finding(
                    .walkway, .problem, in: room, on: survey.floor, [], "Through \(room.name)",
                    .plain("The furniture leaves no way between its doors."), marks: [outline], value: 0,
                    goal.guidance), PlanGeometry.labelPoint(in: outline)
            )
        }
        return (
            Finding(
                .walkway, .problem, in: room, on: survey.floor, [item], item.name,
                .plain("There is no way to get to it."), marks: [item.footprint], value: 0, goal.guidance),
            item.position
        )
    }

    /// The middle of the gap around a cell, which is only exact to a few centimetres.
    private func middle(of point: PlanPoint) -> (place: PlanPoint, across: PlanPoint, half: Double) {
        func clearance(_ point: PlanPoint) -> Double { min(toWalls(point), toThings(point)) }
        // Straight away from the nearest thing.
        let directions = (0..<24).map { index -> PlanPoint in
            let angle = Double(index) * .pi / 24
            return [cos(angle), sin(angle)]
        }
        let small = 0.01
        let across = directions.max { a, b in
            func change(_ direction: PlanPoint) -> Double {
                abs(clearance(point + direction * small) - clearance(point - direction * small))
            }
            return change(a) < change(b)
        }
        guard let across else { return (point, [1, 0], clearance(point)) }
        let places = (-8...8).map { point + across * (Double($0) * small / 2) }
        let best = places.max { clearance($0) < clearance($1) } ?? point
        return (best, across, clearance(best))
    }
}
