import SDCore

/// A look for a whole room: which furniture, and in which colours.
public enum RoomStyle: String, Sendable, Codable, CaseIterable, Identifiable {
    case scandinavian, modern, minimalist, industrial, classic, japandi
    public var id: Self { self }

    /// Furniture marked with these comes first.
    public var catalogStyles: [CatalogItem.Style] {
        switch self {
        case .scandinavian: [.scandinavian]
        case .modern: [.modern]
        case .minimalist: [.modern, .japandi]
        case .industrial: [.industrial]
        case .classic: [.classic]
        case .japandi: [.japandi, .scandinavian]
        }
    }

    public var palettes: [RoomPalette] { RoomPalette.all.filter { $0.style == self } }
}

/// Colours and materials that go together, for the surfaces of a room and what stands in it.
public struct RoomPalette: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let style: RoomStyle

    /// Names of ready-made coverings.
    public let walls: String
    /// For the longest wall.
    public let accentWall: String?
    public let floor: String
    public let floorTiles: String
    public let wallTiles: String

    public let wood: Tint
    /// Cabinet fronts.
    public let fronts: Tint
    /// Sofas and chairs.
    public let fabric: Tint
    /// Rugs, curtains and bed linen.
    public let textile: Tint
    /// Cushions, blankets and the pattern of rugs.
    public let accent: Tint
    public let metal: Tint
    public let kitchen: Tint
    public let worktop: Finish

    private init(
        _ style: RoomStyle, _ name: String, walls: String, accentWall: String? = nil, floor: String,
        tiles: (floor: String, wall: String), wood: UInt32, fronts: UInt32, fabric: UInt32, textile: UInt32,
        accent: UInt32, metal: UInt32, kitchen: UInt32, worktop: Finish
    ) {
        id = "\(style.rawValue)-\(name)"
        self.name = name
        self.style = style
        self.walls = walls
        self.accentWall = accentWall
        self.floor = floor
        floorTiles = tiles.floor
        wallTiles = tiles.wall
        self.wood = Tint(wood)
        self.fronts = Tint(fronts)
        self.fabric = Tint(fabric)
        self.textile = Tint(textile)
        self.accent = Tint(accent)
        self.metal = Tint(metal)
        self.kitchen = Tint(kitchen)
        self.worktop = worktop
    }

    /// The colours to recognize it by.
    public var swatches: [Tint] {
        [Coverings.item(walls, for: .wall)?.covering.tint, wood, fabric, accent, kitchen].compactMap { $0 }
    }

    public static func item(_ id: String) -> RoomPalette? { all.first { $0.id == id } }

    private typealias P = Palette
    private static let brass: UInt32 = 0xC1A063
    private static let black: UInt32 = 0x2A2B2D
    private static let steel: UInt32 = 0xB9BCBF

    public static let all: [RoomPalette] = [
        // Scandinavian
        RoomPalette(
            .scandinavian, "Sage", walls: "paint-Warm White", accentWall: "paint-Sage",
            floor: "wood-Light Oak Planks", tiles: ("tiles-Light Gray 60 × 60", "tiles-White 60 × 30"),
            wood: 0xC9A67C, fronts: 0xF1F0EC, fabric: 0xD6CBB9, textile: 0xEDE6D9, accent: 0x8C9A86,
            metal: black, kitchen: 0x8C9A86, worktop: P.oak),
        RoomPalette(
            .scandinavian, "Fjord", walls: "paint-Pure White", accentWall: "paint-Mist Blue",
            floor: "wood-White Oak Planks", tiles: ("tiles-White Mosaic", "tiles-White Metro"),
            wood: 0xDCC6A4, fronts: 0xF1F0EC, fabric: 0x8B9CAD, textile: 0xEEEDE8, accent: 0x4A5F7C,
            metal: steel, kitchen: 0xF1F0EC, worktop: P.ash),
        RoomPalette(
            .scandinavian, "Blush", walls: "paint-Linen", accentWall: "paint-Blush",
            floor: "wood-Light Oak Planks", tiles: ("tiles-Terrazzo", "tiles-White 60 × 30"),
            wood: 0xD3B48C, fronts: 0xEFEAE1, fabric: 0xC7BEB2, textile: 0xF0EBE2, accent: 0xC98D76,
            metal: brass, kitchen: 0xE2D3C5, worktop: P.oak),
        // Modern
        RoomPalette(
            .modern, "Navy", walls: "paint-Pearl Gray", accentWall: "paint-Navy",
            floor: "wood-Natural Oak Planks", tiles: ("tiles-Anthracite 60 × 60", "tiles-White Marble"),
            wood: 0x75503A, fronts: 0xF1F0EC, fabric: 0x5E6670, textile: 0xD7D5D0, accent: 0xC79A45,
            metal: brass, kitchen: 0x36455C, worktop: P.marble),
        RoomPalette(
            .modern, "Forest", walls: "paint-Greige", accentWall: "paint-Forest",
            floor: "wood-Smoked Oak Planks", tiles: ("tiles-Beige 80 × 80", "tiles-Green Metro"),
            wood: 0x75503A, fronts: 0xE8E0D2, fabric: 0x54665A, textile: 0xDDD5C6, accent: 0xB06A4C,
            metal: brass, kitchen: 0x3E5646, worktop: P.marble),
        // Minimalist
        RoomPalette(
            .minimalist, "White", walls: "paint-Pure White", floor: "concrete-White Microcement",
            tiles: ("concrete-White Microcement", "tiles-White Marble"),
            wood: 0xD9C5A5, fronts: 0xF4F3F0, fabric: 0xDAD7D1, textile: 0xF0EFEB, accent: 0xA9A7A2,
            metal: 0xEDEDEA, kitchen: 0xF4F3F0, worktop: P.marble),
        RoomPalette(
            .minimalist, "Stone", walls: "paint-Greige", floor: "wood-Gray Oak Planks",
            tiles: ("concrete-Light Concrete", "tiles-Gray Stone"),
            wood: 0xB59B7B, fronts: 0xC9C0B3, fabric: 0x9D978E, textile: 0xDDD8CF, accent: 0x6A6761,
            metal: black, kitchen: 0xB5AC9F, worktop: P.concrete),
        // Industrial
        RoomPalette(
            .industrial, "Brick", walls: "paint-Warm White", accentWall: "tiles-Red Brick",
            floor: "wood-Smoked Oak Planks", tiles: ("tiles-Anthracite 60 × 60", "tiles-White Metro"),
            wood: 0x8A5F3C, fronts: 0x3B3E42, fabric: 0x4C4E52, textile: 0xB7B4AE, accent: 0xB06A4C,
            metal: black, kitchen: 0x3B3E42, worktop: P.teak),
        RoomPalette(
            .industrial, "Concrete", walls: "paint-Pearl Gray", accentWall: "concrete-Concrete",
            floor: "concrete-Dark Concrete", tiles: ("concrete-Concrete", "tiles-Gray Stone"),
            wood: 0xA8744A, fronts: 0x4A4D51, fabric: 0x6D6F72, textile: 0xC6C3BD, accent: 0xC79A45,
            metal: black, kitchen: 0x2F3134, worktop: P.concrete),
        // Classic
        RoomPalette(
            .classic, "Cream", walls: "paint-Linen", accentWall: "wallpaper-Linen Stripes",
            floor: "wood-Oak Herringbone", tiles: ("tiles-White Marble 60 × 60", "tiles-White Metro"),
            wood: 0x8B5E3C, fronts: 0xE8E0D2, fabric: 0xC8B79C, textile: 0xF0E9DC, accent: 0x54665A,
            metal: brass, kitchen: 0xE8E0D2, worktop: P.marble),
        RoomPalette(
            .classic, "Library", walls: "paint-Sand", accentWall: "wallpaper-Gold Scallops",
            floor: "wood-Dark Herringbone", tiles: ("tiles-White Marble 60 × 60", "tiles-Green Metro"),
            wood: 0x6A4530, fronts: 0x3E4F47, fabric: 0x54665A, textile: 0xE2D6C1, accent: 0xA6493B,
            metal: brass, kitchen: 0x3E4F47, worktop: P.walnut),
        // Japandi
        RoomPalette(
            .japandi, "Sand", walls: "paint-Linen", accentWall: "slats-Oak Slats",
            floor: "wood-White Oak Planks", tiles: ("concrete-Sand Microcement", "tiles-Gray Stone"),
            wood: 0xC3A27B, fronts: 0xE8E0D2, fabric: 0xD9CFC0, textile: 0xEDE5D8, accent: 0x7D8161,
            metal: black, kitchen: 0xC3A27B, worktop: P.concrete),
        RoomPalette(
            .japandi, "Ink", walls: "paint-Warm White", accentWall: "paint-Graphite",
            floor: "wood-Natural Oak Planks", tiles: ("concrete-Light Concrete", "tiles-White 20 × 20"),
            wood: 0x8F6B4B, fronts: 0x2E2B29, fabric: 0xA29A8D, textile: 0xE5DCCD, accent: 0x3B3E42,
            metal: black, kitchen: 0x2E2B29, worktop: P.ash),
    ]

    // MARK: Surfaces

    /// What covers a room in this palette. Ceilings stay as they are.
    /// - Parameters:
    ///   - longest: the wall that looks different, if the palette has one.
    ///   - old: what the room has now.
    public func surfaces(for room: Room, longest: Room.Edge?, keeping old: RoomSurfaces?) -> RoomSurfaces? {
        func wall(_ id: String) -> Covering? { Coverings.item(id, for: .wall)?.covering }
        func ground(_ id: String) -> Covering? { Coverings.item(id, for: .floor)?.covering }
        guard !room.type.isOutdoor else { return old }
        var new = RoomSurfaces(id: room.id, ceiling: old?.ceiling, lowered: old?.lowered)
        switch room.type {
        case .bathroom, .toilet, .laundry:
            new.walls = WallCovering(
                wall(walls), lower: wall(wallTiles), height: room.type == .bathroom ? 2.1 : 1.2)
            new.floor = ground(floorTiles)
        case .kitchen:
            new.walls = WallCovering(wall(walls))
            new.floor = ground(floorTiles)
        case .storage, .other:
            new.walls = WallCovering(wall(walls))
            new.floor = ground(floor)
        default:
            new.walls = WallCovering(wall(walls))
            new.floor = ground(floor)
            if let accentWall, let longest, room.type != .hallway {
                new.set(WallCovering(wall(accentWall)), of: [longest])
            }
        }
        return new
    }

    // MARK: Furniture

    /// An item in these colours. What has its own, like a fridge, a toilet, a plant or a real product,
    /// keeps them.
    public func applied(to item: PlacedItem) -> PlacedItem {
        guard !item.isConnection, let entry = item.catalogItem, entry.product == nil,
            entry.category != .appliances, entry.category != .electronics
        else { return item }
        var item = item
        for (slot, _) in entry.finishes {
            let now = item.finish(slot)
            if let new = tint(for: now.material, slot, of: entry) {
                item.setFinish(Finish(now.material, tint: new), of: slot)
            }
        }
        return item
    }

    private func tint(for material: Finish.Material, _ slot: Slot, of entry: CatalogItem) -> Tint? {
        if case .picture(isMirror: false, _) = entry.shape { return slot == .frame ? wood : nil }
        switch material {
        case .wood: return wood
        case .lacquer:
            if entry.category == .kitchen { return kitchen }
            return [.body, .front, .top].contains(slot) ? fronts : nil
        case .fabric:
            if entry.isRug || entry.hangsAtWindows { return slot == .accent ? accent : textile }
            switch slot {
            case .cushions, .blanket, .accent: return accent
            case .bedding, .shade: return nil
            default: return entry.category == .beds ? wood : fabric
            }
        case .metal: return metal
        default: return nil
        }
    }

    /// Changes a kitchen's look and leaves its cabinets alone.
    public func applied(to style: Kitchen.Style) -> Kitchen.Style {
        var style = style
        style.fronts = Finish(style.fronts.material == .wood ? .wood : .lacquer, tint: kitchen)
        style.worktop = worktop
        style.handles = Finish(.metal, tint: metal)
        return style
    }
}
