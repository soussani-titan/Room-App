import Foundation
import SDCatalog
import SDCore

/// What a bathroom should have.
public struct BathroomWishes: Sendable, Hashable {
    public enum Toilet: Sendable, CaseIterable { case none, standing, wallHung }
    public enum Basin: Sendable, CaseIterable { case none, washbasin, vanity }

    /// Width and depth of a shower's floor.
    public struct Tray: Sendable, Hashable {
        public let width: Double
        public let depth: Double
        public init(_ width: Double, _ depth: Double) {
            self.width = width
            self.depth = depth
        }
    }

    public var toilet = Toilet.wallHung
    /// Where the drain is already. Nil lets the planner choose.
    public var toiletWall: Room.Edge?
    public var basin = Basin.vanity
    public var basinWidth = 0.8
    public var shower: Tray? = Tray(0.9, 0.9)
    /// Length of a bathtub.
    public var tub: Double?
    public var hasMirror = true
    public var hasRadiator = true

    public init() {}

    public static let trays = [
        Tray(0.8, 0.8), Tray(0.9, 0.9), Tray(1, 0.8), Tray(1, 1), Tray(1.2, 0.8), Tray(1.2, 0.9),
        Tray(1.4, 0.9),
    ]
    public static let tubs = [1.5, 1.6, 1.7, 1.8]
    public static func basinWidths(_ basin: Basin) -> [Double] {
        basin == .vanity ? [0.5, 0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.4] : [0.4, 0.5, 0.6, 0.7]
    }

    /// What usually fits a room.
    public init(for room: Room, in floor: Floor) {
        let area = floor.area(of: room, .finished)
        if room.type == .toilet || area < 2.5 {
            basin = .washbasin
            basinWidth = 0.4
            shower = nil
            hasRadiator = false
        } else if area < 4.5 {
            basin = area < 3.2 ? .washbasin : .vanity
            basinWidth = area < 3.2 ? 0.4 : 0.6
            shower = Tray(0.8, 0.8)
        } else if area > 7 {
            basinWidth = 1.2
            shower = Tray(1.2, 0.9)
            tub = area > 9 ? 1.7 : nil
        }
    }
}

/// One way to arrange a bathroom.
public struct BathroomPlan: Sendable, Equatable {
    public enum Piece: Sendable, CaseIterable { case tub, shower, toilet, basin, mirror, radiator }

    public internal(set) var items: [PlacedItem] = []
    /// What there was no space for.
    public internal(set) var missing: [Piece] = []
    var cost = 0.0
    /// Where the pieces with pipes are, which is what makes one plan another one.
    var places: [Piece: Place] = [:]

    struct Place: Hashable {
        let wall: Room.Edge
        let isInFirstHalf: Bool
    }
}
