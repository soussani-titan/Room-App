import Foundation
import SDCore
import SDExport
import Testing

@testable import SDPersistence

private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }

/// Added, unchanged, copied, failed.
private func counts(_ summary: Backup.RestoreSummary) -> [Int] {
    [summary.added, summary.unchanged, summary.copied, summary.failed]
}

private func rename(_ name: String, _ project: inout Project, in store: ProjectStore, at seconds: Double)
    throws
{
    let edit = Edit.renameProject(name)
    project.apply(edit, at: date(seconds))
    try store.append(edit, to: project)
}

@Test func journalledEditsSurviveWithoutASave() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        var project = DemoHome.studio.makeProject(now: date(1))
        try store.save(project)
        try rename("One", &project, in: store, at: 2)
        try rename("Two", &project, in: store, at: 3)
        #expect(try store.load(project.id) == project)
        try store.save(project)
        #expect(try store.load(project.id) == project)
    }
}

/// Crash after writing project.json but before clearing the journal.
@Test func editsAlreadySavedAreNotAppliedTwice() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        var project = Project(name: "Zero", createdAt: date(1))
        try store.save(project)
        try rename("One", &project, in: store, at: 2)
        let journal = store.packageURL(for: project.id).appendingPathComponent("journal.ndjson")
        let leftover = try Data(contentsOf: journal)
        try store.save(project)
        try leftover.write(to: journal)
        #expect(try store.load(project.id) == project)
    }
}

@Test func aTornJournalLineLosesOnlyItself() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        var project = Project(name: "Zero", createdAt: date(1))
        try store.save(project)
        try rename("One", &project, in: store, at: 2)
        let journal = store.packageURL(for: project.id).appendingPathComponent("journal.ndjson")
        try (Data(contentsOf: journal) + Data("{\"revision\":2,\"da".utf8)).write(to: journal)
        #expect(try store.load(project.id) == project)
        try rename("Two", &project, in: store, at: 4)
        #expect(try store.load(project.id) == project)
    }
}

@Test func aDamagedSaveFallsBackToThePreviousOne() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        var project = Project(name: "Zero", createdAt: date(1))
        try store.save(project)
        let first = project
        project.apply(.renameProject("One"), at: date(2))
        try store.save(project)
        let model = store.packageURL(for: project.id).appendingPathComponent("project.json")
        try Data("garbage".utf8).write(to: model)
        #expect(try store.load(project.id) == first)
        // Saving over the damaged file must not make the damage the new fallback.
        try store.save(first)
        try Data("garbage".utf8).write(to: model)
        #expect(try store.load(project.id) == first)
    }
}

@Test func projectsFromVersion010StillOpen() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let id = try #require(UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF"))
        let package = store.packageURL(for: id)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        // Frozen: exactly what 0.1.0 wrote.
        let frozen = """
            {
              "createdAt" : 1798832641.5,
              "id" : "6F9619FF-8B86-D011-B42D-00C04FC964FF",
              "modifiedAt" : 1798832641.5,
              "name" : "Keep me",
              "schemaVersion" : 1
            }
            """
        try Data(frozen.utf8).write(to: package.appendingPathComponent("project.json"))
        let project = try store.load(id)
        #expect(project.name == "Keep me")
        #expect(project.building.isEmpty)
        #expect(project.schemaVersion == Project.currentSchemaVersion)
    }
}

/// Older files are today's file without the keys that came later.
@Test(arguments: [2: ["shift"], 3: [], 4: []])
func olderHomesLoad(version: Int, missing: [String]) throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let project = DemoHome.apartment.makeProject(now: date(1))
        try store.save(project)
        let file = store.packageURL(for: project.id).appendingPathComponent("project.json")
        let keys =
            missing + ["designs", "activeDesign"]
            + (version < 4 ? ["measurements", "floorBuildUp", "ceilingBuildUp", "ceilingProvenance"] : [])
        func strip(_ value: Any) -> Any {
            if let list = value as? [Any] { return list.map(strip) }
            guard let object = value as? [String: Any] else { return value }
            return object.filter { !keys.contains($0.key) }.mapValues(strip)
        }
        var json = try #require(
            strip(JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? [String: Any])
        json["schemaVersion"] = version
        let data = try JSONSerialization.data(withJSONObject: json)
        #expect(!String(decoding: data, as: UTF8.self).contains(version < 4 ? "BuildUp" : "designs"))
        try data.write(to: file)
        #expect(try store.load(project.id) == project)
    }
}

@Test func deletedProjectsCanBeRestoredUntilTheyExpire() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let project = Project(name: "Home", createdAt: date(1))
        try store.save(project)
        try store.delete(project.id, now: date(100))
        #expect(try store.list().projects.isEmpty)
        #expect(try store.deletedProjects().map(\.project) == [project])
        try store.purgeExpired(now: date(100 + 29 * 86400))
        try store.restore(project.id)
        #expect(try store.list().projects == [project])
        #expect(try store.deletedProjects().isEmpty)
        try store.delete(project.id, now: date(100))
        try store.purgeExpired(now: date(100 + 31 * 86400))
        #expect(try store.deletedProjects().isEmpty)
    }
}

