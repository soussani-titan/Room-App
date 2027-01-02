import SDCore

extension Catalog {
    private typealias P = Palette
    private typealias Cabinet = Shape.Cabinet
    private typealias Row = Shape.Cabinet.Row

    static func wood(_ body: Finish, _ front: Finish? = nil, handles: Finish = P.black, legs: Finish? = nil)
        -> [Slot: Finish]
    {
        [
            .body: body, .front: front ?? body, .top: body, .handles: handles, .legs: legs ?? body,
            .glass: P.clear,
        ]
    }

    private static func open(_ count: Int) -> [Row] { Array(repeating: Row(.open), count: count) }

    static let storage: [CatalogItem] = [
        // TV units
        CatalogItem(
            "tv-unit", "TV Unit", .storage, [.living],
            .cabinet(
                .init(
                    [.init([.init(.drawer)]), .init([.init(.open), .init(.open)]), .init([.init(.drawer)])],
                    base: .legs, handle: .none)), cm(160, 40, 50), wood(P.oak, P.white, legs: P.oak),
            styles: [.scandinavian], words: "media sideboard", flex: .much),
        CatalogItem(
            "tv-unit-long", "Long TV Unit", .storage, [.living],
            .cabinet(.grid(4, [Row(.door)], handle: .none)), cm(240, 42, 45), wood(P.walnut), words: "media",
            flex: .much),
        CatalogItem(
            "tv-unit-hanging", "Hanging TV Unit", .storage, [.living],
            .cabinet(.grid(3, [Row(.door)], base: .none, handle: .none)), cm(180, 38, 35), wood(P.white),
            words: "media floating", flex: .much, mount: .wall, elevation: 0.25),
        CatalogItem(
            "media-wall", "Media Wall", .storage, [.living],
            .cabinet(
                .init(
                    [
                        .init([Row(.open), Row(.open), Row(.open), Row(.door, 1.2)], width: 0.6),
                        .init([Row(.open, 3.8), Row(.drawer, 0.9)], width: 1.9),
                        .init([Row(.open), Row(.open), Row(.open), Row(.door, 1.2)], width: 0.6),
                    ], handle: .none)), cm(300, 42, 220), wood(P.oak, P.white), words: "tv wall unit",
            flex: .much),

        // Shelves and bookcases
        CatalogItem(
            "bookcase", "Bookcase", .storage, [.living, .office, .bedroom], .cabinet(.grid(1, open(6))),
            cm(80, 28, 200), wood(P.white), styles: [.scandinavian, .classic], words: "shelf books",
            flex: .much),
        CatalogItem(
            "bookcase-wide", "Wide Bookcase", .storage, [.living, .office], .cabinet(.grid(3, open(5))),
            cm(180, 32, 200), wood(P.oak), words: "shelf books library", flex: .much),
        CatalogItem(
            "bookcase-doors", "Bookcase With Doors", .storage, [.living, .office],
            .cabinet(.grid(2, open(3) + [Row(.door, 1.4)])), cm(100, 36, 200),
            wood(P.cream, handles: P.brass), styles: [.classic], words: "shelf books", flex: .much),
        CatalogItem(
            "bookcase-glass", "Glass-Door Cabinet", .storage, [.living, .kitchen],
            .cabinet(.grid(2, [Row(.glassDoor, 2.4), Row(.drawer, 0.5)], base: .legs)), cm(100, 40, 190),
            wood(P.blackWood, handles: P.brass), styles: [.classic], words: "display vitrine dining",
            flex: .much),
        CatalogItem(
            "cube-shelf-4", "Cube Shelf, 2 by 2", .storage, [.living, .kids, .office],
            .cabinet(.grid(2, open(2), base: .none)), cm(76, 39, 76), wood(P.white), styles: [.scandinavian],
            words: "bookcase", flex: .much),
        CatalogItem(
            "cube-shelf-8", "Cube Shelf, 2 by 4", .storage, [.living, .kids, .office],
            .cabinet(.grid(2, open(4), base: .none)), cm(76, 39, 146), wood(P.white), styles: [.scandinavian],
            words: "bookcase", flex: .much),
        CatalogItem(
            "room-divider", "Open Room Divider", .storage, [.living, .office],
            .cabinet(.grid(4, open(4), base: .none, hasBack: false)), cm(150, 35, 150), wood(P.oak),
            styles: [.scandinavian, .japandi], words: "shelf bookcase", flex: .much),
        CatalogItem(
            "wall-shelf", "Wall Shelf", .storage, [.living, .kitchen, .bedroom, .bathroom, .office, .kids],
            .box, cm(90, 22, 3), [.body: P.oak], styles: [.scandinavian], words: "floating board",
            flex: .much, mount: .wall, elevation: 1.5),
        CatalogItem(
            "wall-cubes", "Hanging Shelf", .storage, [.living, .kids, .office],
            .cabinet(.grid(3, open(2), base: .none)), cm(110, 25, 70), wood(P.oak), styles: [.scandinavian],
            words: "wall bookcase", flex: .much, mount: .wall, elevation: 1.3),
        CatalogItem(
            "storage-rack", "Storage Rack", .storage, [.storage, .laundry, .other],
            .cabinet(.grid(1, open(5), base: .none, hasBack: false)), cm(90, 40, 180), wood(P.steel),
            styles: [.industrial], words: "shelf garage pantry", flex: .much),

        // Sideboards and chests
        CatalogItem(
            "sideboard", "Sideboard", .storage, [.living, .hallway, .kitchen],
            .cabinet(
                .init(
                    [
                        .init([Row(.door)]), .init([Row(.drawer), Row(.drawer), Row(.drawer)]),
                        .init([Row(.door)]),
                    ], base: .legs, hasTop: true)), cm(160, 42, 78), wood(P.walnut, handles: P.brass),
            styles: [.scandinavian, .modern], words: "buffet credenza dining", flex: .much),
        CatalogItem(
            "sideboard-white", "White Sideboard", .storage, [.living, .hallway],
            .cabinet(.grid(4, [Row(.door)], handle: .none)), cm(180, 40, 75), wood(P.white),
            words: "buffet credenza", flex: .much),
        CatalogItem(
            "chest-3", "Three-Drawer Chest", .storage, [.bedroom, .hallway, .kids],
            .cabinet(.grid(1, [Row(.drawer), Row(.drawer), Row(.drawer)], hasTop: true)), cm(80, 46, 78),
            wood(P.white, handles: P.steel), styles: [.scandinavian], words: "dresser commode", flex: .much),
        CatalogItem(
            "chest-6", "Six-Drawer Chest", .storage, [.bedroom],
            .cabinet(.grid(2, [Row(.drawer), Row(.drawer), Row(.drawer)], hasTop: true)), cm(160, 48, 78),
            wood(P.oak), styles: [.scandinavian, .modern], words: "dresser commode", flex: .much),
        CatalogItem(
            "chest-tall", "Tall Chest", .storage, [.bedroom, .hallway],
            .cabinet(
                .grid(1, Array(repeating: Row(.drawer), count: 5), base: .legs, handle: .knob, hasTop: true)),
            cm(60, 45, 120), wood(P.sage, handles: P.brass), styles: [.classic],
            words: "dresser commode drawers", flex: .much),

        // Wardrobes
        CatalogItem(
            "wardrobe-2", "Two-Door Wardrobe", .storage, [.bedroom, .kids], .cabinet(.grid(1, [Row(.door)])),
            cm(100, 60, 210), wood(P.white, handles: P.steel), words: "closet", flex: .much),
        CatalogItem(
            "wardrobe-3", "Three-Door Wardrobe", .storage, [.bedroom], .cabinet(.grid(3, [Row(.door)])),
            cm(150, 60, 220), wood(P.oak), styles: [.scandinavian], words: "closet", flex: .much),
        CatalogItem(
            "wardrobe-4", "Four-Door Wardrobe", .storage, [.bedroom],
            .cabinet(.grid(4, [Row(.door, 4), Row(.drawer, 0.8)])), cm(200, 60, 235),
            wood(P.cream, handles: P.brass), styles: [.classic], words: "closet", flex: .much),
        CatalogItem(
            "wardrobe-open", "Open Wardrobe", .storage, [.bedroom, .hallway],
            .cabinet(
                .init(
                    [
                        .init([Row(.open, 0.4), Row(.open, 2), Row(.drawer, 0.4)], width: 1.4),
                        .init(open(5)),
                    ], handle: .none)), cm(160, 50, 210), wood(P.oak), styles: [.japandi, .scandinavian],
            words: "closet walk-in", flex: .much),

        // Hallway
        CatalogItem(
            "shoe-cabinet", "Shoe Cabinet", .storage, [.hallway],
            .cabinet(.grid(1, [Row(.drawer), Row(.drawer), Row(.drawer)], handle: .none)), cm(60, 24, 120),
            wood(P.white), words: "shoes", flex: .much),
        CatalogItem(
            "shoe-bench", "Shoe Bench", .storage, [.hallway], .cabinet(.grid(3, open(2), base: .none)),
            cm(100, 35, 46), wood(P.oak), styles: [.scandinavian], words: "shoes seat", flex: .much),
        CatalogItem(
            "coat-rack", "Coat Stand", .storage, [.hallway], .coatRack, cm(45, 45, 175), [.frame: P.oak],
            styles: [.scandinavian], words: "hanger hook"),
        CatalogItem(
            "hall-cabinet", "Hall Cabinet", .storage, [.hallway],
            .cabinet(.init([.init([Row(.door)]), .init([Row(.open, 3), Row(.open, 0.6)])], handle: .none)),
            cm(120, 40, 205), wood(P.graphite, P.oak), words: "coats wardrobe", flex: .much),
    ]

