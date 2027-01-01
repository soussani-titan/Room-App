import SDCore

extension Catalog {
    private typealias P = Palette
    private typealias Row = Shape.Cabinet.Row

    static let steelAppliance: [Slot: Finish] = [
        .body: P.graphite, .front: P.steel, .legs: P.plastic, .handles: P.steel, .screen: P.screen,
        .glass: P.darkGlass, .metal: P.chrome,
    ]
    static let whiteAppliance: [Slot: Finish] = [
        .body: P.white, .front: P.white, .legs: P.plastic, .handles: P.steel, .screen: P.screen,
        .glass: P.darkGlass, .metal: P.chrome,
    ]
    static let blackAppliance: [Slot: Finish] = [
        .body: P.plastic, .front: Finish(.screen, 0x1C1D1F), .legs: P.plastic, .handles: P.steel,
        .screen: P.screen, .glass: P.darkGlass, .metal: Finish(.metal, 0xB0B2B5),
    ]

    private static func kitchenCabinet(
        _ id: String, _ name: String, _ width: Double, _ rows: [Row], _ count: Int = 1
    ) -> CatalogItem {
        var finish = wood(P.white, P.sage)
        finish[.top] = P.oak
        finish[.legs] = P.graphite
        return CatalogItem(
            id, name, .kitchen, [.kitchen], .cabinet(.grid(count, rows, hasTop: true)), cm(width, 62, 90),
            finish,
            words: "cabinet cupboard counter", flex: .much)
    }

