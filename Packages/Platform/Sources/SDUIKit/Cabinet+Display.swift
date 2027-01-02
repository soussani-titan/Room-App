import SDCatalog
import SDCore
import SwiftUI

extension Cabinet.Handle {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .knob: "Knobs"
        case .bar: "Bars"
        }
    }
}

extension Cabinet.Fill {
    public var title: LocalizedStringKey {
        switch self {
        case .open: "Open"
        case .door: "Door"
        case .glassDoor: "Glass Door"
        case .drawer: "Drawer"
        case .panel: "Panel"
        case .rail: "Clothes Rail"
        case .space: "Space for Legs"
        }
    }
}

extension Cabinet.Base {
    public var title: LocalizedStringKey {
        switch self {
        case .none: "None"
        case .plinth: "Plinth"
        case .legs: "Legs"
        case .castors: "Wheels"
        }
    }
}

extension Cabinet.Doors {
    public var title: LocalizedStringKey {
        switch self {
        case .hinged: "Hinged"
        case .sliding: "Sliding"
        }
    }
}

extension BuiltIn.Inside {
    public var title: LocalizedStringKey {
        switch self {
        case .shelves: "Shelves"
        case .drawersBelow: "Shelves and Drawers"
        case .hanging: "Long Clothes"
        case .doubleHanging: "Two Clothes Rails"
        case .hangingOverDrawers: "Clothes Rail and Drawers"
        case .leftOpen: "One Open Space"
        }
    }
}
