import SDCatalog
import SDCore
import SwiftUI

extension CatalogItem.Category {
    public var title: LocalizedStringKey {
        switch self {
        case .seating: "Seating"
        case .tables: "Tables"
        case .beds: "Beds"
        case .storage: "Storage"
        case .lighting: "Lighting"
        case .kitchen: "Kitchen"
        case .bathroom: "Bathroom"
        case .appliances: "Appliances"
        case .electronics: "Electronics"
        case .decor: "Decor"
        case .sport: "Sport & Play"
        case .outdoor: "Outdoor"
        case .heating: "Heating & Cooling"
        case .connections: "Sockets & Pipes"
        }
    }

    public var symbol: String {
        switch self {
        case .seating: "sofa"
        case .tables: "table.furniture"
        case .beds: "bed.double"
        case .storage: "cabinet"
        case .lighting: "lamp.floor"
        case .kitchen: "cooktop"
        case .bathroom: "bathtub"
        case .appliances: "refrigerator"
        case .electronics: "tv"
        case .decor: "photo.artframe"
        case .sport: "dumbbell"
        case .outdoor: "sun.max"
        case .heating: "heater.vertical"
        case .connections: "powerplug"
        }
    }
}

extension RoomStyle {
    public var title: LocalizedStringResource {
        switch self {
        case .scandinavian: "Scandinavian"
        case .modern: "Modern"
        case .minimalist: "Minimalist"
        case .industrial: "Industrial"
        case .classic: "Classic"
        case .japandi: "Japandi"
        }
    }
}

extension Finish.Material {
    public var title: LocalizedStringKey {
        switch self {
        case .wood: "Wood"
        case .fabric: "Fabric"
        case .leather: "Leather"
        case .lacquer: "Lacquer"
        case .metal: "Metal"
        case .chrome: "Chrome"
        case .glass: "Glass"
        case .mirror: "Mirror"
        case .ceramic: "Ceramic"
        case .plastic: "Plastic"
        case .stone: "Stone"
        case .plaster: "Plaster"
        case .plant: "Plant"
        case .screen: "Screen"
        case .glow: "Light"
        }
    }
}

extension CatalogItem.Style {
    public var title: LocalizedStringKey {
        switch self {
        case .modern: "Modern"
        case .scandinavian: "Scandinavian"
        case .industrial: "Industrial"
        case .classic: "Classic"
        case .japandi: "Japandi"
        }
    }
}

extension Slot {
    public var title: LocalizedStringKey {
        switch self {
        case .body: "Body"
        case .front: "Fronts"
        case .top: "Top"
        case .legs: "Legs"
        case .frame: "Frame"
        case .seat: "Seat"
        case .cushions: "Cushions"
        case .bedding: "Bedding"
        case .blanket: "Blanket"
        case .handles: "Handles"
        case .shade: "Shade"
        case .light: "Light"
        case .glass: "Glass"
        case .screen: "Screen"
        case .metal: "Metal Parts"
        case .basin: "Basin"
        case .leaves: "Leaves"
        case .pot: "Pot"
        case .accent: "Accent"
        }
    }

    /// Glass, screens and light have no colour worth choosing.
    public var isPaintable: Bool { ![.glass, .screen, .light].contains(self) }
}

extension UnitSystem {
    /// Width, depth and height, in the order shops write them.
    public func size(_ size: SIMD3<Double>) -> String {
        let lengths = [size.x, size.z, size.y].map(smallLength)
        guard self == .metric else { return lengths.joined(separator: " × ") }
        return lengths.map { $0.replacing(" cm", with: "") }.joined(separator: " × ") + " cm"
    }
}

extension Color {
    public init(_ tint: Tint) { self.init(red: tint.red, green: tint.green, blue: tint.blue) }
}
