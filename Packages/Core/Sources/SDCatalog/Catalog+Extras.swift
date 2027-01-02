import SDCore

/// What makes a home somebody's own, and what stands around in most homes.
extension Catalog {
    private typealias P = Palette
    private typealias Row = Shape.Cabinet.Row

    static let extras: [CatalogItem] = machines + sports + family + moreLamps + ornaments + outside

    private static let inside: Set<RoomType> = [.living, .bedroom, .kitchen, .office, .hallway, .kids]

    private static func machine(_ body: Finish, _ grip: Finish = P.plastic) -> [Slot: Finish] {
        [
            .body: body, .front: body, .legs: P.plastic, .handles: grip, .screen: P.screen, .metal: P.chrome,
            .frame: P.plastic, .glass: P.darkGlass, .accent: P.plastic,
        ]
    }

    private static let machines: [CatalogItem] = [
        CatalogItem(
            "cooker-60", "Cooker 60 cm", .appliances, [.kitchen], .cooker(zones: 4), cm(60, 64, 90),
            steelAppliance, words: "stove range oven hob freestanding"),
        CatalogItem(
            "cooker-50", "Slim Cooker 50 cm", .appliances, [.kitchen], .cooker(zones: 4), cm(50, 62, 86),
            whiteAppliance, words: "stove range oven hob freestanding small"),
        CatalogItem(
            "cooker-90", "Range Cooker 90 cm", .appliances, [.kitchen], .cooker(zones: 6), cm(90, 66, 91),
            steelAppliance.merging([.front: P.graphite, .handles: P.brass]) { $1 },
            styles: [.classic, .industrial], words: "stove range oven hob freestanding wide"),
        CatalogItem(
            "kettle", "Kettle", .appliances, [.kitchen, .office], .gadget(.kettle), cm(23, 17, 24),
            machine(P.steel), words: "tea water electric", mount: .surface, elevation: 0.9),
        CatalogItem(
            "toaster", "Toaster", .appliances, [.kitchen], .gadget(.toaster), cm(29, 17, 19),
            machine(P.cream), styles: [.classic, .scandinavian], words: "bread", mount: .surface,
            elevation: 0.9),
        CatalogItem(
            "coffee-machine", "Coffee Machine", .appliances, [.kitchen, .office], .gadget(.coffeeMachine),
            cm(26, 42, 35), machine(P.plastic), words: "espresso", mount: .surface, elevation: 0.9),
        CatalogItem(
            "stand-mixer", "Stand Mixer", .appliances, [.kitchen], .gadget(.mixer), cm(22, 36, 36),
            machine(P.sage), styles: [.classic], words: "baking food processor", mount: .surface,
            elevation: 0.9),
        CatalogItem(
            "chest-freezer", "Chest Freezer", .appliances, [.kitchen, .storage, .laundry],
            .gadget(.chestFreezer),
            cm(95, 60, 85), machine(P.whiteMetal), words: "deep freeze box", flex: .much),
        CatalogItem(
            "water-heater", "Electric Water Heater", .heating, [.bathroom, .kitchen, .laundry, .storage],
            .waterHeater, cm(45, 47, 85), machine(P.whiteMetal), words: "boiler tank hot water round",
            mount: .wall, elevation: 1.5),
        CatalogItem(
            "water-heater-small", "Small Water Heater", .heating, [.kitchen, .toilet, .bathroom],
            .waterHeater, cm(34, 34, 45), machine(P.whiteMetal), words: "boiler tank hot water under sink",
            mount: .wall, elevation: 1.5),
        CatalogItem(
            "laptop", "Laptop", .electronics, [.office, .living, .bedroom], .gadget(.computer),
            cm(33, 30, 22), machine(Finish(.metal, 0x8E9196)), words: "computer notebook", flex: .fixed,
            mount: .surface, elevation: 0.75),
        CatalogItem(
            "projector", "Projector", .electronics, [.living, .office, .bedroom], .gadget(.projector),
            cm(33, 26, 11), machine(P.whitePlastic), words: "beamer cinema film", mount: .surface,
            elevation: 0.8),
        CatalogItem(
            "projector-screen", "Projector Screen", .electronics, [.living, .office, .bedroom],
            .gadget(.projectorScreen), cm(234, 9, 150),
            [.frame: P.whiteMetal, .screen: P.screen, .body: P.white], words: "beamer cinema film canvas",
            flex: .much, mount: .wall, elevation: 0.8),
        CatalogItem(
            "speaker-small", "Small Speaker", .electronics, inside, .gadget(.speakerSmall), cm(12, 12, 17),
            machine(P.charcoal), words: "audio music smart", mount: .surface, elevation: 0.75),
    ]

