import SDCore

extension Catalog {
    private typealias P = Palette
    private typealias Row = Shape.Cabinet.Row

    // MARK: Bedroom and kids

    private static func bed(_ frame: Finish, _ blanket: Finish, legs: Finish = P.oak) -> [Slot: Finish] {
        [.frame: frame, .bedding: P.cotton, .blanket: blanket, .legs: legs, .handles: P.plastic]
    }

    static let bedroom: [CatalogItem] = [
        CatalogItem(
            "bed-90", "Single Bed 90", .beds, [.bedroom, .kids], .bed(.init(headboard: .panel, pillows: 1)),
            cm(97, 207, 90), bed(P.oak, P.blue), styles: [.scandinavian], words: "single", flex: .some),
        CatalogItem(
            "bed-120", "Small Double Bed 120", .beds, [.bedroom, .kids],
            .bed(.init(headboard: .slats, pillows: 1)), cm(127, 207, 95),
            bed(P.white, P.blush, legs: P.white), styles: [.classic], words: "queen"),
        CatalogItem(
            "bed-140", "Double Bed 140", .beds, [.bedroom], .bed(.init(headboard: .panel, pillows: 2)),
            cm(147, 207, 95), bed(P.oak, P.linen), styles: [.scandinavian], words: "double"),
        CatalogItem(
            "bed-160", "Double Bed 160", .beds, [.bedroom], .bed(.init(headboard: .upholstered, pillows: 2)),
            cm(168, 213, 105), bed(P.wool, P.linen, legs: P.blackWood), words: "queen soft"),
        CatalogItem(
            "bed-180", "King Bed 180", .beds, [.bedroom], .bed(.init(headboard: .upholstered, pillows: 2)),
            cm(188, 213, 110), bed(P.linen, P.wool, legs: P.walnut), styles: [.modern, .classic],
            words: "king soft"),
        CatalogItem(
            "bed-180-wood", "Wooden King Bed 180", .beds, [.bedroom],
            .bed(.init(headboard: .slats, pillows: 2)), cm(188, 210, 95),
            bed(P.walnut, P.forest, legs: P.walnut), styles: [.japandi], words: "king"),
        CatalogItem(
            "bed-200", "King Bed 200", .beds, [.bedroom], .bed(.init(headboard: .upholstered, pillows: 2)),
            cm(208, 213, 115), bed(P.charcoal, P.wool, legs: P.blackWood), words: "king soft"),
        CatalogItem(
            "bed-drawers", "Bed With Drawers 160", .beds, [.bedroom],
            .bed(.init(headboard: .panel, pillows: 2, hasDrawers: true)), cm(168, 207, 95),
            bed(P.white, P.blue), words: "storage queen"),
        CatalogItem(
            "bed-low", "Low Bed Without Headboard", .beds, [.bedroom],
            .bed(.init(headboard: .none, pillows: 2)), cm(165, 205, 52), bed(P.ash, P.cotton),
            styles: [.japandi], words: "platform"),
        CatalogItem(
            "day-bed", "Day Bed", .beds, [.bedroom, .living, .office],
            .bed(.init(headboard: .none, pillows: 1, hasDrawers: true)), cm(90, 205, 58),
            bed(P.white, P.wool), styles: [.scandinavian], words: "guest single"),
        CatalogItem(
            "bunk-bed", "Bunk Bed", .beds, [.kids, .bedroom], .bunkBed, cm(99, 208, 165), bed(P.oak, P.blue),
            styles: [.scandinavian], words: "children"),
        CatalogItem(
            "crib", "Crib", .beds, [.kids, .bedroom], .crib, cm(66, 124, 90), bed(P.white, P.blush),
            styles: [.scandinavian], words: "baby cot", flex: .fixed),
        CatalogItem(
            "kids-bed", "Children's Bed", .beds, [.kids],
            .bed(.init(headboard: .slats, pillows: 1, hasDrawers: true)), cm(77, 166, 75),
            bed(P.white, P.mustard), styles: [.scandinavian], words: "toddler"),

        CatalogItem(
            "nightstand", "Nightstand", .storage, [.bedroom],
            .cabinet(.grid(1, [Row(.drawer), Row(.drawer)], base: .legs, hasTop: true)), cm(45, 40, 52),
            wood(P.oak), styles: [.scandinavian], words: "bedside table", flex: .some),
        CatalogItem(
            "nightstand-open", "Open Nightstand", .storage, [.bedroom],
            .cabinet(.grid(1, [Row(.drawer, 0.7), Row(.open)], base: .none, handle: .knob)), cm(42, 36, 48),
            wood(P.white, handles: P.brass), styles: [.classic, .scandinavian], words: "bedside table"),
        CatalogItem(
            "nightstand-hanging", "Hanging Nightstand", .storage, [.bedroom],
            .cabinet(.grid(1, [Row(.drawer)], base: .none, handle: .none)), cm(45, 35, 20), wood(P.walnut),
            words: "bedside floating", mount: .wall, elevation: 0.35),
        CatalogItem(
            "vanity-table", "Dressing Table", .tables, [.bedroom],
            .table(.init(top: .rectangle, legs: .splayed, drawers: 2)), cm(100, 45, 76),
            [.top: P.white, .body: P.white, .front: P.white, .legs: P.oak, .handles: P.brass],
            styles: [.scandinavian, .classic], words: "makeup vanity"),
        CatalogItem(
            "bed-bench", "Bedroom Bench", .seating, [.bedroom, .hallway], .ottoman, cm(120, 42, 45),
            [.seat: P.linen, .legs: P.walnut], words: "seat end"),
        CatalogItem(
            "kids-table", "Children's Table", .tables, [.kids], .table(.init(top: .rounded, legs: .splayed)),
            cm(75, 55, 50), [.top: P.white, .legs: P.oak], styles: [.scandinavian], words: "play"),
        CatalogItem(
            "kids-chair", "Children's Chair", .seating, [.kids], .chair(.kids), cm(30, 32, 56),
            [.seat: P.oak, .frame: P.white], styles: [.scandinavian], words: "play"),
        CatalogItem(
            "toy-storage", "Toy Storage", .storage, [.kids],
            .cabinet(.grid(3, [Row(.open), Row(.drawer), Row(.drawer)], base: .none, handle: .none)),
            cm(100, 42, 90), wood(P.white, P.cream), styles: [.scandinavian], words: "toys boxes", flex: .much
        ),
    ]