    // MARK: Dining

    private static func chair(_ seat: Finish, _ legs: Finish = P.oak) -> [Slot: Finish] {
        [.seat: seat, .legs: legs, .frame: legs]
    }

    static let dining: [CatalogItem] = [
        CatalogItem(
            "dining-table-4", "Dining Table for 4", .tables, [.kitchen, .living],
            .table(.init(top: .rectangle, legs: .straight)), cm(120, 75, 75), [.top: P.oak, .legs: P.oak],
            styles: [.scandinavian], words: "eat", flex: .much),
        CatalogItem(
            "dining-table-6", "Dining Table for 6", .tables, [.kitchen, .living],
            .table(.init(top: .rectangle, legs: .frame)), cm(180, 90, 75), [.top: P.walnut, .legs: P.black],
            styles: [.industrial, .modern], words: "eat", flex: .much),
        CatalogItem(
            "dining-table-8", "Dining Table for 8", .tables, [.kitchen, .living],
            .table(.init(top: .rectangle, legs: .trestle)), cm(220, 95, 75), [.top: P.oak, .legs: P.oak],
            styles: [.classic, .japandi], words: "eat farmhouse", flex: .much),
        CatalogItem(
            "dining-table-10", "Dining Table for 10", .tables, [.kitchen, .living],
            .table(.init(top: .rounded, legs: .pedestal)), cm(280, 105, 75),
            [.top: P.marble, .legs: P.black], words: "eat marble", flex: .much),
        CatalogItem(
            "dining-table-round", "Round Dining Table", .tables, [.kitchen, .living],
            .table(.init(top: .oval, legs: .pedestal)), cm(110, 110, 75), [.top: P.white, .legs: P.white],
            styles: [.modern, .scandinavian], words: "eat tulip", flex: .much),
        CatalogItem(
            "dining-table-oval", "Oval Dining Table", .tables, [.kitchen, .living],
            .table(.init(top: .oval, legs: .splayed)), cm(180, 95, 75), [.top: P.ash, .legs: P.ash],
            styles: [.japandi, .scandinavian], words: "eat", flex: .much),
        CatalogItem(
            "dining-table-small", "Small Square Table", .tables, [.kitchen],
            .table(.init(top: .rectangle, legs: .splayed)), cm(75, 75, 75), [.top: P.white, .legs: P.oak],
            styles: [.scandinavian], words: "eat breakfast", flex: .much),
        CatalogItem(
            "bar-table", "Bar Table", .tables, [.kitchen], .table(.init(top: .rectangle, legs: .frame)),
            cm(120, 45, 105), [.top: P.oak, .legs: P.black], styles: [.industrial], words: "high counter",
            flex: .much),
        CatalogItem(
            "dining-chair-wood", "Wooden Chair", .seating, [.kitchen, .living], .chair(.wood), cm(45, 50, 84),
            chair(P.oak), styles: [.scandinavian, .classic], words: "dining"),
        CatalogItem(
            "dining-chair-black", "Black Wooden Chair", .seating, [.kitchen, .living], .chair(.wood),
            cm(45, 50, 84), chair(P.blackWood, P.blackWood), styles: [.japandi, .modern], words: "dining"),
        CatalogItem(
            "dining-chair-shell", "Shell Chair", .seating, [.kitchen, .living, .office], .chair(.shell),
            cm(48, 54, 82), chair(P.whitePlastic), styles: [.scandinavian, .modern], words: "dining"),
        CatalogItem(
            "dining-chair-upholstered", "Upholstered Chair", .seating, [.kitchen, .living],
            .chair(.upholstered), cm(50, 58, 86), chair(P.wool, P.blackWood), styles: [.modern, .classic],
            words: "dining soft"),
        CatalogItem(
            "dining-chair-velvet", "Velvet Chair", .seating, [.kitchen, .living, .bedroom],
            .chair(.upholstered), cm(52, 58, 84), chair(P.forest, P.brass), styles: [.classic],
            words: "dining soft"),
        CatalogItem(
            "dining-chair-wire", "Wire Chair", .seating, [.kitchen, .living, .balcony], .chair(.wire),
            cm(52, 54, 82), chair(P.black, P.black), styles: [.industrial], words: "dining metal"),
        CatalogItem(
            "bar-stool", "Bar Stool", .seating, [.kitchen], .stool(.bar), cm(40, 40, 65),
            chair(P.cognac, P.black), styles: [.industrial, .modern], words: "counter high"),
        CatalogItem(
            "bar-stool-back", "Bar Stool With Back", .seating, [.kitchen], .stool(.barWithBack),
            cm(45, 47, 92), chair(P.wool, P.black), words: "counter high"),
        CatalogItem(
            "stool", "Wooden Stool", .seating, [.kitchen, .bathroom, .kids, .hallway], .stool(.low),
            cm(36, 36, 45), chair(P.oak), styles: [.scandinavian, .japandi], words: "seat"),
        CatalogItem(
            "dining-bench", "Dining Bench", .seating, [.kitchen, .hallway], .bench(hasBack: false),
            cm(140, 36, 45), chair(P.oak), styles: [.scandinavian, .japandi], words: "seat", flex: .much),
    ]
}
