import Foundation
import SDCore
import Testing

@testable import SDPersistence

func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try body(url)
}

@Test func projectsSurviveAReload() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let older = Project(name: "Older", createdAt: Date(timeIntervalSince1970: 1))
        let newer = Project(name: "Newer", createdAt: Date(timeIntervalSince1970: 2))
        try store.save(older)
        try store.save(newer)
        let reopened = try ProjectStore(root: root)
        #expect(try reopened.list().projects == [newer, older])
        #expect(try reopened.load(older.id) == older)
        try reopened.delete(newer.id)
        #expect(try reopened.list().projects == [older])
    }
}

@Test func damagedProjectsAreReportedAndKept() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        try store.save(Project(name: "Good"))
        let bad = store.packageURL(for: UUID())
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: bad.appendingPathComponent("project.json"))
        let listing = try store.list()
        #expect(listing.projects.map(\.name) == ["Good"])
        #expect(listing.unreadable.count == 1)
        #expect(FileManager.default.fileExists(atPath: bad.path))
    }
}

@Test func newerSchemasAreRefused() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        var project = Project(name: "Future")
        project.schemaVersion = 99
        try store.save(project)
        #expect(
            throws: ProjectStore.StoreError.newerSchema(found: 99, supported: Project.currentSchemaVersion)
        ) {
            try store.load(project.id)
        }
    }
}

@Test func logsKeepOnlyRecentSessionsAndOneLinePerEntry() throws {
    try withTemporaryDirectory { root in
        for second in 1...4 {
            let log = try LogStore(
                directory: root, sessionsToKeep: 2, now: Date(timeIntervalSince1970: Double(second)))
            log.append("session \(second)\nsecond line")
        }
        let log = try LogStore(
            directory: root, sessionsToKeep: 2, now: Date(timeIntervalSince1970: 4))
        log.append("reopened")
        let files = try log.sessionFiles()
        #expect(files.count == 2)
        #expect(
            try String(contentsOf: #require(files.last), encoding: .utf8)
                == "session 4\\nsecond line\nreopened\n")
    }
}
