import Foundation

/// Ready-made homes, so the whole design flow works without a scan.
public enum DemoHome: String, CaseIterable, Sendable, Identifiable {
    case studio, apartment, house

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .studio: "Studio"
        case .apartment: "Two-Bedroom Apartment"
        case .house: "Two-Floor House"
        }
    }

    public func makeProject(now: Date = Date()) -> Project {
        var project = Project(name: title, createdAt: now)
        // The shapes are constants and tests build every one, so a failure is a programming error.
        do { project.building = try makeBuilding() } catch { preconditionFailure("Bad demo home: \(error)") }
        return project
    }

    func makeBuilding() throws -> Building {
        switch self {
        case .studio: Building(floors: [try Self.studio()])
        case .apartment: Building(floors: [try Self.apartment()])
        case .house: Building(floors: try Self.house())
        }
    }

    private static func studio() throws -> Floor {
        var floor = try FloorBuilder().build(
            name: "Ground Floor",
            rooms: [
                .init("Living Area", .living, x: 0...5, y: 0...6),
                .init("Kitchen", .kitchen, x: 5...7.5, y: 0...3.5),
                .init("Bathroom", .bathroom, x: 5...7.5, y: 3.5...6),
            ])
        try floor.openWall(at: [5, 1.5])
        try floor.addOpening(.door, at: [1.2, 6], width: 0.9, height: 2.1)
        try floor.addOpening(.door, at: [5, 4.6], width: 0.8, height: 2.05)
        try floor.addOpening(.window, at: [2.5, 0], width: 2.2, height: 1.5, sill: 0.9)
        try floor.addOpening(.window, at: [6.2, 0], width: 1.2, height: 1.1, sill: 1.1)
        try floor.addOpening(.window, at: [7.5, 4.8], width: 0.6, height: 0.6, sill: 1.6)
        return floor
    }

    /// About 60 square metres, the size the owner is furnishing.
    private static func apartment() throws -> Floor {
        var floor = try FloorBuilder().build(
            name: "Ground Floor",
            rooms: [
                .init("Living Room", .living, x: 0...4.6, y: 0...4.4),
                .init("Kitchen", .kitchen, x: 4.6...7.6, y: 0...3),
                .init("Bedroom", .bedroom, x: 7.6...11, y: 0...4.4),
                // L-shaped hallway.
                .init(
                    "Hallway", .hallway,
                    [[4.6, 3], [7.6, 3], [7.6, 6.2], [6.2, 6.2], [6.2, 4.4], [4.6, 4.4]]),
                .init("Second Bedroom", .kids, x: 7.6...11, y: 4.4...7.6),
                .init("Bathroom", .bathroom, [[3.6, 4.4], [6.2, 4.4], [6.2, 7.6], [3.6, 7.6]]),
                .init("Entry", .hallway, x: 6.2...7.6, y: 6.2...7.6),
            ])
        try floor.openWall(at: [6.9, 6.2])
        try floor.addOpening(.door, at: [6.9, 7.6], width: 0.95, height: 2.1)
        try floor.addOpening(.passage, at: [4.6, 3.7], width: 1, height: 2.3)
        try floor.addOpening(.door, at: [6.1, 3], width: 0.9, height: 2.05)
        try floor.addOpening(.door, at: [7.6, 3.7], width: 0.8, height: 2.05)
        try floor.addOpening(.door, at: [7.6, 5.2], width: 0.8, height: 2.05)
        try floor.addOpening(.door, at: [6.2, 5.3], width: 0.8, height: 2.05)
        try floor.addOpening(.window, at: [2.3, 0], width: 2.4, height: 1.5, sill: 0.9)
        try floor.addOpening(.window, at: [6.1, 0], width: 1.4, height: 1.3, sill: 1.1)
        try floor.addOpening(.window, at: [9.3, 0], width: 1.6, height: 1.5, sill: 0.9)
        try floor.addOpening(.window, at: [9.3, 7.6], width: 1.6, height: 1.5, sill: 0.9)
        return floor
    }

    private static func house() throws -> [Floor] {
        var ground = try FloorBuilder().build(
            name: "Ground Floor",
            rooms: [
                .init("Living Room", .living, x: 0...6, y: 0...5),
                .init("Kitchen", .kitchen, x: 6...10, y: 0...5),
                .init("Hall", .hallway, x: 0...6, y: 5...8),
                .init("Toilet", .toilet, x: 6...8, y: 5...8),
                .init("Laundry", .laundry, x: 8...10, y: 5...8),
            ])
        try ground.addOpening(.door, at: [1.2, 8], width: 1, height: 2.1)
        try ground.addOpening(.passage, at: [3, 5], width: 1.6, height: 2.3)
        try ground.addOpening(.passage, at: [6, 2.5], width: 1.4, height: 2.3)
        try ground.addOpening(.door, at: [6, 6.5], width: 0.8, height: 2.05)
        try ground.addOpening(.door, at: [9, 5], width: 0.8, height: 2.05)
        try ground.addOpening(.window, at: [3, 0], width: 3, height: 2.2, sill: 0.1)
        try ground.addOpening(.window, at: [8, 0], width: 1.6, height: 1.2, sill: 1.1)
        try ground.addOpening(.window, at: [0, 2.5], width: 1.8, height: 1.5, sill: 0.9)

        var upper = try FloorBuilder().build(
            name: "Upper Floor", elevation: 3,
            rooms: [
                .init("Main Bedroom", .bedroom, x: 0...5, y: 0...5),
                .init("Kids' Room", .kids, x: 5...10, y: 0...5),
                .init("Landing", .hallway, x: 0...6, y: 5...8),
                .init("Bathroom", .bathroom, x: 6...10, y: 5...8),
            ])
        try upper.addOpening(.door, at: [2.5, 5], width: 0.8, height: 2.05)
        try upper.addOpening(.door, at: [5.5, 5], width: 0.8, height: 2.05)
        try upper.addOpening(.door, at: [6, 6.5], width: 0.8, height: 2.05)
        try upper.addOpening(.window, at: [2.5, 0], width: 2, height: 1.5, sill: 0.9)
        try upper.addOpening(.window, at: [7.5, 0], width: 2, height: 1.5, sill: 0.9)
        try upper.addOpening(.window, at: [10, 6.5], width: 0.8, height: 0.8, sill: 1.5)
        return [ground, upper]
    }
}