    // MARK: Bathroom

    private static let bath: [Slot: Finish] = [
        .basin: P.ceramic, .seat: P.ceramic, .metal: P.chrome, .glass: P.clear, .handles: P.chrome,
    ]

    static let bathroom: [CatalogItem] = [
        CatalogItem(
            "toilet", "Toilet", .bathroom, [.bathroom, .toilet], .toilet(isWallHung: false), cm(37, 66, 80),
            bath, words: "wc lavatory", flex: .some),
        CatalogItem(
            "toilet-wall", "Wall-Hung Toilet", .bathroom, [.bathroom, .toilet], .toilet(isWallHung: true),
            cm(36, 54, 34), bath, words: "wc lavatory", flex: .some, mount: .wall, elevation: 0.08),
        CatalogItem(
            "bidet", "Bidet", .bathroom, [.bathroom], .bidet, cm(36, 54, 48), bath, words: "wash", flex: .some
        ),
        CatalogItem(
            "washbasin", "Washbasin", .bathroom, [.bathroom, .toilet], .washbasin(hasTap: true),
            cm(60, 46, 34), bath, words: "sink", flex: .some, mount: .wall, elevation: 0.66),
        CatalogItem(
            "washbasin-small", "Small Washbasin", .bathroom, [.toilet, .bathroom], .washbasin(hasTap: true),
            cm(42, 32, 30), bath, words: "sink guest", flex: .some, mount: .wall, elevation: 0.68),
        CatalogItem(
            "vanity-60", "Vanity 60 cm", .bathroom, [.bathroom], .vanity(basins: 1), cm(60, 47, 60),
            bath.merging(wood(P.oak)) { $1 }, styles: [.scandinavian, .japandi],
            words: "sink cabinet washbasin", flex: .some, mount: .wall, elevation: 0.53),
        CatalogItem(
            "vanity-90", "Vanity 90 cm", .bathroom, [.bathroom], .vanity(basins: 1), cm(90, 48, 60),
            bath.merging(wood(P.white).merging([.top: P.marble]) { $1 }) { $1 },
            words: "sink cabinet washbasin", flex: .some, mount: .wall, elevation: 0.53),
        CatalogItem(
            "vanity-120", "Double Vanity 120 cm", .bathroom, [.bathroom], .vanity(basins: 2), cm(120, 48, 60),
            bath.merging(wood(P.walnut).merging([.top: P.marble, .handles: P.brass]) { $1 }) { $1 },
            styles: [.classic, .modern], words: "sink cabinet washbasin two", flex: .some, mount: .wall,
            elevation: 0.53),
        CatalogItem(
            "bathtub", "Built-In Bathtub", .bathroom, [.bathroom], .bathtub(isFreestanding: false),
            cm(170, 75, 56), bath, words: "bath tub", flex: .some),
        CatalogItem(
            "bathtub-small", "Short Bathtub", .bathroom, [.bathroom], .bathtub(isFreestanding: false),
            cm(150, 70, 56), bath, words: "bath tub", flex: .some),
        CatalogItem(
            "bathtub-freestanding", "Freestanding Bathtub", .bathroom, [.bathroom],
            .bathtub(isFreestanding: true), cm(170, 80, 58), bath, styles: [.modern, .classic],
            words: "bath tub", flex: .some),
        CatalogItem(
            "shower-90", "Corner Shower 90 cm", .bathroom, [.bathroom], .shower(.corner), cm(90, 90, 215),
            bath,
            words: "glass cabin", flex: .some),
        CatalogItem(
            "shower-120", "Walk-In Shower 120 cm", .bathroom, [.bathroom], .shower(.walkIn), cm(120, 90, 215),
            bath.merging([.metal: P.black, .handles: P.black]) { $1 }, styles: [.modern, .industrial],
            words: "glass cabin", flex: .some),
        CatalogItem(
            "shower-niche", "Shower Between Walls 90 cm", .bathroom, [.bathroom], .shower(.niche),
            cm(90, 90, 210), bath, words: "glass door niche alcove", flex: .much),
        CatalogItem(
            "towel-radiator", "Towel Radiator", .heating, [.bathroom], .towelRadiator, cm(50, 10, 120),
            [.body: P.whiteMetal], words: "warmer rail heater", flex: .some, mount: .wall, elevation: 0.6),
        CatalogItem(
            "towel-radiator-black", "Black Towel Radiator", .heating, [.bathroom], .towelRadiator,
            cm(50, 10, 150), [.body: P.black], styles: [.industrial, .modern], words: "warmer rail heater",
            flex: .some, mount: .wall, elevation: 0.4),
        CatalogItem(
            "mirror-cabinet", "Mirror Cabinet", .bathroom, [.bathroom],
            .cabinet(.grid(1, [Row(.door)], base: .none, handle: .none)), cm(80, 15, 70),
            [.body: P.white, .front: P.mirror], words: "storage", flex: .much, mount: .wall, elevation: 1.25),
        CatalogItem(
            "bathroom-cabinet", "Tall Bathroom Cabinet", .storage, [.bathroom, .laundry],
            .cabinet(.grid(1, [Row(.door), Row(.open, 0.5), Row(.door)], base: .none)), cm(40, 33, 165),
            wood(P.white, handles: P.chrome), words: "towels", flex: .much, mount: .wall, elevation: 0.3),
        CatalogItem(
            "laundry-basket", "Laundry Basket", .storage, [.bathroom, .laundry, .bedroom], .pouf,
            cm(40, 40, 55), [.seat: P.linen], styles: [.scandinavian], words: "hamper"),
    ]

