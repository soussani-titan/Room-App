import Foundation
import SDCore

/// The scan inside a project package. Every part is saved as soon as it ends, so a crash or an
/// expired signature costs at most the room being scanned.
///
/// - `scan/<part>/raw.json`: RoomPlan's raw data, never changed
/// - `scan/<part>/captured.json`: RoomPlan's processed room
/// - `scan/<part>/room.json`: the same room in SpaceDraft's own format
/// - `scan/<part>/part.json`: when and how well it was scanned
/// - `scan/finished`: present once the home was built from all parts
/// - `scan/home.json`: which parts the home was built from, and how it looked then
/// - `maps/home.worldmap`: lets the phone find its position again
/// - `maps/design.worldmap`, `maps/design.json`: the same from the last time in AR
public struct ScanStore: Sendable {
    public struct PartInfo: Codable, Sendable, Equatable, Identifiable {
        public let id: UUID
        public var startedAt: Date
        public var seconds: Double
        /// From 0 to 1.
        public var goodTracking: Double
        /// The room this part scans again. Nil for a new room, which takes the part's ID.
        public var replaces: UUID?
        /// What the camera recognized. Nil for parts from before 0.5.8.
        public var sightings: Sightings?
        public var room: UUID { replaces ?? id }

        public init(
            id: UUID, startedAt: Date, seconds: Double, goodTracking: Double, replaces: UUID? = nil
        ) {
            self.id = id
            self.startedAt = startedAt
            self.seconds = seconds
            self.goodTracking = goodTracking
            self.replaces = replaces
        }
    }

    /// What the home was built from.
    public struct Built: Codable, Sendable, Equatable {
        public var parts: Set<UUID>
        /// The home as it came out. Nil when new rooms were added to an edited home.
        public var home: Building?
        /// The user started over, so the next scan replaces the home instead of adding to it.
        public var isForNewHome: Bool
        /// The furniture that came from the scan, as it was placed. Nil for homes from before 0.5.7.
        public var items: [PlacedItem]?

        public init(
            parts: Set<UUID>, home: Building?, isForNewHome: Bool = false, items: [PlacedItem]? = nil
        ) {
            self.items = items
            self.parts = parts
            self.home = home
            self.isForNewHome = isForNewHome
        }
    }

    /// A newer map, made in AR, and where the home was on it.
    public struct DesignMap: Codable, Sendable, Equatable {
        public var floor: Floor.ID
        public var placement: HomePlacement
        /// Tells whether the plan was turned or moved since.
        public var scanFrame: PlanFrame?

        public init(floor: Floor, placement: HomePlacement) {
            self.floor = floor.id
            self.placement = placement
            scanFrame = floor.scanFrame
        }
    }

    private let scan: URL
    public let worldMapURL: URL
    public let designMapURL: URL
    private var designInfoURL: URL {
        designMapURL.deletingLastPathComponent().appendingPathComponent("design.json")
    }
    private var finishedURL: URL { scan.appendingPathComponent("finished") }
    private var builtURL: URL { scan.appendingPathComponent("home.json") }

    public init(package: URL) {
        scan = package.appendingPathComponent("scan", isDirectory: true)
        worldMapURL = package.appendingPathComponent("maps/home.worldmap")
        designMapURL = package.appendingPathComponent("maps/design.worldmap")
    }

    private func file(_ name: String, _ part: UUID) -> URL {
        scan.appendingPathComponent(part.uuidString, isDirectory: true).appendingPathComponent(name)
    }

    private static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    // MARK: Writing

    /// Call before processing starts, so a failure there can be retried later.
    public func saveRaw(_ data: Data, for part: PartInfo) throws {
        try Self.write(data, to: file("raw.json", part.id))
        try saveInfo(part)
    }

