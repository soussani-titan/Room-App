import Foundation

/// The shell of a home. Design variants will share it.
public struct Building: Codable, Sendable, Equatable {
    public var floors: [Floor]
    /// Nil until the user has said where north is.
    public var site: Site?

    public init(floors: [Floor] = [], site: Site? = nil) {
        self.floors = floors
        self.site = site
    }

    public var isEmpty: Bool { floors.allSatisfy { $0.walls.isEmpty } }
    public var roomCount: Int { floors.reduce(0) { $0 + $1.rooms.count } }
    /// Keeps what the user said about rooms that are in both buildings.
    public func adoptingRoomDetails(from other: Building) -> Building {
        let known = Dictionary(
            other.floors.flatMap(\.rooms).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result = self
        result.site = site ?? other.site
        // A plan made anew from the scans can be turned another way.
        if site == nil, let old = other.floors.lazy.compactMap(\.scanFrame).first,
            let new = floors.lazy.compactMap(\.scanFrame).first
        {
            result.site?.north += old.angle - new.angle
        }
        for floor in result.floors.indices {
            for room in result.floors[floor].rooms.indices {
                guard let old = known[result.floors[floor].rooms[room].id] else { continue }
                result.floors[floor].rooms[room].name = old.name
                result.floors[floor].rooms[room].type = old.type
                result.floors[floor].rooms[room].floorBuildUp = old.floorBuildUp
                result.floors[floor].rooms[room].ceilingBuildUp = old.ceilingBuildUp
            }
        }
        return result
    }

    /// A name for a new floor at this height that no other floor has.
    public func floorName(at elevation: Double) -> String {
        let names = Set(floors.map(\.name))
        if floors.isEmpty { return "Ground Floor" }
        if elevation < (floors.map(\.elevation).min() ?? 0), elevation < 0, !names.contains("Basement") {
            return "Basement"
        }
        var number = max(floors.count { $0.elevation < elevation && $0.elevation >= 0 }, 1)
        while names.contains("Floor \(number)") { number += 1 }
        return "Floor \(number)"
    }

    /// Floor area of all rooms indoors, in square metres.
    public var area: Double { area { !$0.type.isOutdoor } }
    /// Balconies and terraces.
    public var outdoorArea: Double { area(\.type.isOutdoor) }

    private func area(_ counts: (Room) -> Bool) -> Double {
        floors.reduce(0) { total, floor in
            total + floor.rooms.filter(counts).reduce(0) { $0 + floor.area(of: $1) }
        }
    }
}

public struct Floor: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var name: String
    /// Height of the floor surface above the lowest floor, in metres.
    public var elevation: Double
    public var walls: [Wall]
    public var rooms: [Room]
    /// Where the plan sits in the scan's AR coordinates. Nil for homes that were not scanned.
    public var scanFrame: PlanFrame?
    /// Distances measured by hand. The walls are fitted to them.
    public var measurements: [TapeMeasure]
    /// The walls before any measurement was applied, so changing one starts from the scan again.
    public var unfittedWalls: [Wall.ID: WallPosition]?

    public init(
        id: UUID = UUID(), name: String, elevation: Double = 0, walls: [Wall] = [], rooms: [Room] = [],
        scanFrame: PlanFrame? = nil, measurements: [TapeMeasure] = []
    ) {
        self.id = id
        self.name = name
        self.elevation = elevation
        self.walls = walls
        self.rooms = rooms
        self.scanFrame = scanFrame
        self.measurements = measurements
    }

    public func wall(_ id: Wall.ID) -> Wall? { walls.first { $0.id == id } }
}

/// How a dimension came to be. Anything but `.measured` is shown as an estimate.
public enum Provenance: String, Codable, Sendable {
    case scanned, calibrated, measured, manual
}

