import Foundation
import SDCatalog
import SDCore
import SDExport

/// One archive with every project package, or with just some of them.
///
/// A single project is shared as the same kind of archive, named `.spacedraft`.
///
/// They restore under any bundle ID, because changing the signing method or Apple ID
/// can leave the app with an empty container.
public struct Backup: Sendable {
    public enum BackupError: Error, Equatable {
        case notABackup
        case newerFormat(Int)
    }

    public struct RestoreSummary: Sendable, Equatable {
        public var added = 0
        /// Already here with identical content.
        public var unchanged = 0
        /// Here with different content, so the backup's version came in as a copy.
        public var copied = 0
        public var failed = 0
        /// The IDs under which the archive's projects can be opened now.
        public var projects: [UUID] = []
    }

    private struct Manifest: Codable {
        var format = 1
        var createdAt: Date
        var projectCount: Int
    }

    private static let manifestName = "spacedraft-backup.json"
    private let store: ProjectStore

    public init(store: ProjectStore) { self.store = store }

    /// - Parameter ids: which projects to include. Nil for all of them.
    public func write(_ ids: Set<UUID>? = nil, to url: URL, now: Date = Date()) throws {
        let projects = try store.list().projects.filter { ids?.contains($0.id) ?? true }
        let zip = try ZipWriter(url: url)
        try zip.add(
            Self.manifestName,
            data: JSONEncoder().encode(Manifest(createdAt: now, projectCount: projects.count)))
        for project in projects {
            let package = store.packageURL(for: project.id)
            for path in try Self.files(in: package) {
                try zip.add(
                    "\(package.lastPathComponent)/\(path)",
                    data: Data(contentsOf: package.appendingPathComponent(path), options: .mappedIfSafe))
            }
        }
        if ids == nil {
            for piece in store.pieces.list() {
                try zip.add("\(PieceStore.folder)/\(piece.id.uuidString)", data: JSONEncoder().encode(piece))
            }
        }
        try zip.finish()
    }

    /// Never overwrites or deletes a project that is already here.
    public func restore(from url: URL, now: Date = Date()) throws -> RestoreSummary {
        let archive = try ZipReader(url: url)
        guard let entry = archive.entries.first(where: { $0.name == Self.manifestName }),
            let manifest = try? JSONDecoder().decode(Manifest.self, from: archive.contents(of: entry))
        else { throw BackupError.notABackup }
        guard manifest.format == 1 else { throw BackupError.newerFormat(manifest.format) }

        let staging = FileManager.default.temporaryDirectory
            .appendingPathComponent("restore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let staged = try ProjectStore(root: staging)
        var damaged: Set<String> = []
        for entry in archive.entries where entry.name != Self.manifestName {
            let parts = entry.name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2, parts[0] == PieceStore.folder {
                restorePiece(try? archive.contents(of: entry))
                continue
            }
            guard parts.count >= 2, Self.isSafe(parts) else { continue }
            do {
                let file = parts.reduce(staging) { $0.appendingPathComponent($1) }
                try FileManager.default.createDirectory(
                    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try archive.contents(of: entry).write(to: file)
            } catch {
                damaged.insert(parts[0])
            }
        }

        var summary = RestoreSummary(failed: damaged.count)
        let listing = try staged.list()
        summary.failed += listing.unreadable.filter { !damaged.contains($0.lastPathComponent) }.count
        for project in listing.projects {
            let source = staged.packageURL(for: project.id)
            if damaged.contains(source.lastPathComponent) { continue }
            do {
                let destination = store.packageURL(for: project.id)
                if !FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.moveItem(at: source, to: destination)
                    summary.added += 1
                    summary.projects.append(project.id)
                } else if (try? store.load(project.id)) == project {
                    summary.unchanged += 1
                    summary.projects.append(project.id)
                } else {
                    let copy = project.copy(named: "\(project.name) (Restored)", now: now)
                    let target = store.packageURL(for: copy.id)
                    try FileManager.default.moveItem(at: source, to: target)
                    try store.save(copy)
                    summary.copied += 1
                    summary.projects.append(copy.id)
                }
            } catch {
                summary.failed += 1
            }
        }
        return summary
    }

    private func restorePiece(_ data: Data?) {
        guard let data, let piece = try? JSONDecoder().decode(OwnPiece.self, from: data),
            !store.pieces.contains(piece.id)
        else { return }
        try? store.pieces.add(piece)
    }

    /// Package folder first, then plain names only, so an archive can't write elsewhere.
    private static func isSafe(_ parts: [String]) -> Bool {
        guard parts[0].hasSuffix(".\(ProjectStore.packageExtension)"),
            UUID(uuidString: String(parts[0].dropLast(ProjectStore.packageExtension.count + 1))) != nil
        else { return false }
        return parts.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") }
    }

    private static func files(in package: URL) throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: package.path).filter { path in
            var isDirectory: ObjCBool = false
            let full = package.appendingPathComponent(path).path
            return FileManager.default.fileExists(atPath: full, isDirectory: &isDirectory)
                && !isDirectory.boolValue
        }.sorted()
    }
}