    // MARK: Office

    private static func desk(_ top: Finish, _ legs: Finish, _ front: Finish? = nil) -> [Slot: Finish] {
        [.top: top, .legs: legs, .body: front ?? top, .front: front ?? top, .handles: P.brass]
    }

    static let office: [CatalogItem] = [
        CatalogItem(
            "desk-120", "Desk 120 cm", .tables, [.office, .bedroom, .kids],
            .table(.init(top: .rectangle, legs: .straight, drawers: 2)), cm(120, 60, 75), desk(P.oak, P.oak),
            styles: [.scandinavian], words: "work study", flex: .much),
        CatalogItem(
            "desk-160", "Large Desk 160 cm", .tables, [.office], .table(.init(top: .rectangle, legs: .frame)),
            cm(160, 80, 75), desk(P.walnut, P.black), styles: [.modern, .industrial], words: "work study",
            flex: .much),
        CatalogItem(
            "desk-small", "Small Desk", .tables, [.office, .bedroom, .kids],
            .table(.init(top: .rectangle, legs: .splayed, drawers: 1)), cm(90, 50, 75), desk(P.white, P.oak),
            styles: [.scandinavian], words: "work study laptop", flex: .much),
        CatalogItem(
            "desk-trestle", "Trestle Desk", .tables, [.office],
            .table(.init(top: .rectangle, legs: .trestle)), cm(150, 75, 74), desk(P.white, P.ash),
            styles: [.scandinavian], words: "work study", flex: .much),
        CatalogItem(
            "office-chair", "Office Chair", .seating, [.office, .kids], .officeChair, cm(66, 66, 112),
            [.seat: P.charcoal, .legs: P.plastic, .metal: P.steel], words: "desk swivel"),
        CatalogItem(
            "office-chair-light", "Light Office Chair", .seating, [.office, .bedroom], .officeChair,
            cm(62, 62, 98), [.seat: P.wool, .legs: P.whitePlastic, .metal: P.steel], styles: [.scandinavian],
            words: "desk swivel"),
        CatalogItem(
            "drawer-unit", "Drawer Unit on Wheels", .storage, [.office],
            .cabinet(.grid(1, [Row(.drawer, 0.6), Row(.drawer), Row(.drawer)], base: .castors)),
            cm(40, 50, 58), wood(P.white, handles: P.steel, legs: P.plastic), words: "desk pedestal",
            flex: .some),
        CatalogItem(
            "filing-cabinet", "Filing Cabinet", .storage, [.office],
            .cabinet(.grid(1, [Row(.drawer), Row(.drawer), Row(.drawer), Row(.drawer)])), cm(46, 60, 132),
            wood(P.gray, handles: P.steel), styles: [.industrial], words: "documents"),
        CatalogItem(
            "monitor", "Monitor", .electronics, [.office], .television(.center), cm(62, 22, 46),
            [.body: P.plastic, .screen: P.screen, .metal: P.steel], words: "computer screen display",
            mount: .surface, elevation: 0.75),
    ]