@Test func backupsRestoreIntoAnEmptyAppAndNeverOverwrite() throws {
    try withTemporaryDirectory { root in
        let old = try ProjectStore(root: root.appendingPathComponent("old"))
        var edited = DemoHome.house.makeProject(now: date(1))
        try old.save(edited)
        try rename("Իմ տունը", &edited, in: old, at: 2)
        let other = Project(name: "Other", createdAt: date(3))
        try old.save(other)
        let file = root.appendingPathComponent("all.zip")
        try Backup(store: old).write(to: file)

        let new = try ProjectStore(root: root.appendingPathComponent("new"))
        let backup = Backup(store: new)
        #expect(try counts(backup.restore(from: file)) == [2, 0, 0, 0])
        #expect(try new.list().projects == [other, edited])
        #expect(try counts(backup.restore(from: file)) == [0, 2, 0, 0])

        var changed = other
        changed.apply(.renameProject("Changed here"), at: date(9))
        try new.save(changed)
        #expect(try counts(backup.restore(from: file, now: date(10))) == [0, 1, 1, 0])
        #expect(
            try Set(new.list().projects.map(\.name)) == ["Իմ տունը", "Changed here", "Other (Restored)"])
    }
}

@Test func hostileAndForeignArchivesAreHandled() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root.appendingPathComponent("store"))
        let file = root.appendingPathComponent("bad.zip")
        try Data("not a zip".utf8).write(to: file)
        #expect(throws: ZipReader.ReadError.notAnArchive) { try Backup(store: store).restore(from: file) }

        let foreign = try ZipWriter(url: file)
        try foreign.add("hello.txt", data: Data("hi".utf8))
        try foreign.finish()
        #expect(throws: Backup.BackupError.notABackup) { try Backup(store: store).restore(from: file) }

        let hostile = try ZipWriter(url: file)
        try hostile.add(
            "spacedraft-backup.json", data: Data(#"{"format":1,"createdAt":0,"projectCount":1}"#.utf8))
        try hostile.add("\(UUID().uuidString).spacedraft/../../escaped.txt", data: Data("x".utf8))
        try hostile.finish()
        #expect(try Backup(store: store).restore(from: file) == .init())
        #expect(
            try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted() == ["bad.zip", "store"])
    }
}

@Test func damagedBackupEntriesAreCountedNotImported() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root.appendingPathComponent("a"))
        try store.save(Project(name: "FINDME", createdAt: date(1)))
        let file = root.appendingPathComponent("b.zip")
        try Backup(store: store).write(to: file)
        var bytes = try Data(contentsOf: file)
        let range = try #require(bytes.range(of: Data("FINDME".utf8)))
        bytes[range.lowerBound] = UInt8(ascii: "X")
        try bytes.write(to: file)
        let empty = try ProjectStore(root: root.appendingPathComponent("c"))
        #expect(try Backup(store: empty).restore(from: file) == .init(failed: 1))
        #expect(try empty.list().projects.isEmpty)
    }
}

@Test func scannedPartsSurviveACrashAtEveryStep() throws {
    try withTemporaryDirectory { root in
        let scan = ScanStore(package: root.appendingPathComponent("home.spacedraft"))
        #expect(scan.parts().isEmpty && !scan.isUnfinished && !scan.hasWorldMap)
        let first = ScanStore.PartInfo(id: UUID(), startedAt: date(2), seconds: 40, goodTracking: 0.9)
        let second = ScanStore.PartInfo(id: UUID(), startedAt: date(1), seconds: 30, goodTracking: 1)
        try scan.saveRaw(Data("raw".utf8), for: first)
        try scan.saveRaw(Data("raw 2".utf8), for: second)
        #expect(scan.parts() == [second, first], "In scanning order")
        #expect(scan.room(first) == nil, "Crashed before processing: the raw data is there to retry")
        #expect(try scan.raw(first.id) == Data("raw".utf8))

        let room = ScannedRoom(
            id: first.id, walls: [.init(start: [0, 0], end: [3, 0], bottom: 0, top: 2.5)])
        try scan.saveRoom(room, captured: Data("captured".utf8), for: first.id)
        #expect(scan.room(first) == room)
        #expect(scan.isUnfinished)
        try scan.markFinished(.init(parts: [first.id, second.id], home: nil))
        #expect(!scan.isUnfinished)
        #expect(scan.built?.parts == [first.id, second.id])
        // Adding a room opens the scan again.
        try scan.saveRaw(Data("raw".utf8), for: first)
        #expect(scan.isUnfinished)
        scan.discard(first.id)
        #expect(scan.parts() == [second])

        // The same room again. The old scan stays until the new home is saved.
        let again = ScanStore.PartInfo(
            id: UUID(), startedAt: date(3), seconds: 20, goodTracking: 1, replaces: second.id)
        try scan.saveRaw(Data("raw".utf8), for: again)
        try scan.saveRoom(room, captured: Data(), for: again.id)
        #expect(scan.room(again)?.id == second.id)
        #expect(scan.parts() == [second, again])
        try scan.markFinished(.init(parts: [second.id, again.id], home: nil))
        #expect(scan.parts() == [again])

        try scan.saveWorldMap(Data("map".utf8))
        var floor = Floor(name: "Ground Floor")
        let design = ScanStore.DesignMap(
            floor: floor, placement: HomePlacement(frame: PlanFrame(origin: [1, 2], angle: 0.3), ground: -1))
        #expect(scan.designMap(of: floor) == nil)
        try scan.saveDesignMap(Data("map".utf8), design)
        #expect(scan.designMap(of: floor) == design)
        floor.scanFrame = PlanFrame(origin: .zero, angle: 1)
        #expect(scan.designMap(of: floor) == nil)  // The plan was turned since.
        floor.scanFrame = nil
        try scan.startOver()
        #expect(scan.designMap(of: floor) == nil)
        #expect(scan.parts().isEmpty && !scan.hasWorldMap && scan.built?.isForNewHome == true)
    }
}

