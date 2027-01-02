import Foundation
import SDCatalog
import SDCore
import Testing

@testable import SDPersistence

private func makePiece(_ name: String) -> OwnPiece {
    OwnPiece(
        name: name, category: .decor, size: [1, 1, 1],
        parts: [
            .init(
                slot: .body, finish: Finish(.wood, 0x8b5a2b), points: [[0, 0, 0], [1, 0, 0], [0, 1, 1]],
                triangles: [0, 1, 2])
        ], date: Date(timeIntervalSince1970: 1000))
}

@Test func ownPiecesTravelWithTheirProject() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root.appendingPathComponent("a"))
        let (used, unused) = (makePiece("Used"), makePiece("Unused"))
        try store.pieces.add(used)
        try store.pieces.add(unused)
        #expect(Set(store.pieces.list().map(\.name)) == ["Used", "Unused"])
        Catalog.register([used, unused])
        defer { for piece in [used, unused] { Catalog.forget(piece.id) } }

        var project = Project(name: "Home")
        try store.save(project)
        #expect(store.pieces(of: project.id).list().isEmpty)
        let item = PlacedItem(
            catalogID: used.catalogID, floor: UUID(), position: [0, 0], size: used.size)
        let edit = Edit.changeItems([item], removed: [])
        project.apply(edit, at: Date())
        try store.append(edit, to: project)
        #expect(store.pieces(of: project.id).list() == [used])
        // Gone from the choice, but the home keeps it.
        try store.pieces.delete(used.id)
        #expect(store.pieces(of: project.id).list() == [used])
        let copy = try store.duplicate(project.id, named: "Copy")
        #expect(store.pieces(of: copy.id).list() == [used])

        let file = root.appendingPathComponent("all.zip")
        try Backup(store: store).write(to: file)
        let new = try ProjectStore(root: root.appendingPathComponent("b"))
        _ = try Backup(store: new).restore(from: file)
        #expect(new.pieces(of: project.id).list() == [used])
        #expect(new.pieces.list() == [unused])
        #expect(try new.list().projects.count == 2)
    }
}