    // MARK: Lighting

    private static func lit(_ frame: Finish, _ shade: Finish = P.paper) -> [Slot: Finish] {
        [.frame: frame, .shade: shade, .legs: frame, .light: P.warmLight]
    }

    private static let inside: Set<RoomType> = [.living, .bedroom, .kitchen, .office, .hallway, .kids]

    static let lighting: [CatalogItem] = [
        CatalogItem(
            "floor-lamp", "Floor Lamp", .lighting, [.living, .bedroom, .office], .lamp(.floor),
            cm(40, 40, 155), lit(P.black), words: "standing light"),
        CatalogItem(
            "floor-lamp-tripod", "Tripod Lamp", .lighting, [.living, .bedroom], .lamp(.tripod),
            cm(55, 55, 150), lit(P.oak), styles: [.scandinavian], words: "standing light"),
        CatalogItem(
            "floor-lamp-arc", "Arc Lamp", .lighting, [.living], .lamp(.arc), cm(150, 35, 200),
            lit(P.chrome, P.chrome), words: "standing light bow"),
        CatalogItem(
            "table-lamp", "Table Lamp", .lighting, [.living, .bedroom, .office], .lamp(.table),
            cm(30, 30, 48), lit(P.terracotta), styles: [.classic, .scandinavian], words: "bedside light",
            mount: .surface, elevation: 0.5),
        CatalogItem(
            "globe-lamp", "Globe Lamp", .lighting, [.living, .bedroom, .kids], .lamp(.globe), cm(22, 22, 25),
            lit(P.brass), styles: [.modern, .japandi], words: "bedside light table", mount: .surface,
            elevation: 0.5),
        CatalogItem(
            "pendant-dome", "Dome Pendant", .lighting, inside, .lamp(.pendantDome), cm(42, 42, 90),
            lit(P.black, Finish(.lacquer, 0x2F3134)), styles: [.industrial, .modern], words: "hanging light",
            flex: .much, mount: .ceiling),
        CatalogItem(
            "pendant-dome-small", "Small Dome Pendant", .lighting, inside, .lamp(.pendantDome),
            cm(22, 22, 90), lit(P.brass, P.sage), styles: [.scandinavian], words: "hanging light island",
            flex: .much, mount: .ceiling),
        CatalogItem(
            "pendant-globe", "Globe Pendant", .lighting, inside, .lamp(.pendantGlobe), cm(30, 30, 90),
            lit(P.brass), styles: [.modern, .classic], words: "hanging light ball", flex: .much,
            mount: .ceiling),
        CatalogItem(
            "pendant-paper", "Paper Lantern", .lighting, inside, .lamp(.pendantGlobe), cm(55, 55, 90),
            [.frame: P.ash, .light: Finish(.glow, 0xFFF0DA)], styles: [.japandi, .scandinavian],
            words: "hanging light rice", flex: .much, mount: .ceiling),
        CatalogItem(
            "pendant-drum", "Drum Pendant", .lighting, inside, .lamp(.pendantDrum), cm(50, 50, 70),
            lit(P.steel, P.linen), styles: [.classic, .modern], words: "hanging light shade", flex: .much,
            mount: .ceiling),
        CatalogItem(
            "pendant-bar", "Linear Pendant", .lighting, [.kitchen, .living, .office], .lamp(.bar),
            cm(120, 6, 100), lit(P.black), words: "hanging light led island dining", flex: .much,
            mount: .ceiling),
        CatalogItem(
            "chandelier", "Chandelier", .lighting, [.living, .bedroom], .lamp(.chandelier), cm(75, 75, 80),
            lit(P.brass), styles: [.classic], words: "hanging light", flex: .some, mount: .ceiling),
        CatalogItem(
            "ceiling-light", "Ceiling Light", .lighting, Set(RoomType.allCases), .lamp(.ceilingDisc),
            cm(38, 38, 9), lit(P.white), words: "flush round", flex: .much, mount: .ceiling),
        CatalogItem(
            "ceiling-light-large", "Large Ceiling Light", .lighting, inside, .lamp(.ceilingDisc),
            cm(60, 60, 10), lit(P.brass), styles: [.classic, .modern], words: "flush round", flex: .much,
            mount: .ceiling),
        CatalogItem(
            "spots-3", "Three Spots on a Rail", .lighting, [.kitchen, .hallway, .living, .office],
            .lamp(.spots), cm(75, 10, 15), lit(P.black), styles: [.industrial, .modern],
            words: "track ceiling", flex: .much, mount: .ceiling),
        CatalogItem(
            "spots-5", "Five Spots on a Rail", .lighting, [.kitchen, .hallway, .living, .office],
            .lamp(.spots), cm(125, 10, 15), lit(P.white), words: "track ceiling", flex: .much, mount: .ceiling
        ),
        CatalogItem(
            "wall-lamp", "Wall Lamp", .lighting, [.living, .bedroom, .hallway, .bathroom], .lamp(.wall),
            cm(18, 22, 28), lit(P.brass), styles: [.classic, .modern], words: "sconce light", flex: .some,
            mount: .wall, elevation: 1.5),
    ]