/// A wall as a reference line with thickness.
///
/// The line normally runs through the middle. Scanned faces rarely line up perfectly from one
/// room to the next, so `shift` moves the body off the line. That lets every room keep its
/// measured size while neighbouring walls still share their end points.
public struct Wall: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case solid
        /// An open boundary between two zones. Not drawn, has no thickness.
        case open
    }

    public enum Side: String, Codable, Sendable, CaseIterable {
        case positive, negative
        public var sign: Double { self == .positive ? 1 : -1 }
        public var opposite: Side { self == .positive ? .negative : .positive }
    }

    public let id: UUID
    public var kind: Kind
    public var start: PlanPoint
    public var end: PlanPoint
    public var thickness: Double
    /// How far the middle of the wall is from the line, towards the positive side.
    public var shift: Double
    public var height: Double
    /// Plaster, tile and similar still to be added on each side, in metres.
    public var buildUp: [Side: Double]
    public var openings: [Opening]
    public var provenance: Provenance

    public init(
        id: UUID = UUID(), kind: Kind = .solid, start: PlanPoint, end: PlanPoint, thickness: Double,
        shift: Double = 0, height: Double, buildUp: [Side: Double] = [:], openings: [Opening] = [],
        provenance: Provenance = .manual
    ) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.thickness = thickness
        self.shift = shift
        self.height = height
        self.buildUp = buildUp
        self.openings = openings
        self.provenance = provenance
    }

    public var length: Double { (end - start).length }
    public var direction: PlanPoint { (end - start).normalized }
    public func normal(_ side: Side) -> PlanPoint { direction.perpendicular * side.sign }

    /// Distance from the reference line to the wall's surface.
    public func faceOffset(_ side: Side, finished: Bool) -> Double {
        guard kind == .solid else { return 0 }
        return thickness / 2 + shift * side.sign + (finished ? buildUp[side] ?? 0 : 0)
    }
}

public struct Opening: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case door, window, passage }

    public let id: UUID
    public var kind: Kind
    /// Distance from the wall's start to the middle of the opening, in metres.
    public var center: Double
    public var width: Double
    public var height: Double
    /// Height of the bottom edge above the floor.
    public var sill: Double
    /// Which way a door opens. Nil when nobody has said; plans then show a guess.
    public var swing: Swing?
    /// Nil while nobody has chosen one.
    public var style: Style?

    public struct Swing: Codable, Sendable, Equatable {
        /// The hinges are at the end nearer to the wall's start.
        public var hingeAtStart: Bool
        /// The side of the wall the door opens into.
        public var opensTo: Wall.Side

        public init(hingeAtStart: Bool, opensTo: Wall.Side) {
            self.hingeAtStart = hingeAtStart
            self.opensTo = opensTo
        }
    }

    public init(
        id: UUID = UUID(), kind: Kind, center: Double, width: Double, height: Double, sill: Double = 0,
        swing: Swing? = nil
    ) {
        self.id = id
        self.kind = kind
        self.center = center
        self.width = width
        self.height = height
        self.sill = sill
        self.swing = swing
    }

    public var range: ClosedRange<Double> { (center - width / 2)...(center + width / 2) }
}

public enum RoomType: String, Codable, Sendable, CaseIterable {
    case living, kitchen, bedroom, bathroom, toilet, hallway, office, kids, laundry, storage, balcony, other

    /// Open to the sky or the front: railings instead of walls, and not part of the living area.
    public var isOutdoor: Bool { self == .balcony }
}

public struct Room: Codable, Sendable, Equatable, Identifiable {
    /// One step around the room: a wall and the side of it that faces inwards.
    public struct Edge: Codable, Sendable, Hashable {
        public var wall: Wall.ID
        public var side: Wall.Side
        public init(wall: Wall.ID, side: Wall.Side) {
            self.wall = wall
            self.side = side
        }
    }

