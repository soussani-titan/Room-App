import SDCore

/// "Bedroom", then "Bedroom 2".
public struct RoomNames {
    private var used: [String: Int] = [:]
    private var taken: Set<String>

    /// - Parameter used: names that rooms already have.
    public init(used: [String] = []) { taken = Set(used) }

    public mutating func next(for type: RoomType) -> String {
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
        while true {
            used[base, default: 0] += 1
            let count = used[base]!
            let name = count == 1 && base != "Room" ? base : "\(base) \(count)"
            if taken.insert(name).inserted { return name }
        }
    }
}
