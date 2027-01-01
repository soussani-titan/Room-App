/// Furniture built to measure. It takes the place of the catalog's shape.
public enum Joinery: Codable, Sendable, Hashable {
    case cabinet(Cabinet)
    case worktop(Worktop)

    /// How far handles stick out in front of a cabinet's fronts. Part of the item's depth.
    public var handleDepth: Double {
        guard case .cabinet(let cabinet) = self, cabinet.handle != .none else { return 0 }
        let hasFronts = cabinet.columns.contains { $0.rows.contains { $0.fill != .open } }
        return hasFronts ? Cabinet.handleDepth : 0
    }
}

/// A case divided into columns, and each column into rows from top to bottom.
public struct Cabinet: Codable, Sendable, Hashable {
    public static let handleDepth = 0.022

    public enum Fill: String, Codable, Sendable, Hashable {
        case open, door, glassDoor, drawer
        /// Closed, and doesn't open: next to an inside corner.
        case panel
    }
    public enum Base: String, Codable, Sendable, Hashable {
        /// Hangs on the wall or stands flat on the floor.
        case none
        case plinth, legs, castors
    }
    public enum Handle: String, Codable, Sendable, Hashable { case none, knob, bar }

    public struct Column: Codable, Sendable, Hashable {
        public var width: Double
        public var rows: [Row]
        public init(_ rows: [Row], width: Double = 1) {
            self.width = width
            self.rows = rows
        }
    }

    public struct Row: Codable, Sendable, Hashable {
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
    /// Height of the plinth or the legs, which then have a finish of their own. Nil for the usual height.
    public var baseHeight: Double?
    /// Has no board on top, so that a sink can hang in it.
    public var isOpenAbove: Bool?

    public init(
        _ columns: [Column], base: Base = .plinth, handle: Handle = .bar, hasTop: Bool = false,
        hasBack: Bool = true, baseHeight: Double? = nil
    ) {
        self.baseHeight = baseHeight
        self.columns = columns
        self.base = base
        self.handle = handle
        self.hasTop = hasTop
        self.hasBack = hasBack
    }

    /// Equal columns with equal rows.
    public static func grid(
        _ columns: Int, _ rows: [Row], base: Base = .plinth, handle: Handle = .bar, hasTop: Bool = false,
        hasBack: Bool = true, baseHeight: Double? = nil
    ) -> Cabinet {
        Cabinet(
            Array(repeating: Column(rows), count: columns), base: base, handle: handle, hasTop: hasTop,
            hasBack: hasBack, baseHeight: baseHeight)
    }
}

/// A board with holes for sinks. Its height is its thickness.
public struct Worktop: Codable, Sendable, Hashable {
    /// Measured from the left end and from the back, in metres.
    public struct Hole: Codable, Sendable, Hashable {
        public var x: ClosedRange<Double>
        public var z: ClosedRange<Double>
        public init(x: ClosedRange<Double>, z: ClosedRange<Double>) {
            self.x = x
            self.z = z
        }
    }

    /// From left to right, and apart from each other.
    public var holes: [Hole]
    public init(holes: [Hole] = []) { self.holes = holes }
}
