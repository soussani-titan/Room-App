import SDCore

/// Single pieces of a fitted kitchen. The kitchen planner puts them together.
extension Catalog {
    private typealias P = Palette
    private typealias Row = Shape.Cabinet.Row

    private static let finish: [Slot: Finish] = [
        .body: P.white, .front: P.sage, .legs: P.graphite, .handles: P.black, .glass: P.clear,
    ]

    private static func base(
        _ id: String, _ name: String, _ size: SIMD3<Double>, _ cabinet: Shape.Cabinet, words: String = ""
    ) -> CatalogItem {
        CatalogItem(
            "fitted-" + id, name, .kitchen, [.kitchen], .cabinet(cabinet), size, finish,
            words: "cabinet cupboard fitted " + words, flex: .much)
    }

    private static func wall(_ id: String, _ name: String, _ width: Double, _ fill: Shape.Cabinet.Fill)
        -> CatalogItem
    {
        CatalogItem(
            "fitted-" + id, name, .kitchen, [.kitchen],
            .cabinet(.grid(1, fill == .open ? [Row(.open), Row(.open)] : [Row(fill)], base: .none)),
            cm(width, 35, 72), finish, words: "cabinet cupboard fitted upper", flex: .much, mount: .wall,
            elevation: 1.45)
    }

    private static func board(
        _ id: String, _ name: String, _ size: SIMD3<Double>, _ finish: Finish, words: String,
        mount: CatalogItem.Mount = .floor, elevation: Double = 0
    ) -> CatalogItem {
        CatalogItem(
            "fitted-" + id, name, .kitchen, [.kitchen], .box, size, [.body: finish], words: "fitted " + words,
            flex: .much, mount: mount, elevation: elevation)
    }

    static let fitted: [CatalogItem] = [
        base("doors", "Fitted Base Cabinet", cm(60, 62, 86), .grid(1, [Row(.door)], baseHeight: 0.1)),
        base(
            "drawers", "Fitted Drawer Cabinet", cm(60, 62, 86),
            .grid(1, [Row(.drawer, 0.5), Row(.drawer), Row(.drawer)], baseHeight: 0.1)),
        base(
            "open", "Fitted Open Cabinet", cm(30, 60, 86),
            .grid(1, [Row(.open), Row(.open)], baseHeight: 0.1)),
        base(
            "corner", "Fitted Corner Cabinet", cm(110, 62, 86),
            .init([.init([Row(.door)], width: 0.45), .init([Row(.panel)], width: 0.65)], baseHeight: 0.1)),
        base(
            "sink", "Fitted Sink Cabinet", cm(80, 62, 86), .grid(1, [Row(.door)], baseHeight: 0.1),
            words: "basin"),
        base(
            "hob", "Fitted Hob Cabinet", cm(60, 62, 86),
            .grid(1, [Row(.open, 0.595), Row(.drawer, 0.165)], baseHeight: 0.1), words: "oven cooktop"),
        base(
            "dishwasher", "Built-In Dishwasher", cm(60, 62, 86), .grid(1, [Row(.drawer)], baseHeight: 0.1),
            words: "appliance integrated dishes"),
        base(
            "fridge", "Built-In Fridge Freezer", cm(60, 62, 217),
            .grid(1, [Row(.door, 1.3), Row(.door, 0.77)], baseHeight: 0.1),
            words: "appliance integrated refrigerator"),
        base(
            "oven-tower", "Fitted Oven Tower", cm(60, 62, 217),
            .grid(
                1,
                [
                    Row(.door, 0.38), Row(.open, 0.455), Row(.open, 0.595), Row(.drawer, 0.32),
                    Row(.drawer, 0.32),
                ],
                baseHeight: 0.1), words: "tall housing microwave"),
        base(
            "pantry", "Fitted Pantry", cm(60, 62, 217),
            .grid(1, [Row(.door, 1.3), Row(.door, 0.77)], baseHeight: 0.1), words: "tall larder"),
        wall("wall-doors", "Fitted Wall Cabinet", 60, .door),
        wall("wall-glass", "Fitted Glass Cabinet", 60, .glassDoor),
        wall("wall-open", "Fitted Wall Shelf", 60, .open),
        CatalogItem(
            "fitted-worktop", "Worktop", .kitchen, [.kitchen], .worktop(.init()), cm(240, 62, 4),
            [.top: P.oak], words: "counter top board", flex: .much, mount: .surface, elevation: 0.86),
        CatalogItem(
            "fitted-sink-bowl", "Inset Sink", .kitchen, [.kitchen], .insetSink(bowls: 1), cm(56, 50, 50),
            [.basin: P.steel, .metal: P.chrome], words: "basin tap faucet", flex: .some, mount: .surface,
            elevation: 0.711),
        CatalogItem(
            "fitted-sink-bowl-double", "Double Inset Sink", .kitchen, [.kitchen], .insetSink(bowls: 2),
            cm(80, 50, 50), [.basin: P.steel, .metal: P.chrome], words: "basin tap faucet", flex: .some,
            mount: .surface, elevation: 0.711),
        board("filler", "Filler Panel", cm(5, 1.6, 76), P.sage, words: "gap strip"),
        board("back", "Back Panel", cm(180, 1.6, 86), P.sage, words: "island side"),
        board(
            "splash", "Backsplash", cm(180, 1, 55), P.ceramic, words: "splashback wall panel", mount: .wall,
            elevation: 0.9),
    ]
}

/// What only the planners place, because it means nothing without a plan.
extension Catalog {
    static let unlisted: [CatalogItem] = [
        CatalogItem(
            stairs, "Stairs", .decor, [.hallway], .stairs(.init(rise: 2.8)), Stairs(rise: 2.8).size,
            [.top: Palette.oak, .body: Palette.white, .metal: Palette.graphite], words: "steps staircase",
            flex: .fixed)
    ]
    public static let stairs = "fitted-stairs"
}
