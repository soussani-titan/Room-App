import Foundation

/// What one scan pass found, independent of RoomPlan's own types.
///
/// Points are in the AR session's world coordinates, seen from above. Walls are the surfaces
/// facing into the room, so they have no thickness.
public struct ScannedRoom: Codable, Sendable, Equatable, Identifiable {
    public enum Confidence: String, Codable, Sendable { case low, medium, high }

    public struct Wall: Codable, Sendable, Equatable, Identifiable {
        public let id: UUID
        public var start: PlanPoint
        public var end: PlanPoint
        public var bottom: Double
        public var top: Double
        public var confidence: Confidence
        public var isCurved: Bool

        public init(
            id: UUID = UUID(), start: PlanPoint, end: PlanPoint, bottom: Double, top: Double,
            confidence: Confidence = .high, isCurved: Bool = false
        ) {
            self.id = id
            self.start = start
            self.end = end
            self.bottom = bottom
            self.top = top
            self.confidence = confidence
            self.isCurved = isCurved
        }
    }

    public struct Opening: Codable, Sendable, Equatable, Identifiable {
        public let id: UUID
        public var kind: SDCore.Opening.Kind
        public var center: PlanPoint
        /// Along the wall. The sign doesn't matter.
        public var direction: PlanPoint
        public var width: Double
        public var bottom: Double
        public var top: Double

        public init(
            id: UUID = UUID(), kind: SDCore.Opening.Kind, center: PlanPoint, direction: PlanPoint,
            width: Double, bottom: Double, top: Double
        ) {
            self.id = id
            self.kind = kind
            self.center = center
            self.direction = direction
            self.width = width
            self.bottom = bottom
            self.top = top
        }
    }

    /// A part of the room with a use of its own, for example the kitchen in a living room.
    public struct Area: Codable, Sendable, Equatable {
        public var type: RoomType
        public var center: PlanPoint

        public init(type: RoomType, center: PlanPoint) {
            self.type = type
            self.center = center
        }
    }

    /// Furniture or a fixture.
    public struct Object: Codable, Sendable, Equatable, Identifiable {
        public let id: UUID
        public var category: String
        /// More exactly, for example "shelf" for storage or "swivel" for a chair.
        public var kind: String?
        public var center: PlanPoint
        public var direction: PlanPoint
        /// Width, height, depth.
        public var size: SIMD3<Double>
        public var bottom: Double
        public var confidence: Confidence

        public init(
            id: UUID = UUID(), category: String, kind: String? = nil, center: PlanPoint,
            direction: PlanPoint, size: SIMD3<Double>, bottom: Double, confidence: Confidence = .high
        ) {
            self.id = id
            self.category = category
            self.kind = kind
            self.center = center
            self.direction = direction
            self.size = size
            self.bottom = bottom
            self.confidence = confidence
        }
    }

    /// The room this scan is of. A newer scan of the same room has the same ID.
    public var id: UUID
    public var walls: [Wall]
    public var openings: [Opening]
    public var objects: [Object]
    /// The floor's corners in order. Empty when RoomPlan found no floor.
    public var floor: [PlanPoint]
    public var suggestedType: RoomType?
    /// Nil for scans from before 0.5.7.
    public var areas: [Area]?

    public init(
        id: UUID = UUID(), walls: [Wall], openings: [Opening] = [], objects: [Object] = [],
        floor: [PlanPoint] = [], suggestedType: RoomType? = nil, areas: [Area]? = nil
    ) {
        self.id = id
        self.walls = walls
        self.openings = openings
        self.objects = objects
        self.floor = floor
        self.suggestedType = suggestedType
        self.areas = areas
    }

    /// Height of the floor in world coordinates.
    public var base: Double { Self.median(walls.map(\.bottom)) ?? 0 }

    static func median(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.sorted()[values.count / 2]
    }
}
