import SDCatalog
import SDCore

/// What belongs in a room, most important first.
struct Recipe {
    struct Want {
        let role: FurnishingRole
        /// The largest first. Those that suit the style go before others of their size.
        let sizes: [Size]
        var count = 1
        /// How much is missing without it.
        var weight = 0.3
        /// Only together with one of these.
        var with: FurnishingRole?
        var place = Place.anywhere
        /// What it goes with is useless without it, like a table without chairs.
        var isNeeded = false
    }

    struct Size {
        /// Square metres a room should have for it.
        let from: Double
        let ids: [String]
        init(_ from: Double, _ ids: String...) {
            self.from = from
            self.ids = ids
        }
        static func any(_ ids: String...) -> Size { Size(ids) }
        private init(_ ids: [String]) {
            from = 0
            self.ids = ids
        }
    }

    enum Place {
        case anywhere
        /// Only next to what it goes with.
        case partner
        /// Next to what it goes with, or else at a wall, best in a corner.
        case wall
        /// On the wall above something.
        case above(FurnishingRole)
        /// At every window.
        case windows
        /// As many as the table has seats.
        case aroundTable
    }

    let wants: [Want]

    /// Everything else is arranged around this one.
    var anchor: Want? {
        wants.first { [.sofa, .bed, .desk].contains($0.role) }
    }

    /// - Parameter hasKitchen: the home has another room to eat in.
    init(for type: RoomType, area: Double, eatsElsewhere: Bool) {
        switch type {
        case .living: wants = Self.living(area, eatsElsewhere)
        case .bedroom: wants = Self.bedroom
        case .kids: wants = Self.kids
        case .office: wants = Self.office
        case .kitchen: wants = Self.kitchen
        case .hallway: wants = Self.hallway
        case .bathroom: wants = Self.bathroom
        case .laundry: wants = Self.laundry
        case .toilet: wants = [Self.ceiling]
        case .storage:
            wants = [
                Want(role: .storage, sizes: [.any("storage-rack")], count: 2, weight: 0.5), Self.ceiling,
            ]
        case .balcony: wants = Self.balcony
        case .other: wants = [Self.ceiling]
        }
    }

    // MARK: Shared

    private static let ceiling = Want(
        role: .ceilingLight,
        sizes: [Size(14, "ceiling-light-large", "chandelier", "spots-5"), .any("ceiling-light", "spots-3")],
        weight: 0.3)
    private static let curtains = Want(
        role: .curtain, sizes: [.any("curtains")], weight: 0.2, place: .windows)
    private static let plant = Want(
        role: .plant, sizes: [Size(12, "plant-ficus", "plant-palm"), .any("plant-snake", "plant-bush")],
        weight: 0.15)
    private static let floorLamp = Want(
        role: .floorLamp, sizes: [.any("floor-lamp", "floor-lamp-tripod")], weight: 0.15)
    private static func picture(above role: FurnishingRole) -> Want {
        Want(
            role: .picture, sizes: [.any("picture-wide"), .any("picture")], weight: 0.1, with: role,
            place: .above(role))
    }

    // MARK: Rooms

    private static func living(_ area: Double, _ eatsElsewhere: Bool) -> [Want] {
        var wants = [
            Want(
                role: .sofa,
                sizes: [
                    Size(30, "sofa-chaise-large"), Size(20, "sofa-chaise-right", "sofa-chaise-left"),
                    Size(13, "sofa-3", "sofa-leather", "sofa-round-arms", "sofa-3-wide-arms"),
                    .any("sofa-2", "sofa-round-arms", "sofa-armless"), .any("sofa-armless"),
                ], weight: 2),
            Want(
                role: .screenCabinet,
                sizes: [Size(16, "tv-unit-long", "tv-unit-hanging"), .any("tv-unit", "tv-unit-hanging")],
                weight: 0.8, with: .sofa),
            Want(
                role: .screen, sizes: [Size(18, "tv-stand-65"), .any("tv-stand-55"), .any("tv-43")],
                weight: 0.6,
                with: .screenCabinet),
            Want(
                role: .lowTable,
                sizes: [
                    Size(
                        14, "coffee-table", "coffee-table-round", "coffee-table-frame", "coffee-table-oval",
                        "coffee-table-stone"), .any("coffee-table-round"),
                ], weight: 0.5, with: .sofa, place: .partner),
            Want(
                role: .rug, sizes: [Size(16, "rug-200"), .any("rug-160")], weight: 0.25, with: .sofa,
                place: .partner),
        ]
        if area > (eatsElsewhere ? 32 : 17) {
            wants += [
                Want(
                    role: .diningTable,
                    sizes: [
                        Size(32, "dining-table-8", "dining-table-oval"),
                        Size(24, "dining-table-6", "dining-table-oval"),
                        .any("dining-table-4", "dining-table-round"), .any("dining-table-small"),
                    ], weight: eatsElsewhere ? 0.5 : 1.2), Self.chairs, Self.pendant,
            ]
        }
        return wants + [
            Want(
                role: .armchair, sizes: [Size(18, "armchair", "armchair-light", "armchair-leather")],
                weight: 0.3, with: .lowTable, place: .wall),
            Want(
                role: .storage,
                sizes: [
                    Size(20, "bookcase-wide", "bookcase-doors", "cube-shelf-8"),
                    .any("bookcase", "bookcase-doors", "bookcase-glass", "cube-shelf-8"),
                ], weight: 0.35),
            floorLamp, plant, curtains, ceiling, picture(above: .sofa),
        ]
    }