    // MARK: Decor and heating

    private static func art(_ frame: Finish, _ sky: UInt32, _ far: UInt32, _ near: UInt32, _ sun: UInt32)
        -> [Slot: Finish]
    {
        [
            .frame: frame, .body: P.cotton, .seat: Finish(.fabric, sky), .cushions: Finish(.fabric, far),
            .front: Finish(.fabric, near), .accent: Finish(.fabric, sun),
        ]
    }

    private static func rug(_ body: Finish, _ line: Finish) -> [Slot: Finish] {
        [.body: body, .accent: line]
    }

    private static func plant(_ leaves: Finish, _ pot: Finish) -> [Slot: Finish] {
        [.leaves: leaves, .pot: pot, .frame: P.walnut, .accent: P.soil]
    }

    static let decor: [CatalogItem] = [
        CatalogItem(
            "rug-160", "Rug 160 by 230", .decor, inside, .rug(isRound: false), cm(160, 230, 1.5),
            rug(P.cotton, P.wool), styles: [.scandinavian], words: "carpet", flex: .much),
        CatalogItem(
            "rug-200", "Large Rug 200 by 300", .decor, [.living, .bedroom], .rug(isRound: false),
            cm(200, 300, 1.5), rug(P.wool, P.charcoal), words: "carpet", flex: .much),
        CatalogItem(
            "rug-runner", "Runner Rug", .decor, [.hallway, .kitchen, .bedroom], .rug(isRound: false),
            cm(80, 250, 1), rug(P.blue, P.cotton), styles: [.classic], words: "carpet hall", flex: .much),
        CatalogItem(
            "rug-round", "Round Rug", .decor, [.living, .bedroom, .kids], .rug(isRound: true),
            cm(180, 180, 1.5), rug(P.blush, P.cotton), styles: [.scandinavian], words: "carpet", flex: .much),
        CatalogItem(
            "bath-mat", "Bath Mat", .decor, [.bathroom], .rug(isRound: false), cm(80, 50, 1.5),
            rug(P.cotton, P.linen), words: "carpet", flex: .much),
        CatalogItem(
            "plant-ficus", "Ficus Tree", .decor, inside, .plant(.ficus), cm(75, 75, 165),
            plant(P.green, P.ceramic), words: "plant tree green"),
        CatalogItem(
            "plant-bush", "Leafy Plant", .decor, inside, .plant(.ficus), cm(50, 50, 75),
            plant(P.darkGreen, P.terracotta), styles: [.scandinavian], words: "plant green"),
        CatalogItem(
            "plant-palm", "Palm", .decor, [.living, .bedroom, .office, .balcony], .plant(.palm),
            cm(110, 110, 170), plant(P.green, P.concrete), words: "plant tree green"),
        CatalogItem(
            "plant-snake", "Snake Plant", .decor, inside, .plant(.snake), cm(35, 35, 80),
            plant(P.darkGreen, P.concrete), styles: [.modern, .japandi], words: "plant sansevieria green"),
        CatalogItem(
            "plant-succulent", "Succulent", .decor, inside, .plant(.succulent), cm(16, 16, 15),
            plant(P.paleGreen, P.terracotta), styles: [.scandinavian], words: "plant small green",
            mount: .surface, elevation: 0.75),
        CatalogItem(
            "plant-hanging", "Hanging Plant", .decor, inside, .plant(.hanging), cm(40, 40, 90),
            plant(P.green, P.ceramic), styles: [.scandinavian], words: "plant green ivy", mount: .ceiling),
        CatalogItem(
            "picture", "Framed Picture", .decor, inside, .picture(isMirror: false, isRound: false),
            cm(50, 3, 70), art(P.oak, 0xF0DFC8, 0xC98D6B, 0x7E5546, 0xD9694A), styles: [.scandinavian],
            words: "art print poster frame", flex: .much, mount: .wall, elevation: 1.2),
        CatalogItem(
            "picture-wide", "Wide Picture", .decor, inside, .picture(isMirror: false, isRound: false),
            cm(120, 4, 80), art(P.blackWood, 0xD9E2E4, 0x8FA9AE, 0x40606B, 0xF1D9A4),
            words: "art print poster frame", flex: .much, mount: .wall, elevation: 1.15),
        CatalogItem(
            "mirror-round", "Round Mirror", .decor, [.hallway, .bathroom, .bedroom, .living],
            .picture(isMirror: true, isRound: true), cm(70, 3, 70), [.frame: P.brass, .glass: P.mirror],
            styles: [.modern, .classic], words: "glass", flex: .much, mount: .wall, elevation: 1.2),
        CatalogItem(
            "mirror-wall", "Wall Mirror", .decor, [.hallway, .bathroom, .bedroom],
            .picture(isMirror: true, isRound: false), cm(80, 3, 80), [.frame: P.black, .glass: P.mirror],
            words: "glass bathroom", flex: .much, mount: .wall, elevation: 1.15),
        CatalogItem(
            "mirror-tall", "Full-Length Mirror", .decor, [.hallway, .bedroom],
            .picture(isMirror: true, isRound: false), cm(60, 4, 170), [.frame: P.oak, .glass: P.mirror],
            styles: [.scandinavian], words: "glass", flex: .much, mount: .wall, elevation: 0.1),
        CatalogItem(
            "vase", "Vase", .decor, inside, .vase, cm(18, 18, 32), [.body: P.ceramic],
            styles: [.japandi, .modern], words: "flowers", mount: .surface, elevation: 0.75),
        CatalogItem(
            "clock", "Wall Clock", .decor, inside, .clock, cm(35, 5, 35),
            [.frame: P.black, .body: P.white, .metal: P.black], words: "time", mount: .wall, elevation: 1.8),
        CatalogItem(
            "curtains", "Curtains", .decor, [.living, .bedroom, .kids, .office, .kitchen], .curtain,
            cm(200, 14, 250), [.body: P.linen, .metal: P.black], styles: [.scandinavian, .modern],
            words: "drapes window", flex: .much, mount: .wall),
        CatalogItem(
            "curtains-dark", "Blackout Curtains", .decor, [.living, .bedroom, .kids], .curtain,
            cm(200, 14, 250), [.body: P.charcoal, .metal: P.brass], styles: [.classic, .modern],
            words: "drapes window", flex: .much, mount: .wall),
        CatalogItem(
            "blind", "Venetian Blind", .decor, [.kitchen, .office, .bathroom, .bedroom, .living], .blind,
            cm(120, 5, 140), [.body: P.white, .frame: P.white], words: "window shade slats", flex: .much,
            mount: .wall, elevation: 0.85),
        CatalogItem(
            "radiator", "Radiator", .heating,
            [.living, .bedroom, .kitchen, .office, .hallway, .kids, .bathroom], .radiator, cm(100, 10, 60),
            [.body: P.whiteMetal, .legs: P.gray], words: "heater", flex: .much, mount: .wall, elevation: 0.12),
        CatalogItem(
            "radiator-tall", "Tall Radiator", .heating, [.living, .kitchen, .hallway], .radiator,
            cm(50, 10, 180), [.body: P.graphite, .legs: P.black], styles: [.modern, .industrial],
            words: "heater vertical", flex: .much, mount: .wall, elevation: 0.12),
        CatalogItem(
            "boiler", "Wall Boiler", .heating, [.kitchen, .bathroom, .laundry, .storage], .box,
            cm(44, 34, 72),
            [.body: P.whiteMetal], words: "gas hot water heater", flex: .some, mount: .wall, elevation: 1.3),
        CatalogItem(
            "air-conditioner", "Wall Air Conditioner", .heating, [.living, .bedroom, .office, .kids],
            .airConditioner, cm(85, 21, 30),
            [.body: P.whitePlastic, .screen: P.plastic, .light: P.warmLight], words: "ac cooling split",
            flex: .some, mount: .wall, elevation: 2.15),
    ]