    private static func gym(_ body: Finish = P.plastic) -> [Slot: Finish] {
        [
            .body: body, .frame: P.graphite, .screen: P.screen, .metal: P.steel, .handles: P.plastic,
            .seat: P.blackLeather,
        ]
    }

    private static let sports: [CatalogItem] = [
        CatalogItem(
            "treadmill", "Treadmill", .sport, [.living, .office, .bedroom, .storage], .sport(.treadmill),
            cm(80, 175, 135), gym(), words: "gym fitness running exercise"),
        CatalogItem(
            "exercise-bike", "Exercise Bike", .sport, [.living, .office, .bedroom, .storage], .sport(.bike),
            cm(52, 115, 120), gym(P.graphite), words: "gym fitness cycling spinning"),
        CatalogItem(
            "rowing-machine", "Rowing Machine", .sport, [.living, .office, .storage], .sport(.rower),
            cm(61, 240, 100), gym(), words: "gym fitness exercise"),
        CatalogItem(
            "weight-bench", "Weight Bench", .sport, [.office, .storage, .bedroom], .sport(.weightBench),
            cm(160, 145, 120), gym(), words: "gym fitness barbell exercise"),
        CatalogItem(
            "dumbbell-rack", "Dumbbell Rack", .sport, [.office, .storage, .bedroom], .sport(.dumbbells),
            cm(100, 45, 75), gym(), words: "gym fitness weights exercise"),
        CatalogItem(
            "yoga-mat", "Yoga Mat", .sport, [.living, .bedroom, .office], .rug(isRound: false),
            cm(61, 180, 0.6), [.body: P.sage, .accent: P.sage], words: "gym fitness exercise", flex: .some),
        CatalogItem(
            "pool-table", "Pool Table", .sport, [.living, .storage], .sport(.poolTable), cm(145, 260, 80),
            [.body: P.walnut, .legs: P.walnut, .top: Finish(.fabric, 0x2F6B4F), .screen: P.plastic],
            styles: [.classic], words: "billiards snooker game"),
        CatalogItem(
            "table-tennis", "Table Tennis Table", .sport, [.living, .storage, .balcony], .sport(.tableTennis),
            cm(274, 152.5, 91.25),
            [
                .top: Finish(.lacquer, 0x2D5A86), .legs: P.graphite, .accent: P.white,
                .screen: Finish(.fabric, 0x24272B),
            ], words: "ping pong game", flex: .fixed),
    ]

    private static let family: [CatalogItem] = [
        CatalogItem(
            "high-chair", "High Chair", .seating, [.kitchen, .living, .kids], .highChair, cm(54, 58, 94),
            [.seat: P.white, .top: P.white, .legs: P.oak], styles: [.scandinavian],
            words: "baby child feeding"
        ),
        CatalogItem(
            "changing-table", "Changing Table", .storage, [.kids, .bedroom, .bathroom],
            .cabinet(.grid(2, [Row(.drawer), Row(.drawer), Row(.drawer)], base: .legs, hasTop: true)),
            cm(108, 78, 92), wood(P.white, handles: P.brass), styles: [.scandinavian],
            words: "baby nappy diaper dresser"),
        CatalogItem(
            "gaming-chair", "Gaming Chair", .seating, [.office, .kids, .bedroom], .officeChair,
            cm(70, 70, 130),
            [.seat: Finish(.leather, 0x8C2F2B), .legs: P.plastic, .metal: P.black],
            words: "desk swivel office"),
        CatalogItem(
            "pet-bed", "Pet Bed", .decor, inside, .pet(.bed), cm(80, 60, 20),
            [.body: P.wool, .seat: P.cotton], styles: [.scandinavian], words: "dog cat basket", flex: .much),
        CatalogItem(
            "cat-tree", "Cat Tree", .decor, [.living, .bedroom, .office, .balcony], .pet(.catTree),
            cm(60, 50, 145), [.body: P.cotton, .frame: P.linen], words: "pet scratching post"),
        CatalogItem(
            "aquarium", "Aquarium on a Stand", .decor, [.living, .office, .hallway], .pet(.aquarium),
            cm(100, 42, 130),
            [
                .body: P.blackWood, .frame: P.plastic, .glass: P.clear, .accent: P.linen, .leaves: P.green,
                .light: Finish(.glow, 0xF2F8FF), .handles: P.steel,
            ], words: "fish tank pet", flex: .much),
    ]

