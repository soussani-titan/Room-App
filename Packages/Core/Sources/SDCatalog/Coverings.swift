import SDCore

/// Ready-made paints, papers, tiles and floors.
public enum Coverings {
    public struct Item: Sendable, Identifiable {
        public let id: String
        public let name: String
        public let covering: Covering
    }

    public enum Place: Sendable, CaseIterable { case wall, floor, ceiling }

    /// What makes sense on a surface.
    public static func kinds(for place: Place) -> [Covering.Kind] {
        switch place {
        case .wall: [.paint, .wallpaper, .tiles, .slats, .concrete]
        case .floor: [.wood, .tiles, .concrete, .carpet]
        case .ceiling: [.paint, .wood, .slats, .concrete]
        }
    }

    public static func items(_ kind: Covering.Kind, for place: Place) -> [Item] {
        switch kind {
        case .paint: paints
        case .wallpaper: papers
        case .tiles: place == .floor ? floorTiles : wallTiles
        case .wood: boards
        case .slats: slats
        case .concrete: concretes
        case .carpet: carpets
        }
    }

    public static func item(_ id: String, for place: Place) -> Item? {
        kinds(for: place).lazy.flatMap { items($0, for: place) }.first { $0.id == id }
    }

    /// "White Metro", or what it is and its colour when it was mixed by hand.
    public static func name(of covering: Covering) -> String {
        for place in Place.allCases where kinds(for: place).contains(covering.kind) {
            if let item = items(covering.kind, for: place).first(where: { $0.covering == covering }) {
                return item.name
            }
        }
        func part(_ value: Double) -> String {
            let text = String(Int((min(max(value, 0), 1) * 255).rounded()), radix: 16, uppercase: true)
            return text.count < 2 ? "0" + text : text
        }
        let kind =
            switch covering.kind {
            case .paint: "Paint"
            case .wallpaper: "Wallpaper"
            case .tiles: "Tiles"
            case .wood: "Wood"
            case .slats: "Slats"
            case .concrete: "Concrete"
            case .carpet: "Carpet"
            }
        return "\(kind) #\(part(covering.tint.red))\(part(covering.tint.green))\(part(covering.tint.blue))"
    }

    private static func item(_ kind: Covering.Kind, _ name: String, _ covering: Covering) -> Item {
        Item(id: "\(kind.rawValue)-\(name)", name: name, covering: covering)
    }
    private static func paint(_ name: String, _ tint: UInt32) -> Item {
        item(.paint, name, Covering(.paint, tint))
    }
    private static func concrete(_ name: String, _ tint: UInt32) -> Item {
        item(.concrete, name, Covering(.concrete, tint))
    }
    private static func carpet(_ name: String, _ tint: UInt32) -> Item {
        item(.carpet, name, Covering(.carpet, tint))
    }
    private static func paper(
        _ name: String, _ tint: UInt32, _ accent: UInt32, _ motif: Covering.Motif, _ step: Double
    ) -> Item {
        item(.wallpaper, name, Covering(.wallpaper, tint, accent: accent, motif: motif, motifSize: step))
    }
    private static func wallTile(
        _ name: String, _ tint: UInt32, _ grout: UInt32, _ grain: Covering.Grain, _ pieces: Covering.Pieces
    ) -> Item {
        let gloss: Covering.Gloss = grain == .brick || grain == .concrete ? .matte : .gloss
        return item(
            .tiles, name, Covering(.tiles, tint, accent: grout, gloss: gloss, grain: grain, pieces: pieces))
    }
    private static func floorTile(
        _ name: String, _ tint: UInt32, _ grout: UInt32, _ grain: Covering.Grain, _ pieces: Covering.Pieces
    ) -> Item {
        let gloss: Covering.Gloss = grain == .marble || grain == .terrazzo ? .satin : .matte
        return item(
            .tiles, name, Covering(.tiles, tint, accent: grout, gloss: gloss, grain: grain, pieces: pieces))
    }
    private static func board(_ name: String, _ tint: UInt32, _ pieces: Covering.Pieces) -> Item {
        item(.wood, name, Covering(.wood, tint, gloss: .satin, pieces: pieces))
    }
    private static func slat(_ name: String, _ tint: UInt32, _ gap: UInt32) -> Item {
        let pieces = Covering.Pieces(2.4, 0.04, joint: 0.013)
        return item(.slats, name, Covering(.slats, tint, accent: gap, pieces: pieces, angle: 90))
    }

