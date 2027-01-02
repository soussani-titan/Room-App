import SDCore

extension Catalog {
    private typealias P = Palette

    private static func sofa(_ fabric: Finish, _ cushions: Finish? = nil, legs: Finish = P.oak) -> [Slot:
        Finish]
    {
        [.body: fabric, .seat: fabric, .cushions: cushions ?? fabric, .legs: legs]
    }

    static let living: [CatalogItem] = [
        // Sofas
        CatalogItem(
            "sofa-2", "Two-Seat Sofa", .seating, [.living, .office], .sofa(.init(seats: 2)), cm(160, 88, 82),
            sofa(P.wool), styles: [.scandinavian, .modern], words: "couch loveseat"),
        CatalogItem(
            "sofa-3", "Three-Seat Sofa", .seating, [.living], .sofa(.init(seats: 3)), cm(215, 92, 82),
            sofa(P.linen), styles: [.scandinavian, .modern], words: "couch"),
        CatalogItem(
            "sofa-3-wide-arms", "Wide-Arm Sofa", .seating, [.living],
            .sofa(.init(seats: 3, arms: .wide, hasTallLegs: false)), cm(240, 98, 78),
            sofa(P.charcoal, legs: P.blackWood), words: "couch lounge"),
        CatalogItem(
            "sofa-round-arms", "Round-Arm Sofa", .seating, [.living], .sofa(.init(seats: 2, arms: .round)),
            cm(185, 92, 84), sofa(P.forest, legs: P.walnut), styles: [.classic], words: "couch velvet"),
        CatalogItem(
            "sofa-leather", "Leather Sofa", .seating, [.living, .office], .sofa(.init(seats: 3)),
            cm(208, 90, 80), sofa(P.cognac, legs: P.black), styles: [.industrial, .modern], words: "couch"),
        CatalogItem(
            "sofa-armless", "Sofa Without Arms", .seating, [.living, .office],
            .sofa(.init(seats: 2, arms: .none)), cm(140, 86, 78), sofa(P.blue), styles: [.scandinavian],
            words: "couch small"),
        CatalogItem(
            "sofa-chaise-right", "Corner Sofa, Long Seat Right", .seating, [.living],
            .sofa(.init(seats: 3, chaise: .right)), cm(255, 160, 82), sofa(P.wool, P.linen),
            styles: [.scandinavian, .modern], words: "couch sectional chaise"),
        CatalogItem(
            "sofa-chaise-left", "Corner Sofa, Long Seat Left", .seating, [.living],
            .sofa(.init(seats: 3, chaise: .left)), cm(255, 160, 82), sofa(P.wool, P.linen),
            styles: [.scandinavian, .modern], words: "couch sectional chaise"),
        CatalogItem(
            "sofa-chaise-large", "Large Corner Sofa", .seating, [.living],
            .sofa(.init(seats: 4, arms: .wide, chaise: .right, hasTallLegs: false)), cm(320, 175, 78),
            sofa(P.linen, P.cotton, legs: P.blackWood), words: "couch sectional chaise"),
        CatalogItem(
            "sofa-module", "Sofa Module", .seating, [.living],
            .sofa(.init(seats: 1, arms: .none, hasTallLegs: false)), cm(90, 92, 78),
            sofa(P.linen, legs: P.blackWood), styles: [.modern, .japandi], words: "couch modular"),

        // Armchairs and poufs
        CatalogItem(
            "armchair", "Armchair", .seating, [.living, .bedroom, .office], .chair(.lounge), cm(78, 82, 88),
            sofa(P.rust, legs: P.walnut), styles: [.modern, .classic], words: "chair reading"),
        CatalogItem(
            "armchair-light", "Light Armchair", .seating, [.living, .bedroom], .chair(.lounge),
            cm(72, 78, 82), sofa(P.cotton), styles: [.scandinavian, .japandi], words: "chair boucle"),
        CatalogItem(
            "armchair-leather", "Leather Armchair", .seating, [.living, .office], .chair(.lounge),
            cm(80, 84, 86), sofa(P.blackLeather, legs: P.black), styles: [.industrial], words: "chair"),
        CatalogItem(
            "pouf", "Pouf", .seating, [.living, .bedroom, .kids], .pouf, cm(50, 50, 40), [.seat: P.mustard],
            styles: [.scandinavian, .modern], words: "ottoman footstool"),
        CatalogItem(
            "ottoman", "Ottoman", .seating, [.living, .bedroom], .ottoman, cm(90, 60, 42),
            [.seat: P.wool, .legs: P.oak], words: "footstool pouf"),

        // Low tables
        CatalogItem(
            "coffee-table", "Coffee Table", .tables, [.living],
            .table(.init(top: .rectangle, legs: .straight, hasShelf: true)), cm(110, 60, 42),
            [.top: P.oak, .legs: P.oak], styles: [.scandinavian], words: "low", flex: .much),
        CatalogItem(
            "coffee-table-round", "Round Coffee Table", .tables, [.living],
            .table(.init(top: .oval, legs: .splayed)), cm(80, 80, 40), [.top: P.walnut, .legs: P.walnut],
            styles: [.scandinavian, .japandi], words: "low"),
        CatalogItem(
            "coffee-table-stone", "Stone Coffee Table", .tables, [.living],
            .table(.init(top: .rounded, legs: .block)), cm(120, 65, 35), [.top: P.marble, .legs: P.marble],
            words: "low marble"),
        CatalogItem(
            "coffee-table-frame", "Metal-Frame Coffee Table", .tables, [.living],
            .table(.init(top: .rectangle, legs: .frame)), cm(120, 65, 42), [.top: P.oak, .legs: P.black],
            styles: [.industrial], words: "low", flex: .much),
        CatalogItem(
            "coffee-table-oval", "Oval Coffee Table", .tables, [.living],
            .table(.init(top: .oval, legs: .pedestal)), cm(130, 70, 38), [.top: P.marble, .legs: P.black],
            styles: [.classic, .modern], words: "low marble"),
        CatalogItem(
            "side-table", "Side Table", .tables, [.living, .bedroom],
            .table(.init(top: .oval, legs: .splayed)), cm(45, 45, 52), [.top: P.oak, .legs: P.oak],
            styles: [.scandinavian], words: "end"),
        CatalogItem(
            "side-table-metal", "Metal Side Table", .tables, [.living, .bedroom],
            .table(.init(top: .oval, legs: .pedestal)), cm(40, 40, 55), [.top: P.black, .legs: P.black],
            styles: [.industrial, .modern], words: "end"),
        CatalogItem(
            "console-table", "Console Table", .tables, [.hallway, .living],
            .table(.init(top: .rectangle, legs: .frame)), cm(120, 35, 80), [.top: P.oak, .legs: P.black],
            styles: [.industrial, .modern], words: "hall entry", flex: .much),

        // Screens
        tv(32, 72, 42), tv(43, 96, 56), tv(50, 112, 65), tv(55, 123, 71), tv(65, 145, 83), tv(75, 167, 96),
        tv(85, 189, 108), tv(98, 218, 125),
        CatalogItem(
            "tv-stand-55", "55-Inch TV on a Stand", .electronics, [.living, .bedroom], .television(.feet),
            cm(123, 26, 78), tvFinish, words: "television screen", flex: .fixed, mount: .surface),
        CatalogItem(
            "tv-stand-65", "65-Inch TV on a Stand", .electronics, [.living], .television(.feet),
            cm(145, 30, 90), tvFinish, words: "television screen", flex: .fixed, mount: .surface),
        CatalogItem(
            "soundbar", "Soundbar", .electronics, [.living], .box, cm(100, 11, 6), [.body: P.plastic],
            words: "speaker audio", mount: .surface),
        CatalogItem(
            "speaker", "Floor Speaker", .electronics, [.living], .box, cm(20, 28, 95), [.body: P.blackWood],
            words: "audio hifi"),

        // Pianos and fires
        CatalogItem(
            "piano-upright", "Upright Piano", .decor, [.living, .office], .piano(.upright), cm(150, 60, 122),
            piano(P.blackWood), styles: [.classic], words: "music instrument keys"),
        CatalogItem(
            "piano-upright-walnut", "Walnut Upright Piano", .decor, [.living, .office], .piano(.upright),
            cm(148, 58, 115), piano(P.walnut), styles: [.classic, .scandinavian],
            words: "music instrument keys"),
        CatalogItem(
            "piano-grand", "Grand Piano", .decor, [.living], .piano(.grand), cm(150, 180, 102),
            piano(P.blackWood), styles: [.classic], words: "music instrument keys baby", flex: .some),
        CatalogItem(
            "piano-digital", "Digital Piano", .electronics, [.living, .office, .kids, .bedroom],
            .piano(.digital), cm(138, 42, 82), piano(P.blackWood), styles: [.modern],
            words: "music instrument keyboard electric"),
        CatalogItem(
            "fireplace", "Fireplace", .heating, [.living], .fireplace, cm(130, 40, 115),
            [.body: P.cream, .top: P.marble, .screen: P.darkStone, .accent: P.walnut], styles: [.classic],
            words: "fire chimney mantel wood", flex: .much),
    ]

    private static func piano(_ wood: Finish) -> [Slot: Finish] {
        [.body: wood, .front: wood, .legs: P.blackWood, .metal: P.brass, .accent: P.whitePlastic]
    }

    private static let tvFinish: [Slot: Finish] = [.body: P.plastic, .screen: P.screen, .metal: P.black]

    private static func tv(_ inches: Int, _ width: Double, _ height: Double) -> CatalogItem {
        CatalogItem(
            "tv-\(inches)", "\(inches)-Inch TV on the Wall", .electronics, [.living, .bedroom],
            .television(.none), cm(width, 5, height), tvFinish, words: "television screen", flex: .fixed,
            mount: .wall, elevation: max(1.1 - height / 200, 0.6))
    }
}
