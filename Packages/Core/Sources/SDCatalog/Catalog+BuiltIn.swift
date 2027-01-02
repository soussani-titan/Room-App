import SDCore

extension BuiltIn {
    var name: String {
        switch self {
        case .wardrobe: "Built-In Wardrobe"
        case .slidingWardrobe: "Built-In Wardrobe, Sliding Doors"
        case .openCloset: "Open Closet"
        case .shelves: "Built-In Shelves"
        case .mediaWall: "TV Wall"
        case .sideboard: "Built-In Sideboard"
        case .desk: "Built-In Desk"
        }
    }
}

/// Furniture that is built to measure. Its own editor changes what is in it.
extension Catalog {
    static let built: [CatalogItem] = BuiltIn.allCases.map { kind in
        let usual = kind.usual
        let size = SIMD3(usual.width, usual.height ?? 2.4, usual.depth)
        let body = kind == .shelves || kind == .mediaWall ? Palette.oak : Palette.white
        let front = kind == .desk || kind == .sideboard ? Palette.oak : Palette.white
        let rooms: Set<RoomType> =
            switch kind {
            case .wardrobe, .slidingWardrobe, .openCloset: [.bedroom, .hallway, .kids]
            case .shelves: [.living, .office, .kids, .hallway]
            case .mediaWall, .sideboard: [.living]
            case .desk: [.office, .bedroom, .kids]
            }
        return CatalogItem(
            kind.catalogID, kind.name, kind == .desk ? .tables : .storage, rooms,
            .cabinet(kind.cabinet(size)), size,
            [
                .body: body, .front: front, .top: front, .legs: Palette.graphite, .handles: Palette.black,
                .metal: Palette.steel, .glass: Palette.clear,
            ], words: "custom made to measure fitted alcove closet bookcase", flex: .much)
    }
}
