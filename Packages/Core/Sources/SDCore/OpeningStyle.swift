import Foundation

extension Opening {
    /// What a door, a window or a passage looks like.
    public struct Style: Codable, Sendable, Equatable {
        public enum Leaf: String, Codable, Sendable, CaseIterable {
            case flat, grooved, panels, glassAbove, glass, grid
        }
        public enum Motion: String, Codable, Sendable, CaseIterable {
            /// Sliding doors hang in front of the wall, on the side a hinged one would open to.
            case hinged, double, sliding
        }
        public enum Bars: String, Codable, Sendable, CaseIterable {
            case none, cross, grid

            /// How many panes there are in one part of a window.
            public func count(width: Double, height: Double) -> (columns: Int, rows: Int) {
                switch self {
                case .none: (1, 1)
                case .cross: (2, 2)
                case .grid: (max(Int((width / 0.3).rounded()), 1), max(Int((height / 0.35).rounded()), 1))
                }
            }
        }

        public var leaf = Leaf.flat
        public var motion = Motion.hinged
        /// How many parts a window has next to each other.
        public var sashes = 1
        public var bars = Bars.none
        /// Of the door leaf or the window's frames.
        public var color: Finish
        /// The frame around a door or a passage. Nil for none.
        public var casing: Finish?
        public var handles: Finish
        /// The board under a window, inside. Nil for none.
        public var sill: Finish?

        public init(color: Finish, casing: Finish?, handles: Finish, sill: Finish?) {
            self.color = color
            self.casing = casing
            self.handles = handles
            self.sill = sill
        }
    }

    /// What nobody has chosen yet.
    public var standardStyle: Style {
        let (white, metal) = (Finish(.lacquer, 0xF4F2EE), Finish(.metal, 0xB8BBBE))
        switch kind {
        case .door: return Style(color: Finish(.wood, 0xC9A67C), casing: white, handles: metal, sill: nil)
        case .passage: return Style(color: white, casing: nil, handles: metal, sill: nil)
        case .window:
            var style = Style(color: white, casing: nil, handles: metal, sill: Finish(.stone, 0xECEAE5))
            style.sashes = min(max(Int((width / 0.9).rounded()), 1), 4)
            return style
        }
    }

    public var shownStyle: Style { style ?? standardStyle }

    /// How far its leaf sticks out of the wall while it opens.
    public var swingDepth: Double {
        guard kind == .door else { return 0 }
        return switch shownStyle.motion {
        case .hinged: width
        case .double: width / 2
        case .sliding: 0
        }
    }

    public var slides: Bool { kind == .door && shownStyle.motion == .sliding }
}

extension Floor {
    /// Which way a door opens. Without the user's word, doors usually open into the room, away from the
    /// hallway, against the nearer side wall.
    public func swing(of opening: Opening, in wall: Wall) -> Opening.Swing {
        if let swing = opening.swing { return swing }
        func room(_ side: Wall.Side) -> Room? {
            rooms.first { $0.boundary.contains(.init(wall: wall.id, side: side)) }
        }
        let side: Wall.Side =
            switch (room(.positive), room(.negative)) {
            case (let a?, let b?):
                (a.type == .hallway) != (b.type == .hallway) && a.type == .hallway ? .negative : .positive
            case (nil, _?): .negative
            default: .positive
            }
        // A sliding door needs free wall where a hinged one would be attached.
        let isNearStart = opening.center <= wall.length / 2
        return .init(hingeAtStart: isNearStart != (opening.shownStyle.motion == .sliding), opensTo: side)
    }
}
