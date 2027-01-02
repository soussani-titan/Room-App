import Foundation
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
    case stairs(Stairs)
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
    case piano(PianoStyle)
    case fireplace
    /// Where a wire or a pipe ends, with several inserts in one frame.
    case connection(Connection, count: Int)
    /// Oven and hob in one, on the floor.
    case cooker(zones: Int)
    case waterHeater
    case gadget(Gadget)
    case sport(Sport)
    case highChair
    case pet(Pet)
    case ornament(Ornament)
    case box
    /// Somebody's own 3D model. See `OwnPiece`.
    case own(UUID)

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

    public enum PianoStyle: Sendable, Hashable { case upright, grand, digital }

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
        /// Several small globes on one plate, a glowing ring on wires, and a flat panel.
        case cluster, ring, panel
        case fan
        /// A tube on the wall that shines up and down, a bar over a picture or a mirror, and a strip of
        /// LEDs to stick on.
        case upDown, overPicture, strip
    }

    public enum Gadget: Sendable, Hashable {
        case kettle, toaster, coffeeMachine, mixer, computer, projector, projectorScreen, speakerSmall,
            chestFreezer
    }

    public enum Sport: Sendable, Hashable {
        case treadmill, bike, rower, weightBench, dumbbells, poolTable, tableTennis, swing
    }

    public enum Pet: Sendable, Hashable { case bed, catTree, aquarium }

    public enum Ornament: Sendable, Hashable {
        case books, candles, basket, cushion, gallery, tree, fireBowl
    }

    public enum Plant: Sendable, Hashable { case ficus, palm, snake, succulent, hanging }
}

extension Shape {
    /// The lid of a grand piano from above, around its middle: straight on the side of the low notes,
    /// with the keys at the front.
    public static func grandPiano(_ w: Double, _ d: Double) -> [SIMD2<Double>] {
        func point(_ x: Double, _ y: Double) -> SIMD2<Double> { [(x - 0.5) * w, (y - 0.5) * d] }
        /// From the corner behind the keys along the curved side to the tail.
        let side = (0...12).map { step -> SIMD2<Double> in
            let t = Double(step) / 12
            let bend = t * t * (3 - 2 * t)
            return point(1 - 0.48 * bend, 0.68 - 0.52 * t)
        }
        let tail = (1...8).map { step -> SIMD2<Double> in
            let angle = Double(step) / 8 * .pi / 2
            return point(0.26 + 0.26 * cos(angle), 0.16 - 0.16 * sin(angle))
        }
        return [point(0, 0.06), point(0, 1), point(1, 1)].reversed() + side + tail + [point(0.05, 0)]
    }
}
