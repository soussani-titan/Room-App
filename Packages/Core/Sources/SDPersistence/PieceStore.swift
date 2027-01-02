import Foundation
import SDCatalog
import SDCore

/// A folder with somebody's own 3D models, one `<uuid>.json` for each.
///
/// There is one for the whole app, to choose from. Each project package has another with the pieces it
/// uses, so that it still shows them on another phone.
public struct PieceStore: Sendable {
    static let folder = "pieces"

    private let root: URL

    init(root: URL) { self.root = root }

    private func file(_ id: OwnPiece.ID) -> URL { root.appendingPathComponent("\(id.uuidString).json") }

    public func add(_ piece: OwnPiece) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try ProjectStore.encoder([.sortedKeys]).encode(piece).write(to: file(piece.id), options: .atomic)
    }

    func contains(_ id: OwnPiece.ID) -> Bool { FileManager.default.fileExists(atPath: file(id).path) }

    /// Newest first. Damaged ones are left out.
    public func list() -> [OwnPiece] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            (try? Data(contentsOf: file)).flatMap {
                try? ProjectStore.decoder().decode(OwnPiece.self, from: $0)
            }
        }.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    public func delete(_ id: OwnPiece.ID) throws { try FileManager.default.removeItem(at: file(id)) }

    /// Keeps the pieces that a project uses.
    func keep(for project: Project) throws {
        let used = Set(
            ([project.items] + project.designs.map(\.items)).joined().compactMap {
                OwnPiece.id($0.catalogID)
            })
        for id in used where !contains(id) {
            if let piece = Catalog.ownPiece(id) { try add(piece) }
        }
    }
}
