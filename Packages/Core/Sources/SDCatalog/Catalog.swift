import SDCore

/// Everything that can be placed.
public enum Catalog {
    /// What people can choose from.
    public static let items: [CatalogItem] =
        living + storage + dining + kitchen + fitted + built + bedroom + bathroom + office + lighting + decor
        + outdoor + extras
        + brands
        + connections

    private static let byID = Dictionary(uniqueKeysWithValues: (items + unlisted).map { ($0.id, $0) })

    public static func item(_ id: String) -> CatalogItem? {
        byID[id] ?? OwnPiece.id(id).flatMap(ownPiece)?.item
    }
}

extension CatalogItem {
    /// How far a size may be changed.
    enum Flex {
        /// Made in this size only.
        case fixed
        case some, much

        var range: ClosedRange<Double> {
            switch self {
            case .fixed: 1...1
            case .some: 0.75...1.35
            case .much: 0.4...2.5
            }
        }
    }

    init(
        _ id: String, _ name: String, _ category: Category, _ rooms: Set<RoomType>, _ shape: Shape,
        _ size: SIMD3<Double>, _ finishes: [Slot: Finish], styles: Set<Style> = [.modern], words: String = "",
        flex: Flex = .some, mount: Mount = .floor, elevation: Double = 0, product: Product? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.rooms = rooms
        self.styles = styles
        keywords = words.split(separator: " ").map(String.init)
        self.shape = shape
        self.size = size
        smallest = size * flex.range.lowerBound
        largest = size * flex.range.upperBound
        self.mount = mount
        self.elevation = elevation
        self.finishes = finishes
        self.product = product
    }
}

/// Width, depth and height in centimetres, in the order shops write them.
func cm(_ width: Double, _ depth: Double, _ height: Double) -> SIMD3<Double> {
    SIMD3(width, height, depth) / 100
}
