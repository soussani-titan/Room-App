import SDCore

/// Real products, in the sizes their makers publish. All sizes were read on the makers' own pages on
/// 2027-01-01. The shapes are our own and show the kind of product, not its exact look.
///
/// Where a maker gives two depths, this is the one with the door or handle, because that is the room
/// the product needs.
extension Catalog {
    private typealias P = Palette
    private typealias Row = Shape.Cabinet.Row

    /// - Parameter size: width, depth and height in millimetres.
    private static func product(
        _ maker: String, _ id: String, _ name: String, _ category: CatalogItem.Category,
        _ rooms: Set<RoomType>,
        _ shape: Shape, _ size: (Double, Double, Double), _ finishes: [Slot: Finish], _ source: String,
        words: String = "", mount: CatalogItem.Mount = .floor, elevation: Double = 0
    ) -> CatalogItem {
        CatalogItem(
            "\(maker.lowercased())-\(id)", "\(maker) \(name)", category, rooms, shape,
            cm(size.0 / 10, size.1 / 10, size.2 / 10), finishes, words: words, flex: .fixed, mount: mount,
            elevation: elevation, product: .init(maker: maker, source: "https://" + source))
    }

    private static func screen(
        _ maker: String, _ id: String, _ name: String, _ stand: Shape.TelevisionStand, width: Double,
        standing: (height: Double, depth: Double), hanging: (height: Double, depth: Double), _ source: String
    ) -> [CatalogItem] {
        let finish: [Slot: Finish] = [.body: P.plastic, .screen: P.screen, .metal: P.black]
        return [
            product(
                maker, id, name + ", on the Wall", .electronics, [.living, .bedroom], .television(.none),
                (width, hanging.depth, hanging.height), finish, source, words: "tv television screen",
                mount: .wall, elevation: max(1.1 - hanging.height / 2000, 0.6)),
            product(
                maker, id + "-stand", name + ", on a Stand", .electronics, [.living, .bedroom],
                .television(stand),
                (width, standing.depth, standing.height), finish, source, words: "tv television screen",
                mount: .surface),
        ]
    }

    private static let samsungTV = "www.samsung.com/uk/tvs/"
    private static let samsung = "www.samsung.com/uk/"
    private static let lgTV = "www.lg.com/uk/tvs-soundbars/oled-evo/"
    private static let bosch = "www.bosch-home.co.uk/en/product/"
    private static let ikea = "www.ikea.com/gb/en/p/"
    private static let ikeaDE = "www.ikea.com/de/de/p/"

    static let brands: [CatalogItem] = screens + appliances + furniture + bath

    private static let screens: [CatalogItem] =
        screen(
            "Samsung", "q8f-43", "QLED Q8F 43″", .feet, width: 965.5, standing: (614.7, 198.4),
            hanging: (559.4, 25.7), samsungTV + "qled-tv/q8f-43-inch-qled-4k-smart-tv-qe43q8faauxxu/")
        + screen(
            "Samsung", "q8f-50", "QLED Q8F 50″", .feet, width: 1118.3, standing: (701.5, 238.6),
            hanging: (644.1, 25.7), samsungTV + "qled-tv/q8f-50-inch-qled-4k-smart-tv-qe50q8faauxxu/")
        + screen(
            "Samsung", "frame-55", "The Frame 55″", .feet, width: 1237.9, standing: (743.4, 227.8),
            hanging: (708.8, 24.9),
            samsung
                + "lifestyle-tvs/the-frame/ls03ha-55-inch-the-frame-qled-4k-vision-ai-smart-tv-black-qe55ls03hauxxu/"
        )
        + screen(
            "Samsung", "s83h-55", "OLED S83H 55″", .feet, width: 1225.7, standing: (764.4, 235.3),
            hanging: (705.6, 33.9), samsungTV + "oled-tv/s85h-55-inch-4k-smart-tv-qe55s83haexxu/")
        + screen(
            "Samsung", "qn80h-65", "Neo QLED QN80H 65″", .feet, width: 1442.9, standing: (867.1, 256.8),
            hanging: (831.2, 52),
            samsungTV + "qled-tv/qn80h-65-inch-neo-qled-4k-mini-led-smart-tv-qe65qn80hauxxu/")
        + screen(
            "Samsung", "q8f-75", "QLED Q8F 75″", .feet, width: 1676.7, standing: (1017.5, 327.7),
            hanging: (960.3, 26.6), samsungTV + "qled-tv/q8f-75-inch-qled-4k-smart-tv-qe75q8faauxxu/")
        + screen(
            "Samsung", "qn70h-85", "Neo QLED QN70H 85″", .feet, width: 1900.9, standing: (1141.9, 365.6),
            hanging: (1086.1, 26.9),
            samsungTV + "qled-tv/qn70h-85-inch-neo-qled-4k-mini-led-smart-tv-qe85qn70hauxxu/")
        + screen(
            "LG", "c6-55", "OLED C6 55″", .center, width: 1222, standing: (757, 230), hanging: (703, 45.1),
            lgTV + "oled55c66lb/")
        + screen(
            "LG", "c5-65", "OLED C5 65″", .center, width: 1441, standing: (880, 230), hanging: (826, 45.1),
            lgTV + "oled65c55la/")
        + screen(
            "LG", "c6-77", "OLED C6 77″", .center, width: 1711, standing: (1035, 267), hanging: (982, 47.1),
            lgTV + "oled77c65la/")

