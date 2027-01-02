import Foundation
import SDCatalog
import SDCore

/// Finds the place someone means when an item comes near a wall or other furniture.
public struct ItemSnapper: Sendable {
    /// Free space between a wall and what stands against it.
    public var gap = 0.0
    /// Away from everything, distances to walls are multiples of this.
    public var grid = 0.05
    public let around: Surroundings
    private let rooms: [PlacedItem.ID: Room.ID]

    /// A line that two things share.
    public struct Guide: Sendable, Equatable {
        public let from: PlanPoint
        public let to: PlanPoint
    }

    public struct Result: Sendable {
        public var item: PlacedItem
        public var guides: [Guide] = []
        public var isSnapped = false
    }

    /// A reason to move along one direction.
    private struct Pull {
        let direction: PlanPoint
        let distance: Double
        /// It would stand in a wall otherwise.
        var isForced = false
        /// Lower wins.
        let cost: Double
        var guide: Guide?
    }

    public init(_ surroundings: Surroundings) {
        around = surroundings
        rooms = (surroundings.items + surroundings.connections).reduce(into: [:]) {
            $0[$1.id] = surroundings.room(at: $1.position)?.id
        }
    }

    /// - Parameters:
    ///   - item: with the position the finger asks for.
    ///   - hugsWalls: turns its back to whatever wall is near.
    ///   - reach: how far it jumps, in metres.
    public func snap(_ item: PlacedItem, hugsWalls: Bool, reach: Double) -> Result {
        if item.mount == .wall { return hang(item, reach) }
        var result = Result(item: item)
        if hugsWalls, let face = around.nearestFace(to: item.position, within: item.size.z / 2 + 0.35) {
            result.item.angle = face.angle
        }
        var fixed: [PlanPoint] = []
        for _ in 0..<2 {
            let pulls = pulls(on: result.item, reach).filter { pull in
                fixed.allSatisfy { abs($0.cross(pull.direction)) > 0.1 }
            }
            guard let best = Self.best(pulls) else { break }
            // The second pull must not undo the first.
            let step = fixed.first?.perpendicular ?? best.direction
            result.item.position += step * (best.distance / best.direction.dot(step))
            fixed.append(best.direction)
            note(best, in: &result)
        }
        roundDistances(of: &result.item, fixed)
        result.item = around.settled(result.item)
        return result
    }

    /// Moves an item out of the walls of its room, for example after turning it.
    public func pushedOut(_ item: PlacedItem) -> PlacedItem {
        guard item.mount != .wall else { return item }
        var snapper = self
        snapper.grid = 0
        return snapper.snap(item, hugsWalls: false, reach: 0).item
    }

    private static func best(_ pulls: [Pull]) -> Pull? {
        pulls.min { ($0.isForced ? 0 : 1, $0.cost) < ($1.isForced ? 0 : 1, $1.cost) }
    }

    private func note(_ pull: Pull, in result: inout Result) {
        result.isSnapped = true
        if let guide = pull.guide { result.guides.append(guide) }
    }

    /// Puts an item on the nearest wall.
    private func hang(_ item: PlacedItem, _ reach: Double) -> Result {
        var result = Result(item: item)
        guard let face = around.nearestFace(to: item.position) else { return result }
        func put(at place: Double) {
            let half = min(item.size.x, face.range.upperBound - face.range.lowerBound) / 2
            let inside = min(max(place, face.range.lowerBound + half), face.range.upperBound - half)
            result.item.position = face.point(at: inside) + face.normal * (item.size.z / 2)
        }
        result.item.angle = face.angle
        put(at: face.place(of: item.position))
        let pulls = pulls(on: result.item, reach).filter { abs($0.direction.dot(face.normal)) < 0.01 }
        if let best = Self.best(pulls) {
            put(at: face.place(of: result.item.position + best.direction * best.distance))
            note(best, in: &result)
        } else if grid > 0 {
            let edge = face.place(of: result.item.position) - item.size.x / 2 - face.range.lowerBound
            put(at: face.place(of: result.item.position) + (edge / grid).rounded() * grid - edge)
        }
        result.item = around.settled(result.item)
        return result
    }

    private func roundDistances(of item: inout PlacedItem, _ fixed: [PlanPoint]) {
        guard fixed.count < 2, grid > 0 else { return }
        let base = fixed.first?.perpendicular ?? item.along
        let faces = around.faces(of: around.room(at: item.position)?.id)
        for direction in fixed.isEmpty ? [base, base.perpendicular] : [base] {
            let reach = item.reach(along: direction)
            let wall = faces.filter { abs($0.normal.cross(direction)) < 0.01 }
                .min { $0.distance(to: item.position) < $1.distance(to: item.position) }
            if let wall {
                let distance = wall.distance(to: item.position) - reach
                item.position += wall.normal * ((distance / grid).rounded() * grid - distance)
            } else {
                let place = direction.dot(item.position)
                item.position += direction * ((place / 0.01).rounded() * 0.01 - place)
            }
        }
    }

