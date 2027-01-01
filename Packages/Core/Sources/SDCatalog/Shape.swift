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
    case toilet(isWallHung: Bool)
    case bidet
    case washbasin(hasTap: Bool)
    case vanity(basins: Int)
    case bathtub(isFreestanding: Bool)
    case shower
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
    /// How a screen stands. `none` is for a screen on the wall.
    public enum TelevisionStand: Sendable, Hashable { case none, feet, center }
    public enum StoolStyle: Sendable, Hashable { case low, bar, barWithBack }
    public enum FridgeStyle: Sendable, Hashable { case single, combined, sideBySide, frenchDoor }

    /// A case divided into columns, and each column into rows from top to bottom.
    public struct Cabinet: Sendable, Hashable {
        public enum Fill: Sendable, Hashable { case open, door, glassDoor, drawer }
        public enum Base: Sendable, Hashable {
            /// Hangs on the wall or stands flat on the floor.
            case none
            case plinth, legs, castors
        }
        public enum Handle: Sendable, Hashable { case none, knob, bar }

        public struct Column: Sendable, Hashable {
            public var width: Double
            public var rows: [Row]
            public init(_ rows: [Row], width: Double = 1) {
                self.width = width
                self.rows = rows
            }
        }

        public struct Row: Sendable, Hashable {
            public var fill: Fill
            /// Share of the height, compared with the other rows.
            public var height: Double
            public init(_ fill: Fill, _ height: Double = 1) {
                self.fill = fill
                self.height = height
            }
        }

        public var columns: [Column]
        public var base: Base
        public var handle: Handle
        /// A separate top that stands out a little.
        public var hasTop: Bool
        /// Without a back, an open case can divide a room.
        public var hasBack: Bool

        public init(
            _ columns: [Column], base: Base = .plinth, handle: Handle = .bar, hasTop: Bool = false,
            hasBack: Bool = true
        ) {
            self.columns = columns
            self.base = base
            self.handle = handle
            self.hasTop = hasTop
            self.hasBack = hasBack
        }

        /// Equal columns with equal rows.
        public static func grid(
            _ columns: Int, _ rows: [Row], base: Base = .plinth, handle: Handle = .bar, hasTop: Bool = false,
            hasBack: Bool = true
        ) -> Cabinet {
            Cabinet(
                Array(repeating: Column(rows), count: columns), base: base, handle: handle, hasTop: hasTop,
                hasBack: hasBack)
        }
    }

    public enum Lamp: Sendable, Hashable {
        case floor, tripod, arc, table, globe
        case pendantDome, pendantGlobe, pendantDrum, bar, chandelier
        case ceilingDisc, spots, wall
    }

    public enum Plant: Sendable, Hashable { case ficus, palm, snake, succulent, hanging }
}
