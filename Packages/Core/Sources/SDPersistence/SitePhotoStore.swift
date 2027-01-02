import Foundation
import SDCore

/// Photos of a home, in the project package:
/// - `photos/<uuid>.jpg`: the picture
/// - `photos/<uuid>.json`: where and when it was taken. Written last; without it, the photo doesn't
///   count.
///
/// They are no part of the project itself, so undo and versions leave them alone.
public struct SitePhotoStore: Sendable, Equatable {
    static let folder = "photos"

    private let root: URL

    init(package: URL) { root = package.appendingPathComponent(Self.folder, isDirectory: true) }

    public func picture(of id: SitePhoto.ID) -> URL { root.appendingPathComponent("\(id.uuidString).jpg") }

    private func entry(_ id: SitePhoto.ID) -> URL { root.appendingPathComponent("\(id.uuidString).json") }

    /// - Parameter picture: a JPEG file with its upper side up.
    public func add(_ photo: SitePhoto, picture: Data) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        do {
            try picture.write(to: self.picture(of: photo.id), options: .atomic)
            try update(photo)
        } catch {
            try? FileManager.default.removeItem(at: self.picture(of: photo.id))
            throw error
        }
    }

    /// Changes what is known about a photo, for example its note.
    public func update(_ photo: SitePhoto) throws {
        try ProjectStore.encoder([.sortedKeys]).encode(photo).write(to: entry(photo.id), options: .atomic)
    }

    /// Newest first.
    public func list() -> [SitePhoto] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            (try? Data(contentsOf: file)).flatMap {
                try? ProjectStore.decoder().decode(SitePhoto.self, from: $0)
            }
        }
        .filter { FileManager.default.fileExists(atPath: picture(of: $0.id).path) }
        .sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    public func delete(_ id: SitePhoto.ID) throws {
        try FileManager.default.removeItem(at: entry(id))
        try? FileManager.default.removeItem(at: picture(of: id))
    }
}
