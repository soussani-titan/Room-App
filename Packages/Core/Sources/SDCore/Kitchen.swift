import Foundation

/// A fitted kitchen as its maker would plan it: rows of cabinets along walls or standing free.
///
/// Its pieces are ordinary furniture with the kitchen's `id` as their group. This plan is kept
/// to change the kitchen later.
public struct Kitchen: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var floor: Floor.ID
    public var room: Room.ID
    public var wishes: Wishes
    public var style: Style
    public var runs: [Run]

    public init(
        id: UUID = UUID(), floor: Floor.ID, room: Room.ID, wishes: Wishes = .init(), style: Style = .init(),
        runs: [Run] = []
    ) {
        self.id = id
        self.floor = floor
        self.room = room
        self.wishes = wishes
        self.style = style
        self.runs = runs
    }

    /// A straight row of cabinets.
    public struct Run: Codable, Sendable, Equatable {
        public enum Place: Codable, Sendable, Equatable {
            case wall(Room.Edge)
            /// The line the backs stand on. Fronts look to the positive side of its direction.
            case free(start: PlanPoint, direction: PlanPoint)
        }

        public var place: Place
        /// Distance from the line's start to the first unit.
        public var start: Double
        /// From left to right as seen from the front, without gaps between them.
        public var lower: [Unit]
        /// Above the worktop, and where the first of them starts.
        public var upper: [Unit]
        public var upperStart: Double

        public init(place: Place, start: Double, lower: [Unit], upper: [Unit] = []) {
            upperStart = start
            self.place = place
            self.start = start
            self.lower = lower
            self.upper = upper
        }

        public var isFree: Bool { if case .free = place { true } else { false } }
        public var length: Double { lower.reduce(0) { $0 + $1.width } }
    }

    /// Something with a width in a row.
    public struct Unit: Codable, Sendable, Equatable {
        public enum Kind: Codable, Sendable, Hashable {
            case doors, drawers, open
            /// Only part of it can be reached: the rest is behind the other row.
            case corner(hidden: Double, atStart: Bool)
            case sink
            case hob(hasOven: Bool)
            case dishwasher(isBuiltIn: Bool)
            case washer
            // From the floor to the top of the wall cabinets
            case pantry, ovenTower
            case fridge(isBuiltIn: Bool)
            // Above the worktop
            case wallDoors, wallGlass, wallOpen, hood
            // A board that closes a remainder
            case filler
            case gap
        }

        public var kind: Kind
        /// Whole millimetres.
        public var width: Double

        public init(_ kind: Kind, _ width: Double) {
            self.kind = kind
            self.width = (width * 1000).rounded() / 1000
        }
    }

    public struct Wishes: Codable, Sendable, Equatable {
        public enum Appliance: String, Codable, Sendable, CaseIterable { case none, builtIn, freestanding }
        public enum Oven: String, Codable, Sendable, CaseIterable { case none, underHob, tower }

        public enum Extra: String, Codable, Sendable, CaseIterable { case none, peninsula, island }

        public var fridge = Appliance.builtIn
        public var dishwasher = Appliance.builtIn
        public var oven = Oven.underHob
        public var hasWasher = false
        public var hasPantry = false
        public var hasHood = true
        public var hasWallUnits = true
        public var extra = Extra.none
        public init() {}
    }

    public struct Style: Codable, Sendable, Equatable {
        public enum Backsplash: String, Codable, Sendable, CaseIterable { case none, low, full }

        public var fronts = Finish(.lacquer, 0x8C9A86)
        public var bodies = Finish(.lacquer, 0xF1F0EC)
        public var worktop = Finish(.wood, 0xC9A67C)
        public var backsplash = Finish(.ceramic, 0xF6F6F4)
        public var handle = Cabinet.Handle.bar
        public var handles = Finish(.metal, 0x2A2B2D)
        public var splash = Backsplash.full

        /// From the floor to the top of the worktop.
        public var counterHeight = 0.9
        public var worktopThickness = 0.04
        /// How far the worktop reaches past the fronts.
        public var overhang = 0.02
        /// Of the cabinets with their fronts.
        public var depth = 0.6
        public var plinth = 0.1
        /// Between the worktop and the wall cabinets.
        public var clearance = 0.55
        public var wallHeight = 0.72
        public var wallDepth = 0.35
        /// How far a worktop reaches past the backs of a row that stands free, to sit at.
        public var seating = 0.3
        public init() {}

        public var wallBottom: Double { counterHeight + clearance }
        /// Tall cabinets end level with the wall cabinets.
        public var tallHeight: Double { wallBottom + wallHeight }
    }
}

extension Kitchen.Unit.Kind {
    /// Takes the place of the worktop and everything above it.
    public var isTall: Bool {
        switch self {
        case .pantry, .ovenTower, .fridge: true
        default: false
        }
    }

    /// Stands under a worktop.
    public var hasWorktop: Bool {
        switch self {
        case .doors, .drawers, .open, .corner, .sink, .hob, .dishwasher, .washer, .filler: true
        default: false
        }
    }

    public var isAppliance: Bool {
        switch self {
        case .sink, .hob, .dishwasher, .washer, .ovenTower, .fridge, .hood: true
        default: false
        }
    }
}
