import Foundation
import SDCore

/// Saved states of a project, so a bold change can always be taken back later.
///
/// Each one is a folder in the project package:
/// - `versions/<uuid>/project.json`: the whole project as it was
/// - `versions/<uuid>/version.json`: what the list shows. Written last; without it, the version
///   doesn't count.
public struct VersionStore: Sendable {
    public struct Version: Codable, Sendable, Equatable, Identifiable {
        public enum Origin: String, Codable, Sendable {
            /// The user saved it.
            case saved
            /// Saved by the app before rooms were added or scanned again.
            case beforeScan
            /// Saved by the app before an older version came back.
            case beforeRestore
        }

        public let id: UUID
        public var date: Date
        public var origin: Origin
        /// The user's own name for it.
        public var label: String?
        public var roomCount: Int
        public var area: Double
    }

    /// Only this many of the app's own versions are kept. The user's are never removed.
    static let automaticLimit = 10
    static let folder = "versions"

    private let root: URL

    init(package: URL) { root = package.appendingPathComponent(Self.folder, isDirectory: true) }

    private func folder(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    /// Does nothing for an automatic version that equals the newest one.
    @discardableResult
    public func save(
        _ project: Project, origin: Version.Origin, label: String? = nil, now: Date = Date()
    ) throws -> Version? {
        let existing = list()
        if origin != .saved, let newest = existing.first,
            try load(newest.id).building == project.building
        {
            return nil
        }
        let version = Version(
            id: UUID(), date: now, origin: origin, label: label, roomCount: project.building.roomCount,
            area: project.building.area)
        let folder = folder(version.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try ProjectStore.encoder([.sortedKeys]).encode(project)
                .write(to: folder.appendingPathComponent("project.json"), options: .atomic)
            try ProjectStore.encoder([.sortedKeys]).encode(version)
                .write(to: folder.appendingPathComponent("version.json"), options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        let automatic = ([version] + existing).filter { $0.origin != .saved }
        for old in automatic.dropFirst(Self.automaticLimit) { try? delete(old.id) }
        return version
    }

    /// Newest first.
    public func list() -> [Version] {
        let folders =
            (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            (try? Data(contentsOf: folder.appendingPathComponent("version.json")))
                .flatMap { try? ProjectStore.decoder().decode(Version.self, from: $0) }
        }.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    public func load(_ id: UUID) throws -> Project {
        try ProjectStore.decode(Data(contentsOf: folder(id).appendingPathComponent("project.json")))
    }

    public func delete(_ id: UUID) throws { try FileManager.default.removeItem(at: folder(id)) }
}
