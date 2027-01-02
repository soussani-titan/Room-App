import Foundation
import SDCore

/// Reads and writes project packages in one folder.
///
/// Each project is a `<uuid>.spacedraft` directory:
/// - `project.json`: the last full save
/// - `project.previous.json`: the full save before that, used if the newest is damaged
/// - `journal.ndjson`: edits made since, one per line
/// - `scan`, `maps`: see `ScanStore`
/// - `versions`: see `VersionStore`
public struct ProjectStore: Sendable {
    public enum StoreError: Error, Equatable {
        /// Saved by a newer app version; opening it could lose data.
        case newerSchema(found: Int, supported: Int)
    }

    public struct Listing: Sendable {
        public var projects: [Project]
        /// Packages that exist but could not be read. Shown to the user, never deleted.
        public var unreadable: [URL]
    }

    public struct DeletedProject: Sendable, Identifiable {
        public var project: Project
        public var deletedAt: Date
        public var id: UUID { project.id }
    }

    public static let packageExtension = "spacedraft"
    public static let deletedProjectLifetime: TimeInterval = 30 * 24 * 3600

    private static let modelFile = "project.json"
    private static let previousFile = "project.previous.json"
    private static let journalFile = "journal.ndjson"
    private static let deletionFile = "deleted-at"

    public let root: URL
    private var trash: URL { root.appendingPathComponent("Recently Deleted", isDirectory: true) }

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    public func packageURL(for id: UUID) -> URL { Self.package(id, in: root) }

    private static func package(_ id: UUID, in folder: URL) -> URL {
        folder.appendingPathComponent("\(id.uuidString).\(packageExtension)", isDirectory: true)
    }

    // MARK: Saving

    /// Writes the whole project and clears the journal.
    public func save(_ project: Project) throws {
        let files = FileManager.default
        let package = packageURL(for: project.id)
        try files.createDirectory(at: package, withIntermediateDirectories: true)
        try pieces(of: project.id).keep(for: project)
        let model = package.appendingPathComponent(Self.modelFile)
        let data = try Self.encoder([.sortedKeys, .prettyPrinted]).encode(project)
        // Only keep a readable file as the fallback, or a damaged one would replace a good one.
        if let current = try? Data(contentsOf: model), (try? Self.decode(current)) != nil {
            try current.write(to: package.appendingPathComponent(Self.previousFile), options: .atomic)
        }
        try data.write(to: model, options: .atomic)
        // A crash before this line is harmless: replay skips edits the save already contains.
        let journal = package.appendingPathComponent(Self.journalFile)
        if files.fileExists(atPath: journal.path) { try files.removeItem(at: journal) }
    }

    /// Records one edit. `project` is the state after applying it.
    public func append(_ edit: Edit, to project: Project) throws {
        try pieces(of: project.id).keep(for: project)
        let journal = packageURL(for: project.id).appendingPathComponent(Self.journalFile)
        let entry = JournalEntry(revision: project.revision, date: project.modifiedAt, edit: edit)
        var line = try Self.encoder([.sortedKeys]).encode(entry)
        line.append(UInt8(ascii: "\n"))
        if !FileManager.default.fileExists(atPath: journal.path) {
            try line.write(to: journal, options: .atomic)
            return
        }
        let handle = try FileHandle(forUpdating: journal)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        if end > 0 {
            // A torn last line from a crash must not swallow this edit.
            try handle.seek(toOffset: end - 1)
            if try handle.read(upToCount: 1) != Data([UInt8(ascii: "\n")]) {
                line.insert(UInt8(ascii: "\n"), at: 0)
            }
        }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
        try handle.synchronize()
    }

    /// Copies a project with its scan and versions, so rooms can be added to the copy too.
    public func duplicate(_ id: UUID, named name: String, now: Date = Date()) throws -> Project {
        let copy = try load(id).copy(named: name, now: now)
        let files = FileManager.default
        let target = packageURL(for: copy.id)
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        for folder in ["scan", "maps", VersionStore.folder, SitePhotoStore.folder, PieceStore.folder] {
            let source = packageURL(for: id).appendingPathComponent(folder)
            guard files.fileExists(atPath: source.path) else { continue }
            try files.copyItem(at: source, to: target.appendingPathComponent(folder))
        }
        try save(copy)  // Last: without it the copy isn't listed.
        return copy
    }

