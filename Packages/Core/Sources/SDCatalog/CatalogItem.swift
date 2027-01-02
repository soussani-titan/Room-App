import SDCore

/// Something that can be placed in a home.
public struct CatalogItem: Sendable, Identifiable, Equatable {
    public enum Category: String, Sendable, CaseIterable, Codable {
        case seating, tables, beds, storage, lighting, kitchen, bathroom, appliances, electronics, decor
        case sport, outdoor, heating, connections
    }

    public enum Mount: String, Sendable, Codable {
        /// Stands on the floor.
        case floor
        /// Hangs on a wall with its back to it.
        case wall
        case ceiling
        /// Stands on other furniture, or on the floor where there is none.
        case surface
    }

    public enum Style: String, Sendable, Codable, CaseIterable {
        case modern, scandinavian, industrial, classic, japandi
    }

    /// A real product with published measurements. The shape is always our own, never the
    /// maker's model.
    public struct Product: Sendable, Equatable {
        public var maker: String
        public var source: String
        public init(maker: String, source: String) {
            self.maker = maker
            self.source = source
        }
    }

    public let id: String
    public var name: String
    public var category: Category
    public var rooms: Set<RoomType>
    public var styles: Set<Style>
    /// More words to find it by.
    public var keywords: [String]
    public var shape: Shape
    /// Width, height and depth in metres.
    public var size: SIMD3<Double>
    /// What the size may be changed to. Equal to `size` for real products.
    public var smallest: SIMD3<Double>
    public var largest: SIMD3<Double>
    public var mount: Mount
    /// Usual height of its lower edge above the floor.
    public var elevation: Double
    public var finishes: [Slot: Finish]
    public var product: Product?

    public var isResizable: Bool { smallest != largest }

    public func clamped(_ size: SIMD3<Double>) -> SIMD3<Double> {
        pointwiseMin(pointwiseMax(size, smallest), largest)
    }
}