    private static let appliances: [CatalogItem] = [
        product(
            "Samsung", "rs70f65", "Side-by-Side Fridge RS70F65", .appliances, [.kitchen],
            .fridge(.sideBySide), (912, 726, 1784), steelAppliance,
            samsung
                + "refrigerators/side-by-side/refrigerator-sbs-rs70f-basic-bespoke-ai-series-6-side-by-side-fridge-freezer-with-spacemax-640l-silver-rs70f65keteu/",
            words: "refrigerator american"),
        product(
            "Samsung", "rb38c602", "Fridge Freezer RB38C602", .appliances, [.kitchen], .fridge(.combined),
            (595, 658, 2030), steelAppliance,
            samsung + "refrigerators/bottom-mount-freezer/rb7300t-390l-silver-rb38c602cs9-eu/",
            words: "refrigerator"),
        product(
            "Samsung", "rf65dg960", "French-Door Fridge RF65DG960", .appliances, [.kitchen],
            .fridge(.frenchDoor), (912, 723, 1830), steelAppliance,
            samsung
                + "refrigerators/multi-door/rf9000d-rf9000dc-t-style-french-door-beverage-center-645l-silver-rf65dg960esreu/",
            words: "refrigerator"),
        product(
            "Samsung", "ww90cgc04", "Washing Machine WW90CGC04", .appliances,
            [.bathroom, .laundry, .kitchen], .washer, (600, 635, 850), steelAppliance,
            samsung
                + "washers-and-dryers/washing-machines/ww5000c-front-loading-eco-bubble-a-10percent-extra-energy-saving-smartthings-ai-energy-mode-9kg-black-ww90cgc04dabeu/",
            words: "washer laundry"),
        product(
            "Samsung", "dv90dg52", "Tumble Dryer DV90DG52", .appliances, [.bathroom, .laundry], .washer,
            (600, 650, 850), whiteAppliance,
            samsung
                + "washers-and-dryers/dryers/dv5000d-dryer-space-max-hygiene-care-smartthings-ai-energy-mode-9kg-white-dv90dg52a0aeeu/",
            words: "laundry"),
        product(
            "Samsung", "dw90h79", "Dishwasher DW90H79", .appliances, [.kitchen], .dishwasher, (598, 600, 845),
            steelAppliance,
            samsung
                + "dishwashers/freestanding/dw90h-24-dish-washer-energy-efficiency-ai-wash-3rd-rack-washing-system-14-place-settings-black-dw90h79laffu4/",
            words: "dishes"),
        product(
            "Samsung", "nv7b5740", "Oven NV7B5740", .appliances, [.kitchen], .oven, (595, 570, 596),
            blackAppliance,
            samsung
                + "cooking-appliances/ovens/nv7000b-5series-dual-cook-flex-simple-steam-5series-dual-cook-flex-nv7b5740tas-u4/",
            words: "stove built-in", mount: .surface, elevation: 0.75),
        product(
            "Samsung", "nz64f3", "Induction Hob NZ64F3", .appliances, [.kitchen], .hob(zones: 4),
            (590, 520, 57), blackAppliance,
            samsung + "cooking-appliances/hobs/burner-induction-hob-nz64f3nm1ab-ur/", words: "cooktop stove",
            mount: .surface, elevation: 0.849),
        product(
            "Samsung", "mg22m8274", "Built-In Microwave MG22M8274", .appliances, [.kitchen], .microwave,
            (595, 320, 380), blackAppliance, samsung + "microwave-ovens/grill/mq8000m-mg22m8274at-e3/",
            words: "oven", mount: .surface, elevation: 1.45),
        product(
            "Samsung", "q800h", "Soundbar Q800H", .electronics, [.living], .box, (1110.7, 120, 60.4),
            [.body: P.plastic], samsung + "audio-devices/soundbar/q800h-black-hw-q800h-xu/",
            words: "speaker audio", mount: .surface),
        product(
            "Samsung", "ar70f12", "WindFree Air Conditioner AR70F12", .heating, [.living, .bedroom, .office],
            .airConditioner, (820, 215, 299), coolingFinish,
            "www.samsung.com/latin_en/air-conditioners/wall-mount/ai-fast-comfort-cooling-comfort-drying-for-coldfree-dehumidification-ar70f12d1bbnap/",
            words: "ac cooling split", mount: .wall, elevation: 2.15),
        product(
            "Samsung", "ar09txeaa", "WindFree Avant Air Conditioner AR09", .heating,
            [.living, .bedroom, .office], .airConditioner, (889, 215, 299), coolingFinish,
            "images.samsung.com/is/content/samsung/assets/it/business/climate/downloadfile/Samsung-Climate-Solutions_SchedaTecnica_WindFree-Avant_2022.pdf",
            words: "ac cooling split", mount: .wall, elevation: 2.15),
        product(
            "LG", "f4x7009", "Washing Machine F4X7009", .appliances, [.bathroom, .laundry, .kitchen], .washer,
            (600, 620, 850), steelAppliance, "www.lg.com/uk/laundry/washing-machines/f4x7009tsb/",
            words: "washer laundry"),
        product(
            "LG", "gbbs524", "Fridge Freezer GBBS524", .appliances, [.kitchen], .fridge(.combined),
            (597, 674, 2030), steelAppliance,
            "www.lg.com/uk/fridge-freezers/tall-fridge-freezers/gbbs524cev/", words: "refrigerator"),
        product(
            "Bosch", "hbg7741", "Series 8 Oven HBG7741", .appliances, [.kitchen], .oven, (594, 548, 595),
            blackAppliance, bosch + "HBG7741B1B", words: "stove built-in", mount: .surface, elevation: 0.75),
        product(
            "Bosch", "pie631", "Series 4 Induction Hob PIE631", .appliances, [.kitchen], .hob(zones: 4),
            (592, 522, 51), blackAppliance, bosch + "PIE631BB5E", words: "cooktop stove", mount: .surface,
            elevation: 0.855),
        product(
            "Bosch", "sms6zci10", "Dishwasher SMS6ZCI10", .appliances, [.kitchen], .dishwasher,
            (600, 600, 845), steelAppliance, bosch + "SMS6ZCI10G", words: "dishes"),
        product(
            "Bosch", "wgg254", "Washing Machine WGG254", .appliances, [.bathroom, .laundry, .kitchen],
            .washer, (598, 632, 845), whiteAppliance, bosch + "WGG254F1GB", words: "washer laundry"),
        product(
            "Bosch", "kgn392", "Series 4 Fridge Freezer KGN392", .appliances, [.kitchen], .fridge(.combined),
            (600, 665, 2030), whiteAppliance, bosch + "KGN392WDFG", words: "refrigerator"),
    ]

