import Foundation
import SDCore
import Testing

@testable import SDPersistence

private func photo(_ second: Double, note: String = "") -> SitePhoto {
    SitePhoto(
        date: Date(timeIntervalSince1970: second), floor: UUID(), room: UUID(), note: note,
        eye: [1, 1.5, 2], right: [1, 0, 0], up: [0, 1, 0],
        edges: .init(left: 0.5, right: 0.5, top: 0.7, bottom: 0.7))
}

@Test func photosAreKeptWithTheProject() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let project = Project(name: "Home")
        try store.save(project)
        let photos = store.photos(of: project.id)
        #expect(photos.list().isEmpty)
        var old = photo(1)
        let new = photo(2)
        try photos.add(old, picture: Data("old".utf8))
        try photos.add(new, picture: Data("new".utf8))
        #expect(photos.list() == [new, old])
        old.note = "Water, 40 cm from the corner"
        try photos.update(old)
        #expect(photos.list() == [new, old])

        let copy = try store.duplicate(project.id, named: "Copy")
        try photos.delete(new.id)
        #expect(photos.list() == [old])
        #expect(!FileManager.default.fileExists(atPath: photos.picture(of: new.id).path))
        let copied = store.photos(of: copy.id)
        #expect(copied.list() == [new, old])
        #expect(try Data(contentsOf: copied.picture(of: new.id)) == Data("new".utf8))
    }
}

@Test func photosWithoutAPictureAreLeftOut() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let project = Project(name: "Home")
        try store.save(project)
        let photos = store.photos(of: project.id)
        let lost = photo(1)
        try photos.add(lost, picture: Data("x".utf8))
        try FileManager.default.removeItem(at: photos.picture(of: lost.id))
        #expect(photos.list().isEmpty)
    }
}
