import Foundation
import SDCore

/// Reads and writes project packages in one folder.
///
/// Each project is a `<uuid>.spacedraft` directory containing `project.json`.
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

    public static let packageExtension = "spacedraft"
    private static let modelFile = "project.json"

    public let root: URL

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    public func packageURL(for id: UUID) -> URL {
        root.appendingPathComponent("\(id.uuidString).\(Self.packageExtension)", isDirectory: true)
    }

    public func save(_ project: Project) throws {
        let package = packageURL(for: project.id)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        try Self.encoder().encode(project)
            .write(to: package.appendingPathComponent(Self.modelFile), options: .atomic)
    }

    public func load(_ id: UUID) throws -> Project {
        try load(package: packageURL(for: id))
    }

    /// Every project, most recently modified first.
    public func list() throws -> Listing {
        let packages = try FileManager.default
            .contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == Self.packageExtension }
        var listing = Listing(projects: [], unreadable: [])
        for package in packages {
            do {
                listing.projects.append(try load(package: package))
            } catch {
                listing.unreadable.append(package)
            }
        }
        listing.projects.sort { ($0.modifiedAt, $0.id.uuidString) > ($1.modifiedAt, $1.id.uuidString) }
        return listing
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: packageURL(for: id))
    }

    private func load(package: URL) throws -> Project {
        let data = try Data(contentsOf: package.appendingPathComponent(Self.modelFile))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let version = try decoder.decode(SchemaProbe.self, from: data).schemaVersion
        guard version <= Project.currentSchemaVersion else {
            throw StoreError.newerSchema(found: version, supported: Project.currentSchemaVersion)
        }
        return try decoder.decode(Project.self, from: data)
    }

    private struct SchemaProbe: Decodable { let schemaVersion: Int }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return encoder
    }
}
