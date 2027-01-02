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

extension Floor {
    /// Which side of a room a wall is on.
    public func title(of wall: Room.Edge, in room: Room) -> LocalizedStringKey {
        sides(of: room).first { $0.edges.contains(wall) }.map { Self.position(of: $0).title } ?? "Wall"
    }
}