@Test func copiesKeepTheirOwnScan() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        let project = Project(name: "Home", createdAt: date(1))
        try store.save(project)
        let part = ScanStore.PartInfo(id: UUID(), startedAt: date(1), seconds: 9, goodTracking: 1)
        try store.scan(of: project.id).saveRaw(Data("raw".utf8), for: part)
        try store.scan(of: project.id).saveWorldMap(Data("map".utf8))
        let copy = try store.duplicate(project.id, named: "Home Copy", now: date(2))
        store.scan(of: project.id).discard(part.id)
        #expect(try store.load(copy.id).name == "Home Copy")
        #expect(store.scan(of: copy.id).parts() == [part])
        #expect(store.scan(of: copy.id).hasWorldMap)
    }
}

@Test func versionsBringBackAnEarlierHome() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root)
        var project = DemoHome.studio.makeProject(now: date(1))
        try store.save(project)
        let versions = store.versions(of: project.id)
        #expect(versions.list().isEmpty)
        let first = try #require(
            try versions.save(project, origin: .saved, label: "Before the kitchen", now: date(2)))
        #expect(first.roomCount == 3 && abs(first.area - project.building.area) < 1e-9)

        // The app doesn't repeat itself, but the user may.
        #expect(try versions.save(project, origin: .beforeScan, now: date(3)) == nil)
        #expect(try versions.save(project, origin: .saved, now: date(3)) != nil)

        let studio = project.building
        for number in 1...13 {
            project.building.floors[0].elevation = Double(number)
            try versions.save(project, origin: .beforeScan, now: date(Double(10 + number)))
        }
        let list = versions.list()
        #expect(list.count == VersionStore.automaticLimit + 2)
        #expect(list.first?.date == date(23) && list.last == first)
        #expect(try versions.load(first.id).building == studio)
        #expect(try versions.load(list[0].id).building == project.building)

        // A copy takes them along, and deleting one leaves the others.
        let copy = try store.duplicate(project.id, named: "Copy", now: date(30))
        try versions.delete(first.id)
        #expect(versions.list().count == list.count - 1)
        #expect(store.versions(of: copy.id).list() == list)
    }
}

@Test func oneProjectTravelsAsAFile() throws {
    try withTemporaryDirectory { root in
        let store = try ProjectStore(root: root.appendingPathComponent("A"))
        let projects = DemoHome.allCases.map { $0.makeProject(now: date(1)) }
        for project in projects { try store.save(project) }
        try store.versions(of: projects[1].id).save(projects[1], origin: .saved, now: date(2))
        let file = root.appendingPathComponent("Flat.spacedraft")
        try Backup(store: store).write([projects[1].id], to: file)

        let other = try ProjectStore(root: root.appendingPathComponent("B"))
        #expect(
            try Backup(store: other).restore(from: file) == .init(added: 1, projects: [projects[1].id]))
        #expect(try other.list().projects == [projects[1]])
        #expect(other.versions(of: projects[1].id).list().count == 1)

        // Opening it where it came from finds it, or adds a copy once it has changed.
        #expect(
            try Backup(store: store).restore(from: file) == .init(unchanged: 1, projects: [projects[1].id]))
        var changed = projects[1]
        try rename("New Name", &changed, in: store, at: 3)
        let summary = try Backup(store: store).restore(from: file)
        #expect(summary.copied == 1)
        #expect(try store.load(#require(summary.projects.first)).building == projects[1].building)
    }
}
