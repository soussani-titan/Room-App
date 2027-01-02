import Foundation
import SDCore

/// What the catalog shows.
public struct CatalogFilter: Sendable, Equatable {
    public var text = ""
    public var category: CatalogItem.Category?
    public var room: RoomType?
    public var style: CatalogItem.Style?
    public var maker: String?
    public var material: Finish.Material?
    /// Width and depth it has to fit in, whichever way it is turned. In metres.
    public var space: (width: Double, depth: Double)?

    public init() {}

    public static func == (a: Self, b: Self) -> Bool {
        a.text == b.text && a.category == b.category && a.room == b.room && a.style == b.style
            && a.maker == b.maker && a.material == b.material && a.space?.width == b.space?.width
            && a.space?.depth == b.space?.depth
    }

    /// Filters in use, apart from the text and the category.
    public var count: Int {
        [room != nil, style != nil, maker != nil, material != nil, space != nil].count { $0 }
    }

    /// The items that match, best first.
    public func apply(to items: [CatalogItem]) -> [CatalogItem] {
        let words = Self.plain(text).split(separator: " ").map(String.init)
        return items.compactMap { item -> (item: CatalogItem, score: Int)? in
            guard category == nil || item.category == category, room == nil || item.rooms.contains(room!),
                style == nil || item.styles.contains(style!), maker == nil || item.product?.maker == maker,
                material.map({ Self.isMade(item, of: $0) }) ?? true,
                space.map({ Self.fits(item, $0) }) ?? true
            else { return nil }
            let name = Self.plain(item.name).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(
                String.init)
            var score = 0
            for word in words {
                if name.contains(word) {
                    score += 4
                } else if name.contains(where: { $0.hasPrefix(word) }) {
                    score += 3
                } else if item.keywords.contains(where: { $0.hasPrefix(word) }) {
                    score += 2
                } else if item.category.rawValue.hasPrefix(word) {
                    score += 1
                } else {
                    return nil
                }
            }
            return (item, score)
        }
        .enumerated()
        .sorted { ($1.element.score, $0.offset) < ($0.element.score, $1.offset) }
        .map(\.element.item)
    }

    /// What one can ask for. Lacquer and plastic say little, as nearly everything has some.
    public static let materials: [Finish.Material] = [
        .wood, .fabric, .leather, .metal, .glass, .ceramic, .stone,
    ]

    /// Handles don't make a cabinet a metal one.
    private static func isMade(_ item: CatalogItem, of material: Finish.Material) -> Bool {
        item.finishes.contains { slot, finish in
            guard slot != .handles else { return false }
            switch finish.material {
            case .chrome: return material == .metal
            case .mirror: return material == .glass
            default: return finish.material == material
            }
        }
    }

    private static func fits(_ item: CatalogItem, _ space: (width: Double, depth: Double)) -> Bool {
        let (w, d) = (item.size.x - 0.001, item.size.z - 0.001)
        return w <= space.width && d <= space.depth || d <= space.width && w <= space.depth
    }

    /// Lower case and without accents, so "poang" finds "POÄNG".
    private static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}

extension Catalog {
    public static let makers: [String] = Set(items.compactMap { $0.product?.maker }).sorted()
}
