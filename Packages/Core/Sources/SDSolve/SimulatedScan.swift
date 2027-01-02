import Foundation
import SDCore

/// Produces what a phone would report for a known home, with realistic faults.
///
/// Tests compare the result with the original. The Simulator, which has no camera, uses it to
/// run the scanning screens.
public struct SimulatedScan: Sendable {
    /// Whole rooms move and turn by up to this much, as tracking drifts.
    public var drift = 0.0
    public var turn = 0.0
    /// Single walls are off by up to this much.
    public var noise = 0.0
    /// The phone's starting direction decides the axes, so scans are never lined up.
    public var heading = 0.4
    public var origin: PlanPoint = [1.3, -2.1]
    public var hasFloorShape = true
    /// Furniture, in the plan's coordinates and with heights above the floor.
    public var objects: [ScannedRoom.Object] = []
    public var seed: UInt64 = 1

    public init() {}

    public func rooms(of floor: Floor) -> [ScannedRoom] {
        var random = SplitMix(state: seed)
        func spread(_ limit: Double) -> Double { limit > 0 ? .random(in: -limit...limit, using: &random) : 0 }
        return floor.rooms.map { room in
            let middle = (floor.outline(of: room).reduce(.zero, +)) / Double(max(room.boundary.count, 1))
            let offset: PlanPoint = [spread(drift), spread(drift)]
            let angle = spread(turn)
            func world(_ point: PlanPoint) -> PlanPoint {
                let moved = middle + PlanFrame.turn(point - middle, by: angle) + offset
                return PlanFrame(origin: origin, angle: heading).toWorld(moved)
            }
            func worldDirection(_ direction: PlanPoint) -> PlanPoint {
                PlanFrame.turn(direction, by: heading + angle)
            }

            let outline = floor.outline(of: room)
            var walls: [ScannedRoom.Wall] = []
            var openings: [ScannedRoom.Opening] = []
            for index in outline.indices {
                let start = outline[index]
                let end = outline[(index + 1) % outline.count]
                let direction = (end - start).normalized
                let inward = direction.perpendicular
                let error = inward * spread(noise)
                // Stretches of this side that stand on a solid wall, joined where they touch.
                var solid: [(from: Double, to: Double, height: Double)] = []
                for edge in room.boundary {
                    guard let wall = floor.wall(edge.wall), wall.kind == .solid,
                        abs(wall.direction.cross(direction)) < 1e-6,
                        abs(inward.dot(start - wall.start) - wall.faceOffset(edge.side, finished: false))
                            < 1e-6
                    else { continue }
                    let a = direction.dot(wall.start - start)
                    let b = direction.dot(wall.end - start)
                    solid.append((max(min(a, b), 0), min(max(a, b), (end - start).length), wall.height))
                    for opening in wall.openings {
                        let center = wall.start + wall.direction * opening.center
                        openings.append(
                            ScannedRoom.Opening(
                                kind: opening.kind,
                                center: world(start + direction * direction.dot(center - start) + error),
                                direction: worldDirection(direction), width: opening.width + spread(noise),
                                bottom: floor.elevation + opening.sill,
                                top: floor.elevation + opening.sill + opening.height))
                    }
                }
                solid.sort { $0.from < $1.from }
                var joined: [(from: Double, to: Double, height: Double)] = []
                for part in solid {
                    if let last = joined.last, part.from - last.to < 0.35 {
                        joined[joined.count - 1].to = max(last.to, part.to)
                    } else {
                        joined.append(part)
                    }
                }
                walls += joined.map { part in
                    ScannedRoom.Wall(
                        start: world(start + direction * part.from + error),
                        end: world(start + direction * part.to + error), bottom: floor.elevation,
                        top: floor.elevation + part.height)
                }
            }
            let furniture = objects.filter { PlanGeometry.contains(outline, $0.center) }.map { object in
                var object = object
                object.center = world(object.center)
                object.direction = worldDirection(object.direction)
                object.bottom += floor.elevation
                return object
            }
            return ScannedRoom(
                id: room.id, walls: walls, openings: openings, objects: furniture,
                floor: hasFloorShape ? outline.map(world) : [],
                suggestedType: room.type)
        }
    }

    private struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }
}
