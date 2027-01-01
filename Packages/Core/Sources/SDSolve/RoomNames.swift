import SDCore

/// "Bedroom", then "Bedroom 2".
struct RoomNames {
    private var used: [String: Int] = [:]

    mutating func next(for type: RoomType) -> String {
        let base =
            switch type {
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
            case .other: "Room"
            }
        used[base, default: 0] += 1
        let count = used[base]!
        return count == 1 && base != "Room" ? base : "\(base) \(count)"
    }
}
