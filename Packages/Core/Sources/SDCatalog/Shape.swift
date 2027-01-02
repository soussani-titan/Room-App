import SDCore

/// How an item is built. The size comes separately, so one shape fits many sizes.
public enum Shape: Sendable, Hashable {
    case sofa(Sofa)
    case bed(Bed)
    case bunkBed
    case crib
    case table(Table)
    case chair(Chair)
    case officeChair
    case stool(StoolStyle)
    case bench(hasBack: Bool)
    case pouf
    case ottoman
    case cabinet(Cabinet)
    case coatRack
    case rug(isRound: Bool)
    case television(TelevisionStand)
    case lamp(Lamp)
    case plant(Plant)
    case picture(isMirror: Bool, isRound: Bool)
    case vase
    case clock
    case curtain
    case blind
    case fridge(FridgeStyle)
    case oven
    case hob(zones: Int)
    case hood
    case dishwasher
    case microwave
    case washer
    case kitchenSink(bowls: Int)
    /// Bowl and tap only, for a hole in a worktop.
    case insetSink(bowls: Int)
    case worktop(Worktop)
    case toilet(isWallHung: Bool)
    case bidet
    case washbasin(hasTap: Bool)
    case vanity(basins: Int)
    case bathtub(isFreestanding: Bool)
    case shower(ShowerFront)
    case towelRadiator
    case radiator
    case airConditioner
    case parasol
    case lounger
    case grill
    case planter
    case box

    public struct Sofa: Sendable, Hashable {
        public enum Arms: Sendable, Hashable { case none, slim, wide, round }
        public var seats: Int
        public var arms = Arms.slim
        /// Where the long seat is, as seen from the front.
        public var chaise: Side?
        public var hasTallLegs = true

        public init(seats: Int, arms: Arms = .slim, chaise: Side? = nil, hasTallLegs: Bool = true) {
            self.seats = seats
            self.arms = arms
            self.chaise = chaise
            self.hasTallLegs = hasTallLegs
        }
    }

    public enum Side: Sendable, Hashable { case left, right }

    public struct Bed: Sendable, Hashable {
        public enum Headboard: Sendable, Hashable { case none, panel, upholstered, slats }
        public var headboard: Headboard
        public var pillows: Int
        /// Drawers under the mattress instead of legs.
        public var hasDrawers: Bool

        public init(headboard: Headboard, pillows: Int, hasDrawers: Bool = false) {
            self.headboard = headboard
            self.pillows = pillows
            self.hasDrawers = hasDrawers
        }
    }

    public struct Table: Sendable, Hashable {
        public enum Top: Sendable, Hashable { case rectangle, rounded, oval }
        public enum Legs: Sendable, Hashable { case straight, splayed, pedestal, frame, trestle, block }
        public var top: Top
        public var legs: Legs
        public var hasShelf: Bool
        /// Drawers under the top, for desks and nightstands on legs.
        public var drawers: Int

        public init(top: Top, legs: Legs, hasShelf: Bool = false, drawers: Int = 0) {
            self.top = top
            self.legs = legs
            self.hasShelf = hasShelf
            self.drawers = drawers
        }
    }

    public enum Chair: Sendable, Hashable { case wood, shell, upholstered, wire, lounge, kids }
    /// Where a shower has glass. Its back is against a wall, and so is its left side in a corner.
    public enum ShowerFront: Sendable, Hashable {
        /// Glass to the front and to the right, with a door.
        case corner
        /// Between two walls: a door and a fixed part.
        case niche
        /// One fixed pane, and open beside it.
        case walkIn
    }
    /// How a screen stands. `none` is for a screen on the wall.
    public enum TelevisionStand: Sendable, Hashable { case none, feet, center }
    public enum StoolStyle: Sendable, Hashable { case low, bar, barWithBack }
    public enum FridgeStyle: Sendable, Hashable { case single, combined, sideBySide, frenchDoor }

    public typealias Cabinet = SDCore.Cabinet
    public typealias Worktop = SDCore.Worktop

    public enum Lamp: Sendable, Hashable {
        case floor, tripod, arc, table, globe
        case pendantDome, pendantGlobe, pendantDrum, bar, chandelier
        case ceilingDisc, spots, wall
    }

    public enum Plant: Sendable, Hashable { case ficus, palm, snake, succulent, hanging }
}