    private static func lit(_ frame: Finish, _ shade: Finish = P.paper) -> [Slot: Finish] {
        [.frame: frame, .shade: shade, .light: P.warmLight]
    }

    private static let moreLamps: [CatalogItem] = [
        CatalogItem(
            "pendant-cluster", "Cluster Pendant", .lighting, [.living, .kitchen, .hallway, .bedroom],
            .lamp(.cluster), cm(42, 42, 100), lit(P.brass), styles: [.modern, .classic],
            words: "hanging light balls three", flex: .much, mount: .ceiling),
        CatalogItem(
            "pendant-ring", "Ring Pendant", .lighting, [.living, .kitchen, .office, .bedroom], .lamp(.ring),
            cm(80, 80, 110), lit(P.black), words: "hanging light led circle round", flex: .much,
            mount: .ceiling),
        CatalogItem(
            "ceiling-panel", "Flat Ceiling Panel", .lighting, [.kitchen, .office, .bathroom, .hallway],
            .lamp(.panel), cm(60, 60, 5), lit(P.white), words: "led square flush", flex: .much,
            mount: .ceiling),
        CatalogItem(
            "ceiling-panel-long", "Long Ceiling Panel", .lighting, [.kitchen, .office, .laundry, .storage],
            .lamp(.panel), cm(120, 30, 5), lit(P.white), words: "led flush", flex: .much, mount: .ceiling),
        CatalogItem(
            "ceiling-fan", "Ceiling Fan With Light", .lighting, [.living, .bedroom, .office, .balcony],
            .lamp(.fan), cm(132, 132, 40), lit(P.black, P.walnut), styles: [.modern, .classic],
            words: "ventilator cooling", flex: .some, mount: .ceiling),
        CatalogItem(
            "wall-lamp-tube", "Up and Down Wall Lamp", .lighting, [.living, .bedroom, .hallway, .balcony],
            .lamp(.upDown), cm(9, 12, 20), lit(P.black), words: "sconce light cylinder outdoor", flex: .some,
            mount: .wall, elevation: 1.6),
        CatalogItem(
            "picture-lamp", "Picture Lamp", .lighting, [.living, .hallway, .bedroom, .office],
            .lamp(.overPicture), cm(45, 20, 9), lit(P.brass), styles: [.classic, .modern],
            words: "art light wall", flex: .much, mount: .wall, elevation: 1.95),
        CatalogItem(
            "mirror-lamp", "Mirror Lamp", .lighting, [.bathroom, .toilet, .hallway], .lamp(.overPicture),
            cm(60, 12, 6), lit(P.chrome), words: "bathroom light wall", flex: .much, mount: .wall,
            elevation: 1.95),
        CatalogItem(
            "led-strip", "LED Strip", .lighting, inside.union([.bathroom]), .lamp(.strip), cm(200, 1.5, 1.5),
            lit(P.steel), words: "light tape cove shelf under cabinet", flex: .much, mount: .wall,
            elevation: 1.4),
        CatalogItem(
            "desk-lamp", "Desk Lamp", .lighting, [.office, .kids, .bedroom], .lamp(.arc), cm(50, 18, 55),
            lit(P.graphite, P.graphite), words: "table reading work light", mount: .surface, elevation: 0.75),
        CatalogItem(
            "floor-lamp-globe", "Floor Globe Lamp", .lighting, [.living, .bedroom, .kids, .balcony],
            .lamp(.globe), cm(40, 40, 43), lit(P.oak), styles: [.scandinavian, .japandi],
            words: "standing light ball"),
    ]

    private static func prints(_ frame: Finish, _ colors: [UInt32]) -> [Slot: Finish] {
        [
            .frame: frame, .body: P.cotton, .seat: Finish(.fabric, colors[0]),
            .cushions: Finish(.fabric, colors[1]), .front: Finish(.fabric, colors[2]),
            .accent: Finish(.fabric, colors[3]),
        ]
    }

