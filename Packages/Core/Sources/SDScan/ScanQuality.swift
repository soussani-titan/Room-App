import Foundation
import SDCore

/// How far a room's scan can be trusted, and why not further.
public struct ScanQuality: Sendable, Equatable {
    public enum Grade: Int, Sendable, Comparable {
        case poor, fair, good
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Weakness: Sendable, Equatable {
        /// Share of the time in which the phone didn't know exactly where it was.
        case lostTracking(Double)
        /// Share of the wall length that RoomPlan isn't sure about.
        case unsureWalls(Double)
        /// Share of the room's outline where no wall was seen.
        case missingWalls(Double)
    }

    public var grade: Grade
    /// Worst first.
    public var weaknesses: [Weakness]

    public init(_ room: ScannedRoom, goodTracking: Double) {
        let length = room.walls.reduce(0) { $0 + ($1.end - $1.start).length }
        let unsure = room.walls.filter { $0.confidence != .high }
            .reduce(0) { $0 + ($1.end - $1.start).length * ($1.confidence == .low ? 1 : 0.5) }
        let outline = room.floor.indices.reduce(0) {
            $0 + (room.floor[$1] - room.floor[($1 + 1) % room.floor.count]).length
        }
        // Passages without a wall are normal. Only what they don't explain counts.
        let passages = room.openings.filter { $0.kind == .passage }.reduce(0) { $0 + $1.width }
        let missing = outline > 0 ? max(outline - length - passages, 0) / outline : 0
        let found: [(weakness: Weakness, share: Double, fair: Double, poor: Double)] = [
            (.lostTracking(1 - goodTracking), 1 - goodTracking, 0.1, 0.3),
            (.unsureWalls(length > 0 ? unsure / length : 1), length > 0 ? unsure / length : 1, 0.15, 0.5),
            (.missingWalls(missing), missing, 0.1, 0.3),
        ]
        let weak = found.filter { $0.share > $0.fair }.sorted { $0.share / $0.poor > $1.share / $1.poor }
        weaknesses = weak.map(\.weakness)
        grade = weak.isEmpty ? .good : weak.contains { $0.share > $0.poor } ? .poor : .fair
    }
}