    private static let coolingFinish: [Slot: Finish] = [
        .body: P.whitePlastic, .screen: P.plastic, .light: P.warmLight,
    ]

    private static func shelf(_ columns: Int, _ rows: Int) -> Shape {
        .cabinet(.grid(columns, Array(repeating: Row(.open), count: rows), base: .none, hasBack: false))
    }

    private static let furniture: [CatalogItem] = [
        product(
            "IKEA", "kallax-2x2", "KALLAX Shelf, 2 by 2", .storage, [.living, .kids, .office], shelf(2, 2),
            (765, 390, 765), [.body: P.white], ikea + "kallax-shelving-unit-white-20275814/",
            words: "bookcase cube"),
        product(
            "IKEA", "kallax-2x4", "KALLAX Shelf, 2 by 4", .storage, [.living, .kids, .office], shelf(2, 4),
            (765, 390, 1465), [.body: P.white], ikea + "kallax-shelving-unit-white-80275887/",
            words: "bookcase cube"),
        product(
            "IKEA", "kallax-4x4", "KALLAX Shelf, 4 by 4", .storage, [.living, .office], shelf(4, 4),
            (1470, 390, 1465), [.body: P.white], ikea + "kallax-shelving-unit-high-gloss-white-20305745/",
            words: "bookcase cube divider"),
        product(
            "IKEA", "billy-80", "BILLY Bookcase", .storage, [.living, .office, .bedroom],
            .cabinet(.grid(1, Array(repeating: Row(.open), count: 6))), (800, 280, 2020), [.body: P.white],
            ikea + "billy-bookcase-white-00263850/", words: "shelf books"),
        product(
            "IKEA", "malm-bed-160", "MALM Bed 160", .beds, [.bedroom],
            .bed(.init(headboard: .panel, pillows: 2)), (1760, 2090, 1000),
            [.frame: P.white, .bedding: P.cotton, .blanket: P.wool, .legs: P.white],
            ikeaDE + "malm-bettgestell-hoch-weiss-leirsund-s59019842/", words: "queen"),
        product(
            "IKEA", "malm-bed-180", "MALM Bed 180", .beds, [.bedroom],
            .bed(.init(headboard: .panel, pillows: 2)), (1960, 2090, 1000),
            [.frame: P.white, .bedding: P.cotton, .blanket: P.linen, .legs: P.white],
            ikeaDE + "malm-bettgestell-hoch-weiss-leirsund-s19019844/", words: "king"),
        product(
            "IKEA", "malm-chest-6", "MALM Chest of 6 Drawers", .storage, [.bedroom],
            .cabinet(.grid(2, [Row(.drawer), Row(.drawer), Row(.drawer)], handle: .none, hasTop: true)),
            (1600, 480, 780), wood(P.white), "www.ikea.com/au/en/p/malm-chest-of-6-drawers-white-40617312/",
            words: "dresser"),
        product(
            "IKEA", "hemnes-chest-8", "HEMNES Chest of 8 Drawers", .storage, [.bedroom],
            .cabinet(
                .init(
                    [
                        .init([Row(.drawer, 0.7), Row(.drawer), Row(.drawer), Row(.drawer)]),
                        .init([Row(.drawer, 0.7), Row(.drawer), Row(.drawer), Row(.drawer)]),
                    ], base: .legs, handle: .knob, hasTop: true)), (1600, 500, 960),
            wood(P.white, handles: P.black),
            ikeaDE + "hemnes-kommode-mit-8-schubladen-weiss-gebeizt-10239280/", words: "dresser"),
        product(
            "IKEA", "lack-55", "LACK Side Table", .tables, [.living, .bedroom],
            .table(.init(top: .rectangle, legs: .straight)), (550, 550, 450), [.top: P.oak, .legs: P.oak],
            ikea + "lack-side-table-white-stained-oak-effect-70319028/", words: "end"),
        product(
            "IKEA", "poang", "POÄNG Armchair", .seating, [.living, .bedroom], .chair(.lounge),
            (680, 820, 1000), [.body: P.linen, .seat: P.linen, .cushions: P.linen, .legs: P.ash],
            ikea + "poaeng-armchair-birch-veneer-gunnared-light-beige-s79642344/", words: "chair poang"),
        product(
            "IKEA", "ektorp-3", "EKTORP Three-Seat Sofa", .seating, [.living],
            .sofa(.init(seats: 3, arms: .round, hasTallLegs: false)), (2180, 880, 880),
            [.body: P.charcoal, .seat: P.charcoal, .cushions: P.charcoal, .legs: P.blackWood],
            ikea + "ektorp-3-seat-sofa-hakebo-dark-grey-s79509000/", words: "couch"),
        product(
            "IKEA", "kivik-3", "KIVIK Three-Seat Sofa", .seating, [.living],
            .sofa(.init(seats: 3, arms: .wide, hasTallLegs: false)), (2270, 950, 830),
            [.body: P.blackLeather, .seat: P.blackLeather, .cushions: P.blackLeather, .legs: P.blackWood],
            ikea + "kivik-3-seat-sofa-grann-bomstad-black-00519530/", words: "couch leather"),
        product(
            "IKEA", "lisabo-140", "LISABO Dining Table", .tables, [.kitchen, .living],
            .table(.init(top: .rectangle, legs: .straight)), (1400, 780, 740), [.top: P.ash, .legs: P.ash],
            ikea + "lisabo-table-ash-veneer-70294339/", words: "eat"),
        product(
            "IKEA", "micke-105", "MICKE Desk", .tables, [.office, .bedroom, .kids],
            .table(.init(top: .rectangle, legs: .block, drawers: 2)), (1050, 500, 750),
            [.top: P.white, .legs: P.white, .body: P.white, .front: P.white, .handles: P.steel],
            ikea + "micke-desk-white-80213074/", words: "work study"),
        product(
            "IKEA", "besta-180", "BESTÅ TV Bench", .storage, [.living],
            .cabinet(.grid(3, [Row(.door)], base: .none, handle: .none)), (1800, 420, 380), wood(P.white),
            ikea + "besta-tv-bench-with-doors-white-hanviken-white-s69330687/", words: "media besta unit"),
        product(
            "IKEA", "pax-100", "PAX Wardrobe Frame", .storage, [.bedroom, .hallway],
            .cabinet(.grid(1, [Row(.open, 0.25), Row(.open, 1)])), (998, 580, 2364), [.body: P.white],
            ikea + "pax-wardrobe-frame-white-80458207/", words: "closet"),
        product(
            "IKEA", "markus", "MARKUS Office Chair", .seating, [.office], .officeChair, (620, 600, 1290),
            [.seat: P.wool, .legs: P.plastic, .metal: P.steel],
            ikea + "markus-office-chair-vissle-light-grey-50521861/", words: "desk swivel"),
    ]

    private static let bath: [CatalogItem] = [
        product(
            "Roca", "ona-toilet", "Ona Wall-Hung Toilet", .bathroom, [.bathroom, .toilet],
            .toilet(isWallHung: true), (360, 530, 290),
            [.basin: P.ceramic, .seat: P.ceramic, .metal: P.chrome],
            "www.export.roca.com/products/wall-hung-roca-rimless-wc-346687..0", words: "wc lavatory",
            mount: .wall, elevation: 0.12),
        product(
            "Roca", "meridian-basin", "Meridian Washbasin", .bathroom, [.bathroom, .toilet],
            .washbasin(hasTap: false), (600, 460, 150), [.basin: P.ceramic, .metal: P.chrome],
            "www.export.roca.com/products/wall-hung-fineceramic-basin-327742..0", words: "sink", mount: .wall,
            elevation: 0.7),
        product(
            "Roca", "gap-bath", "The Gap Bathtub", .bathroom, [.bathroom], .bathtub(isFreestanding: false),
            (1700, 700, 540), [.basin: P.ceramic, .metal: P.chrome],
            "www.uk.roca.com/products/rectangular-acrylic-bath-024717..0", words: "bath tub"),
    ]
}