    // MARK: Outdoor

    static let outdoor: [CatalogItem] = [
        CatalogItem(
            "outdoor-sofa", "Outdoor Sofa", .outdoor, [.balcony], .sofa(.init(seats: 2, arms: .slim)),
            cm(150, 78, 72), [.body: P.teak, .seat: P.cotton, .cushions: P.cotton, .legs: P.teak],
            words: "balcony terrace couch"),
        CatalogItem(
            "outdoor-armchair", "Outdoor Armchair", .outdoor, [.balcony], .sofa(.init(seats: 1, arms: .slim)),
            cm(80, 78, 72), [.body: P.teak, .seat: P.cotton, .cushions: P.cotton, .legs: P.teak],
            words: "balcony terrace chair"),
        CatalogItem(
            "bistro-table", "Bistro Table", .outdoor, [.balcony, .kitchen],
            .table(.init(top: .oval, legs: .pedestal)), cm(60, 60, 72), [.top: P.black, .legs: P.black],
            styles: [.classic, .industrial], words: "balcony small round"),
        CatalogItem(
            "bistro-chair", "Bistro Chair", .outdoor, [.balcony, .kitchen], .chair(.wood), cm(42, 46, 82),
            [.seat: P.teak, .frame: P.black], styles: [.classic, .industrial], words: "balcony folding"),
        CatalogItem(
            "outdoor-table", "Outdoor Dining Table", .outdoor, [.balcony],
            .table(.init(top: .rectangle, legs: .straight)), cm(150, 85, 74), [.top: P.teak, .legs: P.teak],
            words: "balcony terrace", flex: .much),
        CatalogItem(
            "outdoor-side-table", "Outdoor Side Table", .outdoor, [.balcony],
            .table(.init(top: .oval, legs: .pedestal)), cm(45, 45, 45),
            [.top: P.concrete, .legs: P.concrete], words: "balcony terrace"),
        CatalogItem(
            "garden-bench", "Garden Bench", .outdoor, [.balcony], .bench(hasBack: true), cm(130, 58, 86),
            [.seat: P.teak, .legs: P.teak], styles: [.classic], words: "balcony seat", flex: .some),
        CatalogItem(
            "lounger", "Lounger", .outdoor, [.balcony], .lounger, cm(68, 195, 85),
            [.frame: P.teak, .seat: P.cotton], words: "sun bed terrace"),
        CatalogItem(
            "parasol", "Parasol", .outdoor, [.balcony], .parasol, cm(270, 270, 245),
            [.body: P.linen, .frame: P.ash, .metal: P.concrete], words: "umbrella shade"),
        CatalogItem(
            "grill", "Kettle Grill", .outdoor, [.balcony], .grill, cm(60, 60, 105),
            [.body: P.graphite, .metal: P.steel, .legs: P.steel, .handles: P.oak], words: "barbecue bbq"),
        CatalogItem(
            "planter", "Planter Box", .outdoor, [.balcony], .planter, cm(80, 30, 75),
            [.body: P.teak, .leaves: P.green, .accent: P.soil], words: "plants herbs", flex: .much),
        CatalogItem(
            "planter-long", "Long Planter", .outdoor, [.balcony], .planter, cm(120, 35, 90),
            [.body: P.graphite, .leaves: P.darkGreen, .accent: P.soil], words: "plants hedge", flex: .much),
        CatalogItem(
            "outdoor-rug", "Outdoor Rug", .outdoor, [.balcony], .rug(isRound: false), cm(120, 180, 0.8),
            rug(P.charcoal, P.cotton), words: "carpet balcony", flex: .much),
        CatalogItem(
            "outdoor-plant", "Potted Olive Tree", .outdoor, [.balcony], .plant(.ficus), cm(70, 70, 150),
            plant(P.paleGreen, P.terracotta), styles: [.classic], words: "plant tree"),
    ]
}
