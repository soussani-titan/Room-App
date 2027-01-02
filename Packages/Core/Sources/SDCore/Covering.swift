import Foundation

/// What a wall, a floor or a ceiling is covered with. Sizes are real, in metres.
public struct Covering: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable, Hashable, CaseIterable {
        case paint, wallpaper, tiles, wood
        /// Narrow strips with dark gaps, on walls and ceilings.
        case slats
        case concrete, carpet
    }

    /// How light falls back from it.
    public enum Gloss: String, Codable, Sendable, Hashable, CaseIterable { case matte, satin, gloss }

    /// What each tile looks like.
    public enum Grain: String, Codable, Sendable, Hashable, CaseIterable {
        case plain, marble, terrazzo, concrete, wood, brick
    }

    public enum Layout: String, Codable, Sendable, Hashable, CaseIterable {
        case straight
        /// Every row starts half, or a third of a piece later.
        case half, third
        /// Every row starts somewhere else, like boards cut from what is left over.
        case staggered
        case herringbone
    }

    public struct Pieces: Codable, Sendable, Hashable {
        public var length: Double
        public var width: Double
        /// Grout, or the gap between slats.
        public var joint: Double
        public var layout: Layout

        public init(_ length: Double, _ width: Double, joint: Double, _ layout: Layout = .straight) {
            self.length = length
            self.width = width
            self.joint = joint
            self.layout = layout
        }
    }

    /// What is printed on wallpaper.
    public enum Motif: String, Codable, Sendable, Hashable, CaseIterable {
        case stripes, dots, checks, diamonds, scallops, leaves
    }

    public var kind: Kind
    public var tint: Tint
    /// Grout, gaps, or what is printed on wallpaper.
    public var accent: Tint?
    public var gloss: Gloss
    public var grain: Grain?
    public var pieces: Pieces?
    public var motif: Motif?
    /// How far the motif is from one figure to the next.
    public var motifSize: Double?
    /// Turned by this much, in degrees.
    public var angle: Double

    public init(
        _ kind: Kind, _ hex: UInt32, accent: UInt32? = nil, gloss: Gloss = .matte, grain: Grain? = nil,
        pieces: Pieces? = nil, motif: Motif? = nil, motifSize: Double? = nil, angle: Double = 0
    ) {
        self.kind = kind
        tint = Tint(hex)
        self.accent = accent.map { Tint($0) }
        self.gloss = gloss
        self.grain = grain
        self.pieces = pieces
        self.motif = motif
        self.motifSize = motifSize
        self.angle = angle
    }
}

/// What is on a wall: one covering from the floor to the ceiling, or another one below a height.
public struct WallCovering: Codable, Sendable, Hashable {
    /// Nil leaves it as it is.
    public var upper: Covering?
    public var lower: Covering?
    /// Of the lower part, above the finished floor.
    public var height: Double

    public init(_ upper: Covering? = nil, lower: Covering? = nil, height: Double = 1.2) {
        self.upper = upper
        self.lower = lower
        self.height = height
    }

    public var isPlain: Bool { upper == nil && lower == nil }
}

/// Something in a room that can be covered.
public struct RoomSurface: Sendable, Hashable {
    public enum Place: Sendable, Hashable {
        case wall(Room.Edge)
        case floor, ceiling
    }
    public var room: Room.ID
    public var place: Place

    public init(room: Room.ID, place: Place) {
        self.room = room
        self.place = place
    }
}

/// The surfaces of one room in a design.
public struct RoomSurfaces: Codable, Sendable, Equatable, Identifiable {
    /// A wall that differs from the others.
    public struct Accent: Codable, Sendable, Equatable {
        public var edge: Room.Edge
        public var covering: WallCovering
        public init(edge: Room.Edge, covering: WallCovering) {
            self.edge = edge
            self.covering = covering
        }
    }

    /// The room's.
    public let id: Room.ID
    public var walls: WallCovering
    public var accents: [Accent]
    public var floor: Covering?
    public var ceiling: Covering?
    public var lowered: LoweredCeiling?

    public init(
        id: Room.ID, walls: WallCovering = .init(), accents: [Accent] = [], floor: Covering? = nil,
        ceiling: Covering? = nil, lowered: LoweredCeiling? = nil
    ) {
        self.id = id
        self.walls = walls
        self.accents = accents
        self.floor = floor
        self.ceiling = ceiling
        self.lowered = lowered
    }

    public var isPlain: Bool {
        walls.isPlain && accents.isEmpty && floor == nil && ceiling == nil && lowered == nil
    }

    public func covering(of edge: Room.Edge) -> WallCovering {
        accents.first { $0.edge == edge }?.covering ?? walls
    }

    /// - Parameter covering: nil makes it like the other walls again.
    public mutating func set(_ covering: WallCovering?, of edges: [Room.Edge]) {
        accents.removeAll { edges.contains($0.edge) }
        if let covering { accents += edges.map { .init(edge: $0, covering: covering) } }
    }
}