    /// For a part whose raw data can't be saved. It still counts once its room is there.
    public func saveInfo(_ part: PartInfo) throws {
        // After the raw data: a folder counts as a part only once this exists.
        try Self.write(JSONEncoder().encode(part), to: file("part.json", part.id))
        try? FileManager.default.removeItem(at: finishedURL)
    }

    /// - Parameter captured: RoomPlan's own room, which only lining up with other rooms needs.
    public func saveRoom(_ room: ScannedRoom, captured: Data?, for part: UUID) throws {
        if let captured { try Self.write(captured, to: file("captured.json", part)) }
        try Self.write(JSONEncoder().encode(room), to: file("room.json", part))
    }

    public func saveWorldMap(_ data: Data) throws { try Self.write(data, to: worldMapURL) }

    public func saveDesignMap(_ map: Data, _ info: DesignMap) throws {
        // Never an old position with a new map.
        try? FileManager.default.removeItem(at: designInfoURL)
        try Self.write(map, to: designMapURL)
        try Self.write(JSONEncoder().encode(info), to: designInfoURL)
    }

    /// Deletes every part. Positions of a later scan have nothing to do with the earlier ones.
    public func startOver() throws {
        for part in parts() { discard(part.id) }
        for url in [worldMapURL, designMapURL, designInfoURL, finishedURL] {
            try? FileManager.default.removeItem(at: url)
        }
        let old = Built(parts: [], home: nil, isForNewHome: true, items: built?.items)
        try Self.write(JSONEncoder().encode(old), to: builtURL)
    }

    public func discard(_ part: UUID) {
        try? FileManager.default.removeItem(at: scan.appendingPathComponent(part.uuidString))
    }

    /// Call once the home is saved. Parts that were scanned again since are no longer needed.
    public func markFinished(_ built: Built) throws {
        try Self.write(JSONEncoder().encode(built), to: builtURL)
        try Self.write(Data(), to: finishedURL)
        let newest = Dictionary(parts().map { ($0.room, $0.id) }, uniquingKeysWith: { $1 })
        for part in parts() where built.parts.contains(part.id) && newest[part.room] != part.id {
            discard(part.id)
        }
    }

    /// Nil for homes from before 0.3.1, and while nothing was built.
    public var built: Built? {
        (try? Data(contentsOf: builtURL)).flatMap { try? JSONDecoder().decode(Built.self, from: $0) }
    }

    // MARK: Reading

    /// In the order they were scanned.
    public func parts() -> [PartInfo] {
        let folders =
            (try? FileManager.default.contentsOfDirectory(at: scan, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("part.json")) else {
                return nil
            }
            return try? JSONDecoder().decode(PartInfo.self, from: data)
        }.sorted { ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString) }
    }

    /// Nil while the part hasn't been processed.
    public func room(_ part: PartInfo) -> ScannedRoom? {
        guard let data = try? Data(contentsOf: file("room.json", part.id)),
            var room = try? JSONDecoder().decode(ScannedRoom.self, from: data)
        else { return nil }
        room.id = part.room
        return room
    }

    public func raw(_ part: UUID) throws -> Data { try Data(contentsOf: file("raw.json", part)) }
    public func captured(_ part: UUID) throws -> Data { try Data(contentsOf: file("captured.json", part)) }
    public var hasWorldMap: Bool { FileManager.default.fileExists(atPath: worldMapURL.path) }
    /// Nil when there is none for this floor, or the plan was turned since.
    public func designMap(of floor: Floor) -> DesignMap? {
        guard let data = try? Data(contentsOf: designInfoURL),
            let map = try? JSONDecoder().decode(DesignMap.self, from: data), map.floor == floor.id,
            map.scanFrame == floor.scanFrame, FileManager.default.fileExists(atPath: designMapURL.path)
        else { return nil }
        return map
    }
    /// True when rooms were scanned but never turned into a home.
    public var isUnfinished: Bool {
        !FileManager.default.fileExists(atPath: finishedURL.path) && !parts().isEmpty
    }
}