    static let kitchen: [CatalogItem] = [
        // Cabinets. The kitchen planner builds whole runs.
        kitchenCabinet("base-cabinet-30", "Base Cabinet 30 cm", 30, [Row(.door)]),
        kitchenCabinet("base-cabinet-60", "Base Cabinet 60 cm", 60, [Row(.door)]),
        kitchenCabinet(
            "base-drawers-60", "Base Drawers 60 cm", 60, [Row(.drawer, 0.6), Row(.drawer), Row(.drawer)]),
        kitchenCabinet(
            "base-drawers-90", "Base Drawers 90 cm", 90, [Row(.drawer, 0.6), Row(.drawer), Row(.drawer)]),
        CatalogItem(
            "wall-cabinet-60", "Wall Cabinet 60 cm", .kitchen, [.kitchen],
            .cabinet(.grid(1, [Row(.door)], base: .none)), cm(60, 35, 72), wood(P.white, P.sage),
            words: "cupboard upper", flex: .much, mount: .wall, elevation: 1.45),
        CatalogItem(
            "wall-cabinet-80", "Wall Cabinet 80 cm", .kitchen, [.kitchen],
            .cabinet(.grid(1, [Row(.door)], base: .none)), cm(80, 35, 72), wood(P.white, P.sage),
            words: "cupboard upper", flex: .much, mount: .wall, elevation: 1.45),
        CatalogItem(
            "wall-cabinet-glass", "Glass Wall Cabinet", .kitchen, [.kitchen],
            .cabinet(.grid(1, [Row(.glassDoor)], base: .none)), cm(80, 35, 72), wood(P.white, P.blackWood),
            words: "cupboard upper", flex: .much, mount: .wall, elevation: 1.45),
        CatalogItem(
            "pantry-cabinet", "Pantry Cabinet", .kitchen, [.kitchen, .storage],
            .cabinet(.grid(1, [Row(.door, 1), Row(.door, 1.7)])), cm(60, 60, 215), wood(P.white, P.sage),
            words: "tall larder cupboard", flex: .much),
        CatalogItem(
            "kitchen-island", "Kitchen Island", .kitchen, [.kitchen],
            .cabinet(.grid(3, [Row(.drawer, 0.6), Row(.drawer), Row(.drawer)], hasTop: true)),
            cm(180, 90, 92),
            [.body: P.navy, .front: P.navy, .top: P.marble, .legs: P.graphite, .handles: P.brass],
            words: "counter worktop", flex: .much),
        CatalogItem(
            "kitchen-trolley", "Kitchen Trolley", .kitchen, [.kitchen],
            .cabinet(
                .grid(
                    1, [Row(.drawer, 0.5), Row(.open), Row(.open)], base: .castors, hasTop: true,
                    hasBack: false)), cm(70, 45, 88),
            wood(P.white, legs: P.plastic).merging([.top: P.oak]) { $1 }, styles: [.scandinavian],
            words: "cart wheels", flex: .much),
        CatalogItem(
            "kitchen-sink", "Sink Cabinet", .kitchen, [.kitchen], .kitchenSink(bowls: 1), cm(80, 62, 122),
            wood(P.white, P.sage).merging([.top: P.oak, .basin: P.steel, .metal: P.chrome, .legs: P.graphite])
            { $1 }, words: "tap faucet basin", flex: .some),
        CatalogItem(
            "kitchen-sink-double", "Double Sink Cabinet", .kitchen, [.kitchen], .kitchenSink(bowls: 2),
            cm(120, 62, 122),
            wood(P.white, P.sage).merging([
                .top: P.marble, .basin: P.ceramic, .metal: P.brass, .legs: P.graphite,
            ]) { $1 }, styles: [.classic], words: "tap faucet basin", flex: .some),

        // Appliances, in the sizes they are made in
        CatalogItem(
            "fridge-60", "Fridge Freezer 60 cm", .appliances, [.kitchen], .fridge(.combined), cm(60, 67, 200),
            steelAppliance, words: "refrigerator", flex: .fixed),
        CatalogItem(
            "fridge-small", "Small Fridge", .appliances, [.kitchen, .office], .fridge(.single),
            cm(55, 60, 85), whiteAppliance, words: "refrigerator undercounter", flex: .fixed),
        CatalogItem(
            "fridge-tall", "Tall Fridge", .appliances, [.kitchen], .fridge(.single), cm(60, 67, 186),
            whiteAppliance, words: "refrigerator", flex: .fixed),
        CatalogItem(
            "fridge-side-by-side", "Side-by-Side Fridge", .appliances, [.kitchen], .fridge(.sideBySide),
            cm(91, 73, 178), steelAppliance, words: "refrigerator american", flex: .fixed),
        CatalogItem(
            "fridge-french-door", "French-Door Fridge", .appliances, [.kitchen], .fridge(.frenchDoor),
            cm(91, 76, 180), steelAppliance, words: "refrigerator", flex: .fixed),
        CatalogItem(
            "oven", "Built-In Oven", .appliances, [.kitchen], .oven, cm(60, 57, 60), blackAppliance,
            words: "stove", flex: .fixed, mount: .surface, elevation: 0.75),
        CatalogItem(
            "oven-compact", "Compact Oven", .appliances, [.kitchen], .oven, cm(60, 57, 46), blackAppliance,
            words: "steam", flex: .fixed, mount: .surface, elevation: 1.35),
        CatalogItem(
            "hob-60", "Hob 60 cm", .appliances, [.kitchen], .hob(zones: 4), cm(59, 52, 5), blackAppliance,
            words: "cooktop induction stove", flex: .fixed, mount: .surface, elevation: 0.856),
        CatalogItem(
            "hob-80", "Hob 80 cm", .appliances, [.kitchen], .hob(zones: 5), cm(80, 52, 5), blackAppliance,
            words: "cooktop induction stove", flex: .fixed, mount: .surface, elevation: 0.856),
        CatalogItem(
            "hood-60", "Chimney Hood 60 cm", .appliances, [.kitchen], .hood, cm(60, 48, 80),
            [.body: P.steel, .screen: P.screen, .light: P.warmLight], words: "extractor fan", flex: .some,
            mount: .wall, elevation: 1.6),
        CatalogItem(
            "hood-90", "Chimney Hood 90 cm", .appliances, [.kitchen], .hood, cm(90, 50, 80),
            [.body: P.steel, .screen: P.screen, .light: P.warmLight], words: "extractor fan", flex: .some,
            mount: .wall, elevation: 1.6),
        CatalogItem(
            "dishwasher-60", "Dishwasher 60 cm", .appliances, [.kitchen], .dishwasher, cm(60, 60, 85),
            steelAppliance, words: "dishes", flex: .fixed),
        CatalogItem(
            "dishwasher-45", "Dishwasher 45 cm", .appliances, [.kitchen], .dishwasher, cm(45, 60, 85),
            whiteAppliance, words: "dishes slim", flex: .fixed),
        CatalogItem(
            "microwave", "Microwave", .appliances, [.kitchen], .microwave, cm(49, 38, 28), steelAppliance,
            words: "oven", flex: .fixed, mount: .surface, elevation: 0.9),
        CatalogItem(
            "washing-machine", "Washing Machine", .appliances, [.bathroom, .laundry, .kitchen], .washer,
            cm(60, 60, 85), whiteAppliance, words: "washer laundry", flex: .fixed),
        CatalogItem(
            "washing-machine-slim", "Slim Washing Machine", .appliances, [.bathroom, .laundry, .kitchen],
            .washer, cm(60, 45, 85), whiteAppliance, words: "washer laundry narrow", flex: .fixed),
        CatalogItem(
            "dryer", "Tumble Dryer", .appliances, [.bathroom, .laundry], .washer, cm(60, 65, 85),
            steelAppliance, words: "laundry", flex: .fixed),
    ]
}
