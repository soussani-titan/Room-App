import SDCore

/// What the app suggests, and how high above the finished floor.
public struct ConnectionWishes: Codable, Sendable, Equatable {
    public enum Topic: String, Codable, Sendable, CaseIterable, Identifiable {
        case lights, beds, media, desks, kitchen, water, walls, heating, safety
        public var id: Self { self }
    }

    /// To the middle of the frame, in metres.
    public struct Heights: Codable, Sendable, Equatable {
        public var sockets = 0.3
        public var switches = 1.05
        public var bedside = 0.6
        public var counter = 1.1
        public var screen = 1.1
        public init() {}

        public static let range = 0.1...2.2
    }

    public var topics: Set<Topic> = Set(Topic.allCases)
    public var heights = Heights()

    public init() {}
}

/// Something the app would install, and why.
public struct ConnectionSuggestion: Sendable, Equatable, Identifiable {
    public let topic: ConnectionWishes.Topic
    public let item: PlacedItem
    public let room: Room.ID
    public var id: PlacedItem.ID { item.id }
}