    public static let paints: [Item] = [
        paint("Pure White", 0xFAFAF7), paint("Warm White", 0xF4EFE6), paint("Linen", 0xE8DFD0),
        paint("Sand", 0xD9C8AE),
        paint("Greige", 0xC9C0B3), paint("Pearl Gray", 0xD5D6D4), paint("Stone Gray", 0xA9A9A4),
        paint("Graphite", 0x4B4D50),
        paint("Sage", 0xA9B5A0), paint("Olive", 0x7D8161), paint("Forest", 0x3E5646),
        paint("Mist Blue", 0xBCCBD3),
        paint("Denim", 0x6D87A0), paint("Navy", 0x2C3E55), paint("Blush", 0xE6CCC2),
        paint("Terracotta", 0xC07A5B),
        paint("Ochre", 0xCF9F4C), paint("Plum", 0x6C4A58),
    ]

    static let papers: [Item] = [
        paper("Linen Stripes", 0xEFE8DB, 0xDCCFB9, .stripes, 0.16),
        paper("Navy Stripes", 0xF2F0EA, 0x40566F, .stripes, 0.1),
        paper("Dots", 0xF3ECE4, 0xC99A84, .dots, 0.12), paper("Small Dots", 0x3D5247, 0xD9CFB4, .dots, 0.05),
        paper("Checks", 0xF1EDE4, 0xB9C4B4, .checks, 0.12),
        paper("Diamonds", 0xE9E4DA, 0xA88F63, .diamonds, 0.14),
        paper("Scallops", 0xE7EBE8, 0x7C9A95, .scallops, 0.14),
        paper("Gold Scallops", 0x2F4356, 0xC8A766, .scallops, 0.16),
        paper("Leaves", 0xF2EEE4, 0x8A9C7C, .leaves, 0.24),
        paper("Night Leaves", 0x2F3F39, 0x8FA58B, .leaves, 0.3),
    ]

    static let wallTiles: [Item] = [
        wallTile("White Metro", 0xF7F7F4, 0xCFCFCB, .plain, .init(0.2, 0.1, joint: 0.002, .half)),
        wallTile("Green Metro", 0x5E7F6C, 0xD6D3C8, .plain, .init(0.2, 0.065, joint: 0.002, .half)),
        wallTile("White 20 × 20", 0xF5F5F2, 0xC9C9C5, .plain, .init(0.2, 0.2, joint: 0.002)),
        wallTile("White 60 × 30", 0xF4F3EF, 0xD0CEC9, .plain, .init(0.6, 0.3, joint: 0.002)),
        wallTile("Zellige Blue", 0x6F93A3, 0xDAD8D0, .concrete, .init(0.1, 0.1, joint: 0.002)),
        wallTile(
            "Terracotta Herringbone", 0xBE7B5C, 0xE0D4C6, .concrete,
            .init(0.24, 0.06, joint: 0.002, .herringbone)),
        wallTile("White Marble", 0xF0EFEC, 0xD3D2CE, .marble, .init(0.6, 0.3, joint: 0.0015)),
        wallTile("Gray Stone", 0xA5A39D, 0x8D8B86, .concrete, .init(0.6, 0.3, joint: 0.002)),
        wallTile("Mosaic", 0xDCE3E1, 0xF4F4F1, .plain, .init(0.025, 0.025, joint: 0.002)),
        wallTile("Red Brick", 0xA65D45, 0xC9BFB2, .brick, .init(0.24, 0.071, joint: 0.01, .half)),
        wallTile("White Brick", 0xE9E6DF, 0xD6D2C9, .brick, .init(0.24, 0.071, joint: 0.01, .half)),
    ]

