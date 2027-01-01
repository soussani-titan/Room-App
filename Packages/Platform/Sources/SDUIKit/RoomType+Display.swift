import SDCore
import SwiftUI

extension RoomType {
    public var title: LocalizedStringKey {
        switch self {
        case .living: "Living Room"
        case .kitchen: "Kitchen"
        case .bedroom: "Bedroom"
        case .bathroom: "Bathroom"
        case .toilet: "Toilet"
        case .hallway: "Hallway"
        case .office: "Office"
        case .kids: "Kids' Room"
        case .laundry: "Laundry"
        case .storage: "Storage"
        case .balcony: "Balcony"
        case .other: "Other"
        }
    }

    public var symbol: String {
        switch self {
        case .living: "sofa"
        case .kitchen: "refrigerator"
        case .bedroom, .kids: "bed.double"
        case .bathroom: "bathtub"
        case .toilet: "toilet"
        case .hallway: "door.left.hand.open"
        case .office: "desktopcomputer"
        case .laundry: "washer"
        case .storage: "archivebox"
        case .balcony: "sun.max"
        case .other: "square"
        }
    }
}
