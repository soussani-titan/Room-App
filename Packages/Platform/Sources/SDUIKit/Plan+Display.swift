import SDCore
import SDDesign
import SwiftUI

extension Opening.Kind {
    public var title: LocalizedStringKey {
        switch self {
        case .door: "Door"
        case .window: "Window"
        case .passage: "Passage"
        }
    }

    public var symbol: String {
        switch self {
        case .door: "door.left.hand.closed"
        case .window: "window.vertical.closed"
        case .passage: "rectangle.portrait"
        }
    }
}

extension Floor.SidePosition {
    /// As seen on the plan.
    public var title: LocalizedStringKey {
        switch self {
        case .top: "top side"
        case .right: "right side"
        case .bottom: "bottom side"
        case .left: "left side"
        }
    }
}
