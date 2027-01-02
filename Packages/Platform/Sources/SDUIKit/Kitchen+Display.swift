import SDCore
import SDDesign
import SwiftUI

extension Kitchen.Unit.Kind {
    public var title: LocalizedStringKey {
        switch self {
        case .doors: "Cupboard"
        case .drawers: "Drawers"
        case .open: "Open Shelves"
        case .corner: "Corner Cabinet"
        case .sink: "Sink"
        case .hob(hasOven: true): "Hob and Oven"
        case .hob(hasOven: false): "Hob"
        case .dishwasher: "Dishwasher"
        case .washer: "Washing Machine"
        case .pantry: "Tall Cabinet"
        case .ovenTower: "Tall Oven Cabinet"
        case .fridge: "Fridge"
        case .wallDoors: "Wall Cabinet"
        case .wallGlass: "Glass Wall Cabinet"
        case .wallOpen: "Wall Shelves"
        case .hood: "Extractor Hood"
        case .filler: "Filler Panel"
        case .gap: "Gap"
        }
    }
}

extension KitchenPlanner.Missing {
    /// Within a sentence.
    public var name: String {
        switch self {
        case .sink: String(localized: "sink")
        case .hob: String(localized: "hob")
        case .fridge: String(localized: "fridge")
        case .dishwasher: String(localized: "dishwasher")
        case .oven: String(localized: "oven")
        case .washer: String(localized: "washing machine")
        case .pantry: String(localized: "tall cabinet")
        }
    }
}

extension Kitchen.Wishes.Appliance {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .builtIn: "Built In"
        case .freestanding: "Freestanding"
        }
    }
}

extension Kitchen.Wishes.Oven {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .underHob: "Under the Hob"
        case .tower: "At Eye Level"
        }
    }
}

extension Kitchen.Wishes.Extra {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .peninsula: "Peninsula"
        case .island: "Island"
        }
    }
}

extension Kitchen.Style.Backsplash {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .low: "Low"
        case .full: "Full Height"
        }
    }
}

extension Cabinet.Handle {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .knob: "Knobs"
        case .bar: "Bars"
        }
    }
}
