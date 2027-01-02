/// What the things of a home cost, where they are sold, and what is there already.
///
/// Belongs to the home and not to a design: the same sofa costs the same in each.
public struct Shopping: Codable, Sendable, Equatable {
    public struct Note: Codable, Sendable, Equatable {
        /// For one pack, or for one piece, square metre, litre or metre where there is no pack.
        public var price: Double?
        /// How much is in a pack, in the unit of the thing: 2.5 litres, 1.44 square metres.
        public var pack: Double?
        public var link: String?
        public var text: String?
        /// Nobody has to buy it any more.
        public var isThere: Bool?

        public init(
            price: Double? = nil, pack: Double? = nil, link: String? = nil, text: String? = nil,
            isThere: Bool? = nil
        ) {
            self.price = price
            self.pack = pack
            self.link = link
            self.text = text
            self.isThere = isThere
        }

        public var isEmpty: Bool {
            price == nil && pack == nil && link == nil && text == nil && isThere != true
        }
    }

    /// Of a line in the list, by its name there.
    public var notes: [String: Note] = [:]
    /// Three letters, such as "EUR". Nil for the one the phone is set to.
    public var currency: String?
    /// Layers of paint.
    public var coats = 2
    /// Square metres that one litre covers once.
    public var coverage = 10.0

    public init() {}

    /// Forgets what says nothing.
    public mutating func set(_ note: Note, for key: String) { notes[key] = note.isEmpty ? nil : note }
}