    private static let ornaments: [CatalogItem] = [
        CatalogItem(
            "books", "Row of Books", .decor, inside, .ornament(.books), cm(40, 17, 25),
            [
                .body: Finish(.fabric, 0xB9573F), .front: Finish(.fabric, 0x31475E), .accent: P.cotton,
                .cushions: Finish(.fabric, 0xC79A45),
            ], words: "shelf reading library", flex: .much, mount: .surface, elevation: 0.75),
        CatalogItem(
            "candles", "Candles on a Tray", .decor, [.living, .bedroom, .bathroom], .ornament(.candles),
            cm(32, 14, 16), [.frame: P.brass, .body: P.cotton, .light: P.warmLight],
            styles: [.classic, .scandinavian], words: "light cosy", mount: .surface, elevation: 0.75),
        CatalogItem(
            "basket", "Woven Basket", .decor, inside.union([.bathroom, .laundry]), .ornament(.basket),
            cm(38, 38, 34), [.body: P.ash, .handles: P.oak], styles: [.scandinavian, .japandi],
            words: "storage blanket rattan", flex: .much),
        CatalogItem(
            "cushion", "Cushion", .decor, [.living, .bedroom, .kids, .office], .ornament(.cushion),
            cm(48, 30, 44), [.body: P.rust], words: "pillow throw sofa", mount: .surface, elevation: 0.45),
        CatalogItem(
            "gallery-wall", "Wall of Pictures", .decor, inside, .ornament(.gallery), cm(140, 3, 95),
            prints(P.blackWood, [0xD8C6AE, 0x6E8A86, 0xB5654A, 0x39424C]), styles: [.scandinavian, .modern],
            words: "art frames gallery photos", flex: .much, mount: .wall, elevation: 1.1),
        CatalogItem(
            "gallery-wall-oak", "Family Photos", .decor, inside, .ornament(.gallery), cm(100, 3, 75),
            prints(P.oak, [0x8D9AA3, 0xC9B8A3, 0x5F6B62, 0xA88E79]), styles: [.classic, .scandinavian],
            words: "art frames gallery pictures", flex: .much, mount: .wall, elevation: 1.2),
        CatalogItem(
            "christmas-tree", "Christmas Tree", .decor, [.living, .hallway], .ornament(.tree),
            cm(115, 115, 190),
            [
                .leaves: P.darkGreen, .pot: P.terracotta, .frame: P.walnut, .accent: P.hotRed,
                .metal: P.brass,
                .light: P.warmLight,
            ], styles: [.classic], words: "xmas holiday fir", flex: .much),
        CatalogItem(
            "mirror-oval", "Oval Mirror", .decor, [.hallway, .bathroom, .bedroom, .living],
            .picture(isMirror: true, isRound: true), cm(50, 3, 80), [.frame: P.black, .glass: P.mirror],
            styles: [.modern, .industrial], words: "glass wall", flex: .much, mount: .wall, elevation: 1.15),
        CatalogItem(
            "floor-vase", "Floor Vase", .decor, [.living, .hallway, .bedroom], .vase, cm(28, 28, 65),
            [.body: P.terracotta], styles: [.japandi, .classic], words: "flowers pampas tall"),
    ]

    private static let outside: [CatalogItem] = [
        CatalogItem(
            "swing-chair", "Hanging Egg Chair", .outdoor, [.balcony, .living], .sport(.swing),
            cm(105, 105, 198), [.frame: P.graphite, .body: P.teak, .seat: P.cotton, .cushions: P.linen],
            words: "swing balcony terrace basket hammock"),
        CatalogItem(
            "fire-bowl", "Fire Bowl", .outdoor, [.balcony], .ornament(.fireBowl), cm(70, 70, 55),
            [.body: P.graphite, .legs: P.black, .frame: P.walnut, .light: Finish(.glow, 0xFFB267)],
            styles: [.industrial], words: "pit terrace garden"),
        CatalogItem(
            "outdoor-chair", "Outdoor Dining Chair", .outdoor, [.balcony], .chair(.wire), cm(54, 56, 82),
            [.seat: P.graphite, .frame: P.graphite, .legs: P.graphite],
            styles: [.modern, .industrial], words: "balcony terrace garden"),
        CatalogItem(
            "outdoor-storage", "Cushion Box", .outdoor, [.balcony], .ottoman, cm(120, 55, 60),
            [.seat: P.graphite, .legs: P.black], words: "storage balcony terrace bench", flex: .much),
        CatalogItem(
            "outdoor-bar-table", "Balcony Bar Table", .outdoor, [.balcony],
            .table(.init(top: .rectangle, legs: .frame)), cm(120, 40, 105), [.top: P.teak, .legs: P.black],
            words: "terrace high", flex: .much),
        CatalogItem(
            "drying-rack", "Drying Rack", .storage, [.laundry, .balcony, .bathroom], .towelRadiator,
            cm(60, 30, 130), [.body: P.whiteMetal], words: "laundry clothes airer", flex: .some),
    ]
}
