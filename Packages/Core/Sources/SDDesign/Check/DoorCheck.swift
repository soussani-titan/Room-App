import Foundation
import SDCatalog
import SDCore
import SDPlan2D

/// Doors that hit something, and windows that are covered.
struct DoorCheck {
    let survey: Surveyor

    var findings: [Finding] {
        survey.floor.walls.flatMap { wall in
            wall.openings.filter { $0.kind == .door }.compactMap { swing(of: $0, in: wall) }
        } + windows
    }

    private func swing(of door: Opening, in wall: Wall) -> Finding? {
        let swing = door.swing ?? FloorPlan.guessedSwing(of: door, in: wall, survey.floor)
        let face = wall.faceShift(swing.opensTo, finished: true)
        let from = wall.start + wall.direction * door.range.lowerBound + face
        let to = wall.start + wall.direction * door.range.upperBound + face
        let (hinge, latch) = swing.hingeAtStart ? (from, to) : (to, from)
        let closed = (latch - hinge) / door.width
        let inward = wall.normal(swing.opensTo)
        func leaf(_ degrees: Double) -> PlanPoint {
            let angle = degrees * .pi / 180
            return hinge + (closed * cos(angle) + inward * sin(angle)) * door.width
        }
        let close = survey.bodies.filter { body in
            (body.item.position - hinge).length
                < door.width + (body.item.size.x + body.item.size.z) / 2
                && body.item.heights.lowerBound < door.height
        }
        for step in 0..<18 {
            let degrees = Double(step) * 5
            // The leaf sweeps the space between two angles.
            let sector = [hinge, leaf(degrees), leaf(degrees + 5)]
            let hit = close.first { body in
                body.solids.contains { solid in
                    solid.blocksWay && solid.heights.lowerBound < door.height
                        && Solid.overlap(sector, solid.polygon) > DesignChecker.tolerance
                }
            }
            guard let hit else { continue }
            let room = survey.floor.rooms.first {
                $0.boundary.contains(.init(wall: wall.id, side: swing.opensTo))
            }
            return Finding(
                .door, degrees < 75 ? .problem : .tight, in: room, on: survey.floor, [hit.item],
                name(of: wall), .opens(degrees: Int(degrees), hit.item.name),
                marks: [[hinge] + stride(from: 0.0, through: 90, by: 15).map(leaf)], value: degrees)
        }
        return nil
    }

    private func name(of wall: Wall) -> String {
        let rooms = survey.floor.rooms.filter { room in room.boundary.contains { $0.wall == wall.id } }
        switch rooms.count {
        case 0: return "Door"
        case 1: return "Door of \(rooms[0].name)"
        default:
            // The hallway is where you come from.
            let inner = rooms.first { $0.type != .hallway } ?? rooms[0]
            let other = rooms.first { $0.id != inner.id } ?? rooms[1]
            return "Door from \(other.name) to \(inner.name)"
        }
    }

    private var windows: [Finding] {
        survey.around.faces.flatMap { face in
            face.holes.filter { $0.opening.kind == .window }.compactMap { window -> Finding? in
                let covering = survey.bodies(in: face.room).filter { covers($0, window, face) }
                guard let first = covering.first else { return nil }
                let room = survey.floor.rooms.first { $0.id == face.room }
                let (a, b) = (
                    face.point(at: window.range.lowerBound), face.point(at: window.range.upperBound)
                )
                let depth = face.normal * 0.15
                return Finding(
                    .window, .hint, in: room, on: survey.floor, covering.map(\.item), first.item.name,
                    .plain("It stands in front of a window, so the window is hard to open and to clean."),
                    marks: [[a, b, b + depth, a + depth], first.item.footprint])
            }
        }
    }

    private func covers(_ body: Surveyor.Body, _ window: Surroundings.Hole, _ face: Surroundings.Face) -> Bool
    {
        if case .plant = body.item.shape { return false }
        guard !body.item.isLight, body.item.mount == .floor || body.item.mount == .wall,
            face.distance(to: body.item.position) - body.item.reach(along: face.normal) < 0.3
        else { return false }
        let place = face.place(of: body.item.position)
        let half = body.item.reach(along: face.direction)
        let shared = min(place + half, window.range.upperBound) - max(place - half, window.range.lowerBound)
        let top = window.opening.sill + window.opening.height
        let high =
            min(body.item.heights.upperBound, top) - max(body.item.heights.lowerBound, window.opening.sill)
        return shared > window.opening.width * 0.25 && high > window.opening.height * 0.25
    }
}
