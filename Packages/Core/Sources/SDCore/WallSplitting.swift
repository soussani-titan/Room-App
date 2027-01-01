import Foundation

extension Floor {
    /// Cuts a wall in two at `distance` from its start. Returns the second part.
    @discardableResult
    public mutating func splitWall(_ id: Wall.ID, at distance: Double) -> Wall.ID? {
        guard let index = walls.firstIndex(where: { $0.id == id }), distance > 0,
            distance < walls[index].length
        else { return nil }
        let old = walls[index]
        let point = old.start + old.direction * distance
        var second = Wall(
            kind: old.kind, start: point, end: old.end, thickness: old.thickness, shift: old.shift,
            height: old.height, buildUp: old.buildUp, provenance: old.provenance)
        walls[index].end = point
        walls[index].openings = old.openings.filter { $0.center < distance }
        second.openings = old.openings.filter { $0.center >= distance }.map {
            var opening = $0
            opening.center -= distance
            return opening
        }
        walls.append(second)
        for room in rooms.indices {
            rooms[room].boundary = rooms[room].boundary.flatMap { edge -> [Room.Edge] in
                guard edge.wall == id else { return [edge] }
                let other = Room.Edge(wall: second.id, side: edge.side)
                return edge.side == .positive ? [edge, other] : [other, edge]
            }
        }
        return second.id
    }

    /// Takes a room out. Walls it shares with other rooms stay.
    public mutating func removeRoom(_ id: Room.ID) {
        guard let room = rooms.first(where: { $0.id == id }) else { return }
        let corners = room.boundary.compactMap { wall($0.wall) }.flatMap { [$0.start, $0.end] }
        rooms.removeAll { $0.id == id }
        let used = Set(rooms.flatMap(\.boundary).map(\.wall))
        walls.removeAll { wall in
            !used.contains(wall.id) && room.boundary.contains { $0.wall == wall.id }
        }
        for edge in room.boundary {
            guard let index = walls.firstIndex(where: { $0.id == edge.wall }) else { continue }
            walls[index].buildUp[edge.side] = nil
        }
        joinSplitWalls(at: corners)
    }

    /// Undoes cuts that only the removed room needed.
    private mutating func joinSplitWalls(at corners: [PlanPoint]) {
        let measured = Set(
            measurements.map { measurement in
                switch measurement.target {
                case .side(let wall, _), .thickness(let wall): wall
                }
            })
        var candidates = walls.filter { wall in corners.contains { ($0 - wall.end).length < 1e-6 } }.map(\.id)
        while let id = candidates.popLast() {
            guard let index = walls.firstIndex(where: { $0.id == id }) else { continue }
            let wall = walls[index]
            let point = wall.end
            let others = walls.filter {
                $0.id != id && (($0.start - point).length < 1e-6 || ($0.end - point).length < 1e-6)
            }
            guard others.count == 1, let next = others.first, (next.start - point).length < 1e-6,
                next.kind == wall.kind, next.direction.dot(wall.direction) > 1 - 1e-9,
                abs(next.thickness - wall.thickness) < 1e-6, abs(next.shift - wall.shift) < 1e-6,
                abs(next.height - wall.height) < 1e-6, next.buildUp == wall.buildUp,
                !measured.contains(next.id)
            else { continue }
            walls[index].end = next.end
            walls[index].openings += next.openings.map {
                var opening = $0
                opening.center += wall.length
                return opening
            }
            walls.removeAll { $0.id == next.id }
            for room in rooms.indices { rooms[room].boundary.removeAll { $0.wall == next.id } }
            candidates.append(id)
        }
    }
}
