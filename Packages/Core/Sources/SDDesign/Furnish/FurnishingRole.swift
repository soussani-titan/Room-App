import SDCatalog
import SDCore

/// What a piece of furniture is for in a room. One sofa is as good as another here.
enum FurnishingRole: Hashable {
    case sofa, armchair, lowTable, sideTable, screenCabinet, screen, rug, floorLamp, tableLamp
    case ceilingLight, pendant, wallLight
    case storage, chest, plant, curtain, picture, mirror
    case diningTable, chair, bed, nightstand, wardrobe, desk, deskChair, toys, shoes, coats, console, bench
    case washer, outdoorSeat, outdoorTable, kitchen

    init?(_ item: PlacedItem) {
        guard let entry = item.catalogItem, !item.isConnection else { return nil }
        self.init(entry)
    }

    init?(_ entry: CatalogItem) {
        func has(_ word: String) -> Bool { entry.keywords.contains(word) }
        if entry.category == .kitchen {
            self = .kitchen
            return
        }
        if let builtIn = BuiltIn(catalogID: entry.id) {
            switch builtIn {
            case .wardrobe, .slidingWardrobe, .openCloset: self = .wardrobe
            case .shelves: self = .storage
            case .mediaWall: self = .screenCabinet
            case .sideboard: self = .chest
            case .desk: self = .desk
            }
            return
        }
        if entry.category == .outdoor {
            switch entry.shape {
            case .table: self = .outdoorTable
            case .sofa, .chair, .bench, .lounger: self = .outdoorSeat
            case .plant, .planter: self = .plant
            case .rug: self = .rug
            default: return nil
            }
            return
        }
        switch entry.shape {
        case .sofa: self = entry.size.x > 1.3 ? .sofa : .armchair
        case .chair(.lounge): self = .armchair
        case .bed, .bunkBed, .crib: self = .bed
        case .rug: self = .rug
        case .television: self = .screen
        case .table:
            if has("bedside") {
                self = .nightstand
            } else if has("work") {
                self = .desk
            } else if has("end") {
                self = .sideTable
            } else if has("low") {
                self = .lowTable
            } else if has("entry") {
                self = .console
            } else {
                self = .diningTable
            }
        case .cabinet:
            if has("bedside") {
                self = .nightstand
            } else if has("media") || has("tv") {
                self = .screenCabinet
            } else if has("closet") {
                self = .wardrobe
            } else if has("coats") {
                self = .coats
            } else if has("shoes") {
                self = .shoes
            } else if has("toys") {
                self = .toys
            } else if has("commode") || has("buffet") {
                self = .chest
            } else {
                self = .storage
            }
        case .chair, .stool: self = .chair
        case .bench: self = .bench
        case .officeChair: self = .deskChair
        case .coatRack: self = .coats
        case .curtain, .blind: self = .curtain
        case .plant, .planter: self = .plant
        case .picture(let isMirror, _): self = isMirror ? .mirror : .picture
        case .washer: self = .washer
        case .lamp:
            switch entry.mount {
            case .floor: self = .floorLamp
            case .surface: self = .tableLamp
            case .wall: self = .wallLight
            case .ceiling:
                switch entry.shape {
                case .lamp(.pendantDome), .lamp(.pendantGlobe), .lamp(.pendantDrum), .lamp(.bar):
                    self = .pendant
                default: self = .ceilingLight
                }
            }
        default: return nil
        }
    }
}