    private static let chairs = Want(
        role: .chair,
        sizes: [
            .any(
                "dining-chair-wood", "dining-chair-black", "dining-chair-shell", "dining-chair-upholstered",
                "dining-chair-velvet", "dining-chair-wire")
        ], weight: 0.2, with: .diningTable, place: .aroundTable, isNeeded: true)
    private static let pendant = Want(
        role: .pendant,
        sizes: [
            .any("pendant-dome", "pendant-globe", "pendant-paper", "pendant-drum"),
            .any("pendant-dome-small"),
        ], weight: 0.25, with: .diningTable, place: .partner)

    private static let bedroom = [
        Want(
            role: .bed,
            sizes: [
                Size(13, "bed-180", "bed-180-wood"), Size(9.5, "bed-160", "bed-low"), .any("bed-140"),
                .any("bed-120"),
                .any("bed-90"),
            ], weight: 2),
        Want(
            role: .nightstand, sizes: [.any("nightstand", "nightstand-open"), .any("nightstand-hanging")],
            count: 2, weight: 0.25, with: .bed, place: .partner),
        Want(
            role: .wardrobe, sizes: [Size(14, "wardrobe-4"), Size(10, "wardrobe-3"), .any("wardrobe-2")],
            weight: 1),
        Want(
            role: .tableLamp, sizes: [.any("table-lamp", "globe-lamp")], count: 2, weight: 0.1,
            with: .nightstand),
        Want(
            role: .chest, sizes: [Size(16, "chest-6"), Size(12, "chest-3", "chest-tall")], weight: 0.3),
        Want(
            role: .armchair, sizes: [Size(18, "armchair-light", "armchair", "armchair-leather")],
            weight: 0.15,
            place: .wall),
        plant, Want(role: .curtain, sizes: [.any("curtains-dark")], weight: 0.25, place: .windows), ceiling,
        picture(above: .bed),
    ]

    private static let kids = [
        Want(role: .bed, sizes: [Size(13, "bed-120"), .any("bed-90"), .any("kids-bed")], weight: 2),
        Want(role: .wardrobe, sizes: [.any("wardrobe-2")], weight: 0.8),
        Want(role: .desk, sizes: [.any("desk-120"), .any("desk-small")], weight: 0.8),
        Want(
            role: .deskChair, sizes: [.any("office-chair-light", "office-chair")], weight: 0.5, with: .desk,
            place: .partner, isNeeded: true),
        Want(role: .toys, sizes: [.any("toy-storage")], weight: 0.4),
        Want(role: .storage, sizes: [.any("cube-shelf-4", "bookcase")], weight: 0.3),
        Want(role: .rug, sizes: [Size(10, "rug-round"), .any("rug-round")], weight: 0.2),
        Want(role: .curtain, sizes: [.any("curtains-dark")], weight: 0.25, place: .windows), ceiling,
    ]

    private static let office = [
        Want(
            role: .desk,
            sizes: [
                Size(9, "desk-160", "desk-trestle"), .any("desk-120", "desk-trestle"), .any("desk-small"),
            ],
            weight: 2),
        Want(
            role: .deskChair, sizes: [.any("office-chair", "office-chair-light")], weight: 1, with: .desk,
            place: .partner, isNeeded: true),
        Want(
            role: .storage,
            sizes: [Size(11, "bookcase-wide", "bookcase-doors"), .any("bookcase", "bookcase-doors")],
            count: 2,
            weight: 0.5),
        Want(
            role: .armchair, sizes: [Size(11, "armchair", "armchair-light", "armchair-leather")],
            weight: 0.25,
            place: .wall),
        floorLamp, plant, curtains, ceiling,
    ]

    private static let kitchen = [
        Want(
            role: .diningTable,
            sizes: [
                Size(20, "dining-table-6", "dining-table-oval"),
                Size(11, "dining-table-4", "dining-table-round"),
                .any("dining-table-small"),
            ], weight: 1), chairs, pendant,
        Want(role: .curtain, sizes: [.any("blind")], weight: 0.15, place: .windows),
        Want(role: .ceilingLight, sizes: [.any("spots-3", "ceiling-light")], weight: 0.3),
    ]

    private static let hallway = [
        Want(role: .shoes, sizes: [.any("shoe-cabinet"), .any("shoe-bench")], weight: 0.6),
        Want(role: .coats, sizes: [Size(8, "hall-cabinet"), .any("coat-rack")], weight: 0.5),
        Want(
            role: .mirror, sizes: [.any("mirror-round"), .any("mirror-wall")], weight: 0.2, with: .shoes,
            place: .above(.shoes)),
        Want(role: .rug, sizes: [.any("rug-runner")], weight: 0.15), ceiling,
    ]

    private static let bathroom = [
        Want(
            role: .washer, sizes: [Size(5, "washing-machine"), Size(4, "washing-machine-slim")], weight: 0.3),
        Want(role: .storage, sizes: [Size(6, "bathroom-cabinet")], weight: 0.2), ceiling,
    ]

    private static let laundry = [
        Want(role: .washer, sizes: [.any("washing-machine"), .any("washing-machine-slim")], weight: 1),
        Want(role: .storage, sizes: [.any("bathroom-cabinet"), .any("storage-rack")], weight: 0.4), ceiling,
    ]

    private static let balcony = [
        Want(role: .outdoorTable, sizes: [Size(14, "outdoor-table"), .any("bistro-table")], weight: 1),
        Want(
            role: .outdoorSeat, sizes: [.any("bistro-chair")], count: 2, weight: 0.4, with: .outdoorTable,
            place: .aroundTable),
        Want(
            role: .plant, sizes: [Size(6, "outdoor-plant"), .any("planter-long"), .any("planter")], count: 2,
            weight: 0.3),
    ]
}
