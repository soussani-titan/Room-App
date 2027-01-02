import Foundation
import SDCore

/// How much light there is in every room, from outside and from lamps.
///
/// Light that has bounced around is the same everywhere in a room, and passes on through doors.
/// That is rough, but it makes a room with a small window darker than one with a large one, which is
/// what a design needs to know. Nothing stands in front of the windows, and every door is open.
public struct HomeLight: Sendable, Equatable {
    /// Of walls, ceilings and floors together.
    static let reflectance = 0.5
    /// What a window with its frames lets through.
    static let transmittance = 0.6

    /// What a metre of LED strip in a ceiling sends into the room, in lumens. About half gets lost.
    public static let strip = 500.0

    public let lamps: [Lamp]
    /// Lumens of light without a lamp one can see, from strips in lowered ceilings.
    private var hidden: [Room.ID: Double] = [:]
    private var spaces: [Room.ID: Space] = [:]
    private var order: [Room.ID] = []

    private struct Space: Equatable {
        /// Of all its surfaces.
        var area = 0.0
        var windows: [Window] = []
        /// Ways to other rooms, in square metres.
        var doors: [Room.ID: Double] = [:]
    }

    private struct Window: Equatable {
        let area: Double
        let outward: PlanPoint
    }

    public init(_ building: Building, _ items: [PlacedItem], _ surfaces: [RoomSurfaces] = []) {
        var hidden: [Room.ID: Double] = [:]
        for shape in building.floors.flatMap({ $0.loweredShapes(surfaces) }) {
            let hasStrip = surfaces.contains { $0.id == shape.room && $0.lowered?.strip != nil }
            if hasStrip, shape.edgeLength > 1 { hidden[shape.room] = shape.edgeLength * Self.strip }
        }
        lamps = Lamp.all(in: building, items, glowing: Set(hidden.keys))
        self.hidden = hidden
        for floor in building.floors { add(floor) }
    }

    private mutating func add(_ floor: Floor) {
        for room in floor.rooms where !room.type.isOutdoor {
            let outline = floor.outline(of: room, .finished)
            let around = zip(outline, outline.dropFirst() + outline.prefix(1)).reduce(0) {
                $0 + ($1.1 - $1.0).length
            }
            let ground = abs(PlanGeometry.signedArea(outline))
            guard ground > 0.1 else { continue }
            spaces[room.id] = Space(area: 2 * ground + around * room.finishedHeight)
            order.append(room.id)
        }
        let facades = floor.facades()
        for wall in floor.walls {
            let rooms = [Wall.Side.positive, .negative].compactMap { side in
                floor.rooms.first { $0.boundary.contains(.init(wall: wall.id, side: side)) }?.id
            }
            if let outside = facades[wall.id] {
                let normal = wall.normal(outside)
                for room in rooms where spaces[room] != nil {
                    spaces[room]?.windows += wall.openings.compactMap { opening in
                        let glass = opening.glass
                        return glass > 0 ? Window(area: glass, outward: normal) : nil
                    }
                }
            } else if rooms.count == 2, spaces[rooms[0]] != nil, spaces[rooms[1]] != nil {
                let way =
                    wall.kind == .open
                    ? wall.length * wall.height
                    : wall.openings.filter { $0.kind != .window }.reduce(0) { $0 + $1.width * $1.height }
                guard way > 0, rooms[0] != rooms[1] else { continue }
                spaces[rooms[0]]?.doors[rooms[1], default: 0] += way
                spaces[rooms[1]]?.doors[rooms[0], default: 0] += way
            }
        }
    }

    /// Lux on an average surface of every room, when this many lumens come into it.
    private func spread(_ flux: [Room.ID: Double]) -> [Room.ID: Double] {
        var level: [Room.ID: Double] = [:]
        // Every step passes light one room further. Twenty are plenty for a home.
        for _ in 0..<20 {
            for id in order {
                guard let space = spaces[id] else { continue }
                var (gain, loss) = (flux[id] ?? 0, space.area * (1 - Self.reflectance))
                for (other, way) in space.doors.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
                    gain += way * (level[other] ?? 0)
                    loss += way
                }
                level[id] = gain / loss
            }
        }
        return level
    }

    /// Average lux on the surfaces of every room.
    public struct Levels: Sendable, Equatable {
        /// From the sky and the sun, after bouncing.
        public internal(set) var day: [Room.ID: Double]
        /// From lamps, straight and after bouncing.
        public internal(set) var lamps: [Room.ID: Double]
        public let outdoors: Double
    }

    /// - Parameter north: as in ``Site``.
    public func levels(_ sky: Sky, north: Double, lampsOn: Bool) -> Levels {
        let way = sky.sun.direction(north: north)
        let sunOnPlan: PlanPoint = [way.x, way.z]
        // A window sees half of the sky, and the ground, which gives back a fifth.
        let upright = (sky.diffuse + 0.2 * sky.total) / 2
        let day = spaces.mapValues { space in
            space.windows.reduce(0) { sum, window in
                // What comes straight from the sun falls on one spot first. Only the rest goes around.
                let sun = sky.direct * max(window.outward.dot(sunOnPlan), 0) * Self.reflectance
                return sum + window.area * Self.transmittance * (upright + sun)
            }
        }
        var bulbs: [Room.ID: Double] = [:]
        if lampsOn {
            bulbs = hidden
            for lamp in lamps { if let room = lamp.room { bulbs[room, default: 0] += lamp.lumens } }
        }
        return Levels(day: spread(day), lamps: spread(bulbs), outdoors: sky.total)
    }

    /// Average lux before any light has bounced.
    func firstHit(_ lumens: Double, in room: Room.ID) -> Double {
        spaces[room].map { lumens / $0.area } ?? 0
    }

    /// Rooms one looks into without a wall in between: a kitchen open to the living room.
    public func openTo(_ room: Room.ID) -> Set<Room.ID> {
        var found: Set<Room.ID> = [room]
        var new = [room]
        while let next = new.popLast() {
            for (other, way) in spaces[next]?.doors ?? [:] where way > 3 && found.insert(other).inserted {
                new.append(other)
            }
        }
        return found
    }
}

extension Opening {
    /// Square metres of glass.
    var glass: Double {
        switch kind {
        case .window: return width * height
        case .passage: return width * height
        case .door:
            return switch shownStyle.leaf {
            case .glass, .grid: width * height * 0.8
            case .glassAbove: width * height * 0.35
            case .flat, .grooved, .panels: 0
            }
        }
    }
}