    // MARK: Pulls

    private func pulls(on item: PlacedItem, _ reach: Double) -> [Pull] {
        let room = around.room(at: item.position)?.id
        let faces = around.faces(of: room)
        var pulls = faces.flatMap { self.pulls(of: $0, on: item, reach) }
        pulls += middles(of: faces, item, reach)
        let others = around.items + (item.isConnection ? around.connections : [])
        for other in others where rooms[other.id] == room {
            // Only what is turned the same way has edges to line up with.
            guard abs(sin(2 * (other.angle - item.angle))) < 0.03 else { continue }
            for direction in [other.along, other.front] {
                pulls += self.pulls(of: other, on: item, direction, reach)
            }
        }
        return pulls
    }

    private func pulls(of face: Surroundings.Face, on item: PlacedItem, _ reach: Double) -> [Pull] {
        var pulls: [Pull] = []
        let (place, half) = (face.place(of: item.position), item.reach(along: face.direction))
        guard place + half > face.range.lowerBound + 0.01, place - half < face.range.upperBound - 0.01,
            face.distance(to: item.position) > 0
        else { return [] }
        let distance = face.distance(to: item.position) - item.reach(along: face.normal)
        let space = item.mount == .wall || distance > gap + reach ? 0 : gap
        if distance < space + reach {
            pulls.append(
                Pull(
                    direction: face.normal, distance: space - distance, isForced: distance < -1e-6,
                    cost: abs(space - distance)))
        }
        if distance < 0.4 {
            for hole in face.holes where abs(hole.center - place) < reach {
                let middle = face.point(at: hole.center)
                pulls.append(
                    Pull(
                        direction: face.direction, distance: hole.center - place,
                        cost: abs(hole.center - place) * 1.2,
                        guide: Guide(
                            from: middle,
                            to: middle + face.normal * (distance + 2 * item.reach(along: face.normal)))))
            }
        }
        return pulls
    }

    /// The middle between two opposite walls.
    private func middles(of faces: [Surroundings.Face], _ item: PlacedItem, _ reach: Double) -> [Pull] {
        func isBeside(_ face: Surroundings.Face) -> Bool {
            face.range.contains(face.place(of: item.position)) && face.distance(to: item.position) > 0
        }
        return faces.indices.flatMap { first in
            faces[(first + 1)...].compactMap { other -> Pull? in
                let face = faces[first]
                guard face.normal.dot(other.normal) < -0.999, isBeside(face), isBeside(other) else {
                    return nil
                }
                let (a, b) = (face.distance(to: item.position), other.distance(to: item.position))
                guard abs(b - a) / 2 < reach else { return nil }
                let middle = item.position + face.normal * ((b - a) / 2)
                let half = face.direction * (item.reach(along: face.direction) + 0.4)
                return Pull(
                    direction: face.normal, distance: (b - a) / 2, cost: abs(b - a) * 0.75 + 0.02,
                    guide: Guide(from: middle - half, to: middle + half))
            }
        }
    }

    private func pulls(
        of other: PlacedItem, on item: PlacedItem, _ direction: PlanPoint, _ reach: Double
    ) -> [Pull] {
        let across = direction.perpendicular
        let offset = direction.dot(item.position - other.position)
        let (own, its) = (item.reach(along: direction), other.reach(along: direction))
        let aside = across.dot(item.position - other.position)
        let between = abs(aside) - item.reach(along: across) - other.reach(along: across)
        var pulls: [Pull] = []

        let meets =
            item.heights.lowerBound < other.heights.upperBound - 0.01
            && other.heights.lowerBound < item.heights.upperBound - 0.01
        let isSolid = ![item, other].contains {
            $0.catalogItem?.isRug == true || $0.catalogItem?.isBuiltIn == true || $0.isConnection
        }
        if meets, isSolid, between < -0.01 {
            let distance = abs(offset) - own - its
            if abs(distance) < reach {
                pulls.append(
                    Pull(
                        direction: direction, distance: offset < 0 ? distance : -distance,
                        cost: abs(distance) + 0.01))
            }
        }
        /// A line along `across` through both, at a distance from the other item's middle.
        func guide(_ shift: Double) -> Guide {
            let line = other.position + direction * shift
            let (a, b) = (other.reach(along: across), item.reach(along: across))
            let ends = [-a, a, aside - b, aside + b]
            return Guide(from: line + across * ends.min()!, to: line + across * ends.max()!)
        }
        if between < 2.5, abs(offset) < reach {
            pulls.append(
                Pull(
                    direction: direction, distance: -offset, cost: abs(offset) * 1.5 + 0.02, guide: guide(0)))
        }
        if between < 0.8 {
            for side in [-1.0, 1] {
                let distance = side * (its - own) - offset
                guard abs(distance) < reach else { continue }
                pulls.append(
                    Pull(
                        direction: direction, distance: distance, cost: abs(distance) * 1.5 + 0.025,
                        guide: guide(side * its)))
            }
        }
        return pulls
    }
}
