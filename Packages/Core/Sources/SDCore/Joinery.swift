/// Furniture built to measure. It takes the place of the catalog's shape.
public enum Joinery: Codable, Sendable, Hashable {
    case cabinet(Cabinet)
    case worktop(Worktop)
    case stairs(Stairs)

    /// How far handles stick out in front of a cabinet's fronts. Part of the item's depth.
    public var handleDepth: Double {
        guard case .cabinet(let cabinet) = self else { return 0 }
        return cabinet.hasHandles ? Cabinet.handleDepth : 0
    }
}

/// A case divided into columns, and each column into rows from top to bottom.
public struct Cabinet: Codable, Sendable, Hashable {
    public static let handleDepth = 0.022

    public enum Fill: String, Codable, Sendable, Hashable {
        case open, door, glassDoor, drawer
        /// Closed, and doesn't open: next to an inside corner.
        case panel
        /// Open, with a rod for clothes.
        case rail
        /// Nothing at all, not even a bottom: where the legs go under a desk. Only as the lowest row.
        case space

        /// Closed at the front.
        public var hasFront: Bool {
            switch self {
            case .door, .glassDoor, .drawer, .panel: true
            case .open, .rail, .space: false
            }
        }
    }
    /// Doors in front of everything, as on a wardrobe.
    public enum Doors: String, Codable, Sendable, Hashable, CaseIterable { case hinged, sliding }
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

        /// Open down to the floor.
        public var hasSpace: Bool { rows.last?.fill == .space }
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

    /// Which compartment: columns count from the left, rows from the top.
    public struct Cell: Sendable, Hashable {
        public var column: Int
        public var row: Int
        public init(column: Int, row: Int) {
            self.column = column
            self.row = row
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
    public var doors: Doors?
    /// Shown without its doors, to see what is inside.
    public var isShownOpen: Bool?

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

    /// Handles that stick out in front. Sliding doors have a groove instead.
    public var hasHandles: Bool {
        guard handle != .none else { return false }
        if let doors { return doors == .hinged }
        return columns.contains { $0.rows.contains { $0.fill.hasFront } }
    }

    /// Space in front of the case that the doors need.
    public var doorDepth: Double {
        switch doors {
        case .hinged: 0.018
        case .sliding: 0.06
        case nil: columns.contains { $0.rows.contains { $0.fill.hasFront } } ? 0.018 : 0
        }
    }

    /// Height of the plinth or the legs of a cabinet this high.
    public func standHeight(_ height: Double) -> Double {
        let usual =
            switch base {
            case .none: 0.0
            case .plinth: min(height * 0.08, 0.08)
            case .legs: min(height * 0.28, 0.15)
            case .castors: 0.055
            }
        return min(baseHeight ?? usual, height * 0.5)
    }

    /// Thickness of a separate top.
    public static let topThickness = 0.025

    /// How many leaves close a column of this width.
    public static func leaves(_ width: Double) -> Int { width > 0.62 ? 2 : 1 }
    /// How many sliding doors a cabinet of this width has.
    public static func slidingDoors(_ width: Double) -> Int { max(Int((width / 0.95).rounded()), 2) }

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
