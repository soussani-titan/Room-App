/// How much space something needs. Guidance, not building code.
public struct Guidance: Sendable, Equatable {
    /// Comfortable, in metres.
    public let wanted: Double
    /// Below this it hardly works any more.
    public let least: Double
    /// Where the numbers come from.
    public let source: String
    public let link: String?

    private init(_ wanted: Double, least: Double, _ source: String, _ link: String? = nil) {
        self.wanted = wanted
        self.least = least
        self.source = source
        self.link = link
    }

    private static let kitchens = "https://kb.nkba.org/uploads/2022/05/Kitchen-Planning-Guidelines.pdf"
    private static let baths = "https://nkba.org/planning-guidelines/"
    private static let custom = "Rule of thumb"

    /// Between doors and through rooms. Kitchen planners ask for 91 cm, most homes manage 80.
    public static let walkway = Guidance(0.8, least: 0.6, custom)
    /// To get to one thing, for one person.
    public static let access = Guidance(0.6, least: 0.45, custom)
    /// Between kitchen fronts, or a front and a wall.
    public static let kitchenAisle = Guidance(1.05, least: 0.8, "NKBA kitchen guidelines: 42 in", kitchens)
    /// In front of basins, toilets, tubs and showers.
    public static let bathFront = Guidance(
        0.75, least: 0.53, "NKBA bath guidelines: 30 in, at least 21 in", baths)
    /// From the middle of a toilet to what is beside it.
    public static let toiletSide = Guidance(
        0.45, least: 0.38, "NKBA bath guidelines: 18 in, at least 15 in", baths)
    /// To open a wardrobe and stand in front of it.
    public static let storageFront = Guidance(0.75, least: 0.55, custom)
    /// To stand in front of open shelves.
    public static let shelfFront = Guidance(0.6, least: 0.4, custom)
    /// From the edge of a table to what is behind the chair.
    public static let seat = Guidance(0.9, least: 0.6, "Furniture makers: about 90 cm from the table's edge")
    /// Sockets and switches from a tub or a shower.
    public static let wetArea = Guidance(
        0.6, least: 0.6, "IEC 60364-7-701: none within 60 cm. Many countries ask for more")
    public static let bedside = Guidance(0.6, least: 0.4, custom)
    /// Between two of sink, hob and fridge.
    public static let triangleLeg = Guidance(
        2.7, least: 1.2, "Work triangle: 4 to 9 ft between two", kitchens)
    public static let triangle = Guidance(7.9, least: 3.6, "Work triangle: up to 26 ft altogether", kitchens)
    /// Screen diagonals between the screen and the eyes. 1.6 fills 30° of the view.
    public static let screen = Guidance(
        2.5, least: 1, "1.2 to 1.6 times the diagonal fills 30 to 40° of the view",
        "https://en.wikipedia.org/wiki/Optimum_HDTV_viewing_distance")
}
