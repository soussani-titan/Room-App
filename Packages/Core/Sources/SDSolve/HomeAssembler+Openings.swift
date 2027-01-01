import Foundation
import SDCore

extension HomeAssembler {
    func addOpenings(from passes: [Pass], to floor: inout Floor, result: inout Result) {
        struct Seen {
            var opening: Opening
            var count: Double
        }
        var seen: [Wall.ID: [Seen]] = [:]
        for pass in passes {
            guard let room = floor.rooms.first(where: { $0.id == pass.id }) else { continue }
            let walls = room.boundary.compactMap { floor.wall($0.wall) }.filter { $0.kind == .solid }
            for scanned in pass.openings {
                func misfit(_ wall: Wall) -> Double {
                    PlanGeometry.distance(from: scanned.center, toSegment: wall.start, wall.end)
                }
                let wall = walls.filter {
                    abs($0.direction.cross(scanned.direction.normalized)) < 0.3
                        && misfit($0) < $0.thickness + 0.15
                }.min { misfit($0) < misfit($1) }
                guard let wall else {
                    result.issues.append(.openingDropped(pass.id))
                    continue
                }
                let along = wall.direction.dot(scanned.center - wall.start)
                let from = max(along - scanned.width / 2, 0)
                let to = min(along + scanned.width / 2, wall.length)
                let sill = scanned.kind == .window ? max(scanned.bottom - pass.base, 0) : 0
                let height = min(scanned.top - pass.base, wall.height) - sill
                guard to - from > 0.2, height > 0.2 else {
                    result.issues.append(.openingDropped(pass.id))
                    continue
                }
                let opening = Opening(
                    kind: scanned.kind, center: (from + to) / 2, width: to - from, height: height, sill: sill)
                // The same door, seen from the room on the other side.
                if let match = seen[wall.id]?.firstIndex(where: { other in
                    let shared =
                        min(other.opening.end, opening.end) - max(other.opening.start, opening.start)
                    return shared > 0.3 * min(other.opening.width, opening.width)
                }) {
                    seen[wall.id]![match].opening.merge(opening, weight: seen[wall.id]![match].count)
                    seen[wall.id]![match].count += 1
                } else {
                    seen[wall.id, default: []].append(Seen(opening: opening, count: 1))
                }
            }
        }
        for index in floor.walls.indices {
            let existing = floor.walls[index].openings
            var end = 0.0
            for var opening in (seen[floor.walls[index].id] ?? []).map(\.opening)
                .sorted(by: { $0.center < $1.center })
            {
                // Neighbours that touch after averaging give way to the first.
                if opening.start < end {
                    let right = opening.end
                    opening.width = right - end
                    opening.center = (right + end) / 2
                }
                guard opening.width > 0.2 else { continue }
                // Seen before from the other room, and maybe corrected by hand since.
                if existing.contains(where: { $0.start < opening.end && $0.end > opening.start }) { continue }
                floor.walls[index].openings.append(opening)
                end = opening.end
            }
        }
    }
}

extension Opening {
    fileprivate var start: Double { center - width / 2 }
    fileprivate var end: Double { center + width / 2 }

    fileprivate mutating func merge(_ other: Opening, weight: Double) {
        func average(_ a: Double, _ b: Double) -> Double { (a * weight + b) / (weight + 1) }
        center = average(center, other.center)
        width = average(width, other.width)
        height = average(height, other.height)
        sill = average(sill, other.sill)
        // A closed door is only recognised as one from some angles. Trust whoever saw it.
        if other.kind == .door || kind == .passage { kind = other.kind }
    }
}