    public func scan(of id: UUID) -> ScanStore { ScanStore(package: packageURL(for: id)) }
    public func versions(of id: UUID) -> VersionStore { VersionStore(package: packageURL(for: id)) }
    public func photos(of id: UUID) -> SitePhotoStore { SitePhotoStore(package: packageURL(for: id)) }

    /// Everybody's own 3D models, to choose from.
    public var pieces: PieceStore {
        PieceStore(root: root.appendingPathComponent(PieceStore.folder, isDirectory: true))
    }
    /// Those that a project uses.
    public func pieces(of id: UUID) -> PieceStore {
        PieceStore(root: packageURL(for: id).appendingPathComponent(PieceStore.folder, isDirectory: true))
    }

    // MARK: Loading

    public func load(_ id: UUID) throws -> Project { try Self.load(package: packageURL(for: id)) }

    /// Every project, most recently modified first.
    public func list() throws -> Listing {
        var listing = Listing(projects: [], unreadable: [])
        for package in try Self.packages(in: root) {
            do {
                listing.projects.append(try Self.load(package: package))
            } catch {
                listing.unreadable.append(package)
            }
        }
        listing.projects.sort { ($0.modifiedAt, $0.id.uuidString) > ($1.modifiedAt, $1.id.uuidString) }
        return listing
    }

    private static func packages(in folder: URL) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == packageExtension }
    }

    private static func load(package: URL) throws -> Project {
        var project: Project
        do {
            project = try decode(Data(contentsOf: package.appendingPathComponent(modelFile)))
        } catch let error as StoreError {
            throw error
        } catch {
            // Edits after the older save may be gone, so the journal might not connect. That is
            // checked below: only an unbroken run of revisions is replayed.
            guard
                let data = try? Data(contentsOf: package.appendingPathComponent(previousFile)),
                let previous = try? decode(data)
            else { throw error }
            project = previous
        }
        guard let journal = try? Data(contentsOf: package.appendingPathComponent(journalFile)) else {
            return project
        }
        for line in journal.split(separator: UInt8(ascii: "\n")) {
            guard let entry = try? decoder().decode(JournalEntry.self, from: Data(line)) else { continue }
            if entry.revision <= project.revision { continue }
            guard entry.revision == project.revision + 1 else { break }
            project.apply(entry.edit, at: entry.date)
        }
        return project
    }

    static func decode(_ data: Data) throws -> Project {
        try decoder().decode(Project.self, from: Migration.upgrade(data))
    }

    // MARK: Deleting

    /// Moves a project to Recently Deleted.
    public func delete(_ id: UUID, now: Date = Date()) throws {
        let files = FileManager.default
        try files.createDirectory(at: trash, withIntermediateDirectories: true)
        let destination = Self.package(id, in: trash)
        if files.fileExists(atPath: destination.path) { try files.removeItem(at: destination) }
        let package = packageURL(for: id)
        try Data(String(now.timeIntervalSince1970).utf8)
            .write(to: package.appendingPathComponent(Self.deletionFile), options: .atomic)
        try files.moveItem(at: package, to: destination)
    }

    /// Most recently deleted first.
    public func deletedProjects() throws -> [DeletedProject] {
        try Self.packages(in: trash).compactMap { package in
            guard let project = try? Self.load(package: package), let date = Self.deletionDate(package)
            else { return nil }
            return DeletedProject(project: project, deletedAt: date)
        }.sorted { $0.deletedAt > $1.deletedAt }
    }

    public func restore(_ id: UUID) throws {
        let package = packageURL(for: id)
        try FileManager.default.moveItem(at: Self.package(id, in: trash), to: package)
        try? FileManager.default.removeItem(at: package.appendingPathComponent(Self.deletionFile))
    }

    public func deletePermanently(_ id: UUID) throws {
        try FileManager.default.removeItem(at: Self.package(id, in: trash))
    }

    /// Removes projects deleted more than 30 days ago. One without a readable date is kept.
    public func purgeExpired(now: Date = Date()) throws {
        for package in try Self.packages(in: trash) {
            if let date = Self.deletionDate(package),
                now.timeIntervalSince(date) > Self.deletedProjectLifetime
            {
                try FileManager.default.removeItem(at: package)
            }
        }
    }

    private static func deletionDate(_ package: URL) -> Date? {
        (try? String(contentsOf: package.appendingPathComponent(deletionFile), encoding: .utf8))
            .flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }

    // MARK: Coding

    private struct JournalEntry: Codable {
        let revision: Int
        let date: Date
        let edit: Edit
    }

    static func encoder(_ formatting: JSONEncoder.OutputFormatting) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = formatting
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
