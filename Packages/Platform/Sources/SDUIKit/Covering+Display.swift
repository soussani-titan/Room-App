import SDCore
import SwiftUI

extension Covering.Kind {
    public var title: LocalizedStringKey {
        switch self {
        case .paint: "Paint"
        case .wallpaper: "Wallpaper"
        case .tiles: "Tiles"
        case .wood: "Wood"
        case .slats: "Slats"
        case .concrete: "Concrete"
        case .carpet: "Carpet"
        }
    }
}

extension Covering.Gloss {
    public var title: LocalizedStringKey {
        switch self {
        case .matte: "Matte"
        case .satin: "Satin"
        case .gloss: "Glossy"
        }
    }
}

extension Covering.Grain {
    public var title: LocalizedStringKey {
        switch self {
        case .plain: "Plain"
        case .marble: "Marble"
        case .terrazzo: "Terrazzo"
        case .concrete: "Concrete"
        case .wood: "Wood"
        case .brick: "Brick"
        }
    }
}

extension Covering.Layout {
    public var title: LocalizedStringKey {
        switch self {
        case .straight: "Straight"
        case .half: "Half Shifted"
        case .third: "One Third Shifted"
        case .staggered: "Irregular"
        case .herringbone: "Herringbone"
        }
    }
}

extension Covering.Motif {
    public var title: LocalizedStringKey {
        switch self {
        case .stripes: "Stripes"
        case .dots: "Dots"
        case .checks: "Checks"
        case .diamonds: "Diamonds"
        case .scallops: "Scallops"
        case .leaves: "Leaves"
        }
    }
}