    static let floorTiles: [Item] = [
        floorTile("Light Gray 60 × 60", 0xCBC9C4, 0xADABA6, .concrete, .init(0.6, 0.6, joint: 0.003)),
        floorTile("Anthracite 60 × 60", 0x57585A, 0x6E6F70, .concrete, .init(0.6, 0.6, joint: 0.003)),
        floorTile("Beige 80 × 80", 0xD9CDB9, 0xBFB39F, .concrete, .init(0.8, 0.8, joint: 0.002)),
        floorTile("White Marble 60 × 60", 0xEFEEEB, 0xCCCBC7, .marble, .init(0.6, 0.6, joint: 0.002)),
        floorTile("Terrazzo", 0xE3DED4, 0xCFCAC0, .terrazzo, .init(0.6, 0.6, joint: 0.002)),
        floorTile("Oak Look 120 × 20", 0xC3A27B, 0xA08463, .wood, .init(1.2, 0.2, joint: 0.002, .third)),
        floorTile("Terracotta 20 × 20", 0xBC7B5B, 0xD1C0AC, .concrete, .init(0.2, 0.2, joint: 0.004)),
        floorTile("White Mosaic", 0xEDEDEA, 0xBDBDB9, .plain, .init(0.05, 0.05, joint: 0.003)),
    ]

    static let boards: [Item] = [
        board("Light Oak Planks", 0xD6B88F, .init(1.9, 0.19, joint: 0.001, .staggered)),
        board("Natural Oak Planks", 0xC39A6B, .init(1.9, 0.19, joint: 0.001, .staggered)),
        board("White Oak Planks", 0xDCCFBB, .init(1.9, 0.19, joint: 0.001, .staggered)),
        board("Smoked Oak Planks", 0x8A6647, .init(1.9, 0.19, joint: 0.001, .staggered)),
        board("Walnut Planks", 0x6F4D36, .init(1.5, 0.14, joint: 0.001, .staggered)),
        board("Gray Oak Planks", 0xA79C8C, .init(1.9, 0.19, joint: 0.001, .staggered)),
        board("Oak Herringbone", 0xC9A377, .init(0.6, 0.12, joint: 0.0008, .herringbone)),
        board("Dark Herringbone", 0x6B4A35, .init(0.49, 0.07, joint: 0.0008, .herringbone)),
        board("Oak Strips", 0xCFA878, .init(0.9, 0.065, joint: 0.0008, .staggered)),
    ]

    static let slats: [Item] = [
        slat("Oak Slats", 0xC9A377, 0x2B2622), slat("Walnut Slats", 0x75513A, 0x1E1A18),
        slat("Black Slats", 0x3A3A3B, 0x161616),
        slat("White Slats", 0xF1EFEA, 0xA9A7A2),
    ]

    static let concretes: [Item] = [
        concrete("Light Concrete", 0xC4C2BD), concrete("Concrete", 0xA3A19C),
        concrete("Dark Concrete", 0x6A6A69), concrete("Sand Microcement", 0xCFC0A9),
        concrete("White Microcement", 0xE8E5DF),
    ]

    static let carpets: [Item] = [
        carpet("Cream Carpet", 0xE3DACB), carpet("Gray Carpet", 0xA5A5A3),
        carpet("Charcoal Carpet", 0x515254), carpet("Sand Carpet", 0xC4B196),
        carpet("Blue Carpet", 0x5F7488), carpet("Green Carpet", 0x6F7D69),
    ]
}

extension Covering {
    /// The share of what is bought that ends up as offcuts, as tilers and floor layers usually plan it.
    public var waste: Double {
        switch kind {
        case .paint, .concrete: 0
        case .wallpaper: 0.15
        case .carpet, .slats: 0.1
        case .tiles, .wood:
            pieces?.layout == .herringbone || angle.truncatingRemainder(dividingBy: 90) != 0 ? 0.15 : 0.1
        }
    }
}
