import Foundation
import SDCore

/// Kinds of furniture that are built to measure, and how they start out.
public enum BuiltIn: String, Sendable, CaseIterable, Identifiable {
    case wardrobe, slidingWardrobe, openCloset, shelves, mediaWall, sideboard, desk
    public var id: String { rawValue }

    public var catalogID: String { "built-" + rawValue }

    public init?(catalogID: String) {
        guard let kind = Self.allCases.first(where: { $0.catalogID == catalogID }) else { return nil }
        self = kind
    }

    /// Width, height and depth. A height of nil goes up to the ceiling.
    public var usual: (width: Double, height: Double?, depth: Double) {
        switch self {
        case .wardrobe: (2, nil, 0.6)
        case .slidingWardrobe: (2.4, nil, 0.68)
        case .openCloset: (2, 2.2, 0.55)
        case .shelves: (2.4, nil, 0.32)
        case .mediaWall: (3.2, nil, 0.42)
        case .sideboard: (1.8, 0.78, 0.45)
        case .desk: (1.6, 0.74, 0.65)
        }
    }

    /// Ways to divide a column.
    public enum Inside: String, Sendable, CaseIterable {
        case shelves, drawersBelow, hanging, doubleHanging, hangingOverDrawers, leftOpen

        /// From top to bottom, in metres for a height of `height`.
        public func rows(_ height: Double) -> [Cabinet.Row] {
            func shelves(_ space: Double) -> [Cabinet.Row] {
                let count = max(Int((space / 0.36).rounded()), 1)
                return Array(repeating: .init(.open, space / Double(count)), count: count)
            }
            func drawers(_ count: Int) -> [Cabinet.Row] {
                Array(repeating: .init(.drawer, 0.2), count: count)
            }
            switch self {
            case .shelves: return shelves(height)
            case .drawersBelow:
                let count = height < 1 ? 1 : 3
                return shelves(max(height - Double(count) * 0.2, 0.2)) + drawers(count)
            case .hanging:
                // Long coats need 1.5 m.
                return height > 1.9
                    ? [.init(.open, height - 1.6), .init(.rail, 1.6)] : [.init(.rail, height)]
            case .doubleHanging:
                return height > 2.2
                    ? [.init(.open, height - 2), .init(.rail, 1), .init(.rail, 1)]
                    : [.init(.rail, height / 2), .init(.rail, height / 2)]
            case .hangingOverDrawers:
                let rail = min(1.1, height * 0.55)
                let count = max(Int((height - rail) / 0.3), 1)
                let used = rail + Double(min(count, 3)) * 0.2
                return (height - used > 0.15 ? [.init(.open, height - used)] : [])
                    + [.init(.rail, rail)] + drawers(min(count, 3))
            case .leftOpen: return [.init(.open, height)]
            }
        }
    }

    /// A good inside for the given size, without handles in its depth.
    public func cabinet(_ size: SIMD3<Double>) -> Cabinet {
        switch self {
        case .wardrobe, .slidingWardrobe: return wardrobe(size)
        case .openCloset:
            var cabinet = wardrobe(size)
            cabinet.doors = nil
            return cabinet
        case .shelves:
            let count = max(Int((size.x / 0.85).rounded(.up)), 1)
            return Cabinet.grid(count, Inside.shelves.rows(size.y - 0.08), base: .plinth, handle: .none)
        case .mediaWall: return mediaWall(size)
        case .sideboard:
            let count = max(Int((size.x / 0.6).rounded()), 1)
            return Cabinet.grid(count, [.init(.door)], base: .legs, handle: .none, hasTop: true)
        case .desk:
            let drawers = min(0.4, size.x * 0.35)
            return Cabinet(
                [
                    .init([.init(.space)], width: size.x - drawers),
                    .init([.init(.drawer, 0.14), .init(.drawer, 0.2), .init(.drawer, 0.3)], width: drawers),
                ], base: .plinth, handle: .none, hasTop: true, baseHeight: 0.04)
        }
    }

    private func wardrobe(_ size: SIMD3<Double>) -> Cabinet {
        let count = max(Int((size.x / 1.05).rounded(.up)), 1)
        let height = size.y - 0.08
        let insides: [Inside] = [.hangingOverDrawers, .shelves, .doubleHanging, .hanging]
        var cabinet = Cabinet(
            (0..<count).map { .init(insides[$0 % insides.count].rows(height)) }, base: .plinth, handle: .bar)
        cabinet.doors = self == .slidingWardrobe ? .sliding : .hinged
        return cabinet
    }

    /// A low row of drawers, space for the TV over it, and towers beside it where there is room.
    private func mediaWall(_ size: SIMD3<Double>) -> Cabinet {
        let height = size.y - 0.08
        let low = 0.42
        // A TV of 65 inches is 1.45 m wide, and 0.83 m high.
        let niche = min(1.1, height - low)
        let above = height - low - niche
        func middle(_ width: Double) -> Cabinet.Column {
            .init(
                (above > 0.2 ? [.init(.door, above), .init(.open, niche)] : [.init(.open, height - low)])
                    + [.init(.drawer, low)], width: width)
        }
        let tower = (size.x - 1.6) / 2
        guard tower >= 0.3 else {
            return Cabinet([middle(size.x)], base: .plinth, handle: .none)
        }
        let count = max(Int((tower / 0.9).rounded(.up)), 1)
        let side = Cabinet.Column(
            Inside.shelves.rows(height - low) + [.init(.door, low)], width: tower / Double(count))
        let sides = Array(repeating: side, count: count)
        return Cabinet(sides + [middle(1.6)] + sides, base: .plinth, handle: .none)
    }
}