    public let id: UUID
    public var name: String
    public var type: RoomType
    /// Walls in order around the room. The outline is computed from them, so moving a
    /// wall can never leave a room with a stale shape.
    public var boundary: [Edge]
    /// From the floor as it is today to the ceiling as it is today. Outdoors, the railing's height.
    public var ceilingHeight: Double
    public var ceilingProvenance: Provenance
    /// Screed, tiles and similar still to be added on the floor, in metres.
    public var floorBuildUp: Double
    /// Plaster or a lowered ceiling still to be added, in metres.
    public var ceilingBuildUp: Double

    public var finishedHeight: Double { ceilingHeight - floorBuildUp - ceilingBuildUp }

    public init(
        id: UUID = UUID(), name: String, type: RoomType, boundary: [Edge], ceilingHeight: Double,
        ceilingProvenance: Provenance = .manual, floorBuildUp: Double = 0, ceilingBuildUp: Double = 0
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.boundary = boundary
        self.ceilingHeight = ceilingHeight
        self.ceilingProvenance = ceilingProvenance
        self.floorBuildUp = floorBuildUp
        self.ceilingBuildUp = ceilingBuildUp
    }
}

/// Which surface a measurement refers to.
public enum SurfaceState: Sendable {
    /// The wall as scanned.
    case raw
    /// Including plaster, tile and other planned layers.
    case finished
    /// The walls' reference lines. Neighbouring rooms meet here without a gap.
    case centerline
}

extension Floor {
    /// The room's corners, computed from its walls. Empty when a wall is missing.
    public func outline(of room: Room, _ surface: SurfaceState = .raw) -> [PlanPoint] {
        let lines = faceLines(of: room, surface)
        guard lines.count > 2 else { return [] }

        var corners: [PlanPoint] = []
        func append(_ point: PlanPoint) {
            if let last = corners.last, (last - point).length < PlanGeometry.tolerance { return }
            corners.append(point)
        }
        for index in lines.indices {
            let line = lines[index]
            let next = lines[(index + 1) % lines.count]
            if let corner = line.corner(with: next) {
                append(corner)
            } else {
                // Walls in a straight line: a step when their faces differ, else one point.
                append(line.end)
                append(next.start)
            }
        }
        if let first = corners.first, let last = corners.last, corners.count > 1,
            (first - last).length < PlanGeometry.tolerance
        {
            corners.removeLast()
        }
        return PlanGeometry.removingStraightPoints(corners)
    }

    public func area(of room: Room, _ surface: SurfaceState = .raw) -> Double {
        abs(PlanGeometry.signedArea(outline(of: room, surface)))
    }

    /// Walls with a room on only one side, and the side that faces outdoors.
    public func exteriorSides() -> [Wall.ID: Wall.Side] {
        var used: [Wall.ID: Set<Wall.Side>] = [:]
        for room in rooms { for edge in room.boundary { used[edge.wall, default: []].insert(edge.side) } }
        return used.compactMapValues { sides in
            sides.count == 1 ? (sides.contains(.positive) ? .negative : .positive) : nil
        }
    }

    /// Walls between indoors and outdoors, and the side that faces outdoors. A wall behind a
    /// balcony is one of them; the balcony's railing isn't.
    public func facades() -> [Wall.ID: Wall.Side] {
        var indoors: [Wall.ID: Set<Wall.Side>] = [:]
        for room in rooms where !room.type.isOutdoor {
            for edge in room.boundary { indoors[edge.wall, default: []].insert(edge.side) }
        }
        return indoors.compactMapValues { sides in
            sides.count == 1 ? (sides.contains(.positive) ? .negative : .positive) : nil
        }
    }
}

extension Floor {
    /// The floor with only some rooms and the walls around them. Nil when none is left.
    public func keeping(_ rooms: Set<Room.ID>) -> Floor? {
        var floor = self
        floor.rooms.removeAll { !rooms.contains($0.id) }
        guard !floor.rooms.isEmpty else { return nil }
        let walls = Set(floor.rooms.flatMap(\.boundary).map(\.wall))
        floor.walls.removeAll { !walls.contains($0.id) }
        return floor
    }
}
