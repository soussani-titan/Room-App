import SDCore

/// How a material takes light. Used on screen and in exports, so both look alike.
public struct Surface: Sendable, Equatable {
    public var roughness: Double
    public var metallic = 0.0
    public var opacity = 1.0
}

extension Finish.Material {
    public var surface: Surface {
        switch self {
        case .wood: Surface(roughness: 0.6)
        case .fabric, .plant: Surface(roughness: 0.95)
        case .leather: Surface(roughness: 0.45)
        case .lacquer, .plastic: Surface(roughness: 0.4)
        case .stone: Surface(roughness: 0.3)
        case .plaster: Surface(roughness: 0.9)
        case .ceramic: Surface(roughness: 0.15)
        case .screen: Surface(roughness: 0.12)
        // There is little to reflect yet, so full metal would look black.
        case .metal: Surface(roughness: 0.4, metallic: 0.5)
        case .chrome: Surface(roughness: 0.15, metallic: 0.5)
        case .mirror: Surface(roughness: 0.05, metallic: 0.4)
        case .glass: Surface(roughness: 0.05, opacity: 0.25)
        case .glow: Surface(roughness: 1)
        }
    }
}

extension ScenePart.Role {
    /// What the parts of an undecorated home look like.
    public var finish: Finish {
        switch self {
        case .exteriorWall: Finish(.plaster, 0xe6e6e6)
        case .interiorWall: Finish(.plaster, 0xf2f2f2)
        case .leaf(let finish), .fitting(let finish): finish
        case .glass: Finish(.glass, 0x99c7d9)
        case .ceiling: Finish(.plaster, 0xf7f7f7)
        case .strip(let tint), .shine(let tint): Finish(.glow, tint: tint)
        case .floor(let type):
            switch type {
            case .kitchen, .bathroom, .toilet, .laundry: Finish(.ceramic, 0xb8c7cc)
            case .hallway, .storage: Finish(.plaster, 0xbdad99)
            case .balcony: Finish(.plaster, 0xadb3a8)
            case .living, .bedroom, .office, .kids, .other: Finish(.wood, 0xc79e73)
            }
        }
    }
}
