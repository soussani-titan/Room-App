import Foundation
import Observation
import SDCapture
import SDCatalog
import SDCore
import SDDesign
import SDDiagnostics
import SDPersistence

/// Owns the stores and the state shared between screens.
@MainActor
@Observable
final class AppModel {
    private(set) var projects: [Project] = []
    private(set) var deleted: [ProjectStore.DeletedProject] = []
    private(set) var unreadableCount = 0
    var errorMessage: String?

    let lab = LabStore()
    private let store: ProjectStore?

    init() {
        let folder = URL.documentsDirectory.appending(path: "Projects", directoryHint: .isDirectory)
        if ProcessInfo.processInfo.arguments.contains("--reset-for-ui-tests") {
            try? FileManager.default.removeItem(at: folder)
        }
        do {
            store = try ProjectStore(root: folder)
        } catch {
            store = nil
            errorMessage = "Your projects folder could not be opened."
            Log.error(.storage, "Cannot open project folder: \(error)")
        }
        Log.info(.app, "Launched \(DeviceEnvironment.appVersion) \(DeviceEnvironment.commit)")
        perform("Old deleted projects could not be cleared.") { try $0.purgeExpired() }
        if let store { Task.detached { Catalog.register(store.pieces.list()) } }
    }

    // MARK: Own 3D models

    func addPiece(_ piece: OwnPiece) -> Bool {
        guard let store else { return false }
        do {
            try store.pieces.add(piece)
            Catalog.register([piece])
            Log.info(.storage, "3D model added")
            return true
        } catch {
            report(error, "The 3D model could not be saved.")
            return false
        }
    }

    /// Homes that have it keep it.
    func deletePiece(_ id: OwnPiece.ID) -> Bool {
        guard let store else { return false }
        do {
            try store.pieces.delete(id)
            return true
        } catch {
            report(error, "The 3D model could not be deleted.")
            return false
        }
    }

    /// Those to choose from, newest first.
    func ownPieces() -> [OwnPiece] { store?.pieces.list() ?? [] }

    /// Runs a storage change, then reloads. Returns false and tells the user if it fails.
    @discardableResult
    private func perform(_ failure: String, _ action: (ProjectStore) throws -> Void) -> Bool {
        guard let store else { return false }
        var succeeded = true
        do {
            try action(store)
        } catch {
            succeeded = false
            report(error, failure)
        }
        reload()
        return succeeded
    }

    func reload() {
        guard let store else { return }
        do {
            let listing = try store.list()
            projects = listing.projects
            unreadableCount = listing.unreadable.count
            deleted = try store.deletedProjects()
        } catch {
            report(error, "Your projects could not be loaded.")
        }
    }

    /// Returns the new project's id, or nil when the name is empty or saving failed.
    @discardableResult
    func createProject(named rawName: String) -> Project.ID? {
        guard let name = Project.validatedName(rawName) else { return nil }
        return add(Project(name: name))
    }

    @discardableResult
    func open(_ demo: DemoHome) -> Project.ID? { add(demo.makeFurnishedProject()) }

    private func add(_ project: Project) -> Project.ID? {
        perform("The project could not be saved.") { try $0.save(project) } ? project.id : nil
    }

    func duplicate(_ project: Project) {
        perform("The project could not be duplicated.") {
            _ = try $0.duplicate(project.id, named: "\(project.name) Copy")
        }
    }

    func rename(_ project: Project, to rawName: String) {
        guard let name = Project.validatedName(rawName), name != project.name else { return }
        perform("The project could not be renamed.") {
            var current = try $0.load(project.id)
            let edit = Edit.renameProject(name)
            current.apply(edit, at: .now)
            try $0.append(edit, to: current)
        }
    }

    func delete(_ project: Project) {
        perform("The project could not be deleted.") { try $0.delete(project.id) }
    }

    func restore(_ id: Project.ID) {
        perform("The project could not be restored.") { try $0.restore(id) }
    }

    func deletePermanently(_ id: Project.ID) {
        perform("The project could not be deleted.") { try $0.deletePermanently(id) }
    }

    func session(for id: Project.ID) -> ProjectSession? {
        guard let store else { return nil }
        // The home may come from another phone.
        Catalog.register(store.pieces(of: id).list())
        do {
            return ProjectSession(
                project: try Log.measure(.storage, "Opening a project") { try store.load(id) }, store: store)
        } catch {
            report(error, "The project could not be opened.")
            return nil
        }
    }

    // MARK: Backup

    /// Whether the library suggests a backup.
    var wantsBackup: Bool { reminder.isDue(projects) }

    private var reminder = BackupReminder(
        lastBackup: UserDefaults.standard.object(forKey: "lastBackup") as? Date,
        lastDismissed: UserDefaults.standard.object(forKey: "backupDismissed") as? Date)

    func dismissBackup() {
        reminder.lastDismissed = .now
        UserDefaults.standard.set(Date.now, forKey: "backupDismissed")
    }

    func makeBackup() async -> URL? {
        guard let store else { return nil }
        let date = Date.now.formatted(.iso8601.year().month().day())
        let url = URL.temporaryDirectory.appending(path: "SpaceDraft Backup \(date).zip")
        do {
            try await Self.write(Backup(store: store), to: url)
            Log.info(.storage, "Backup created")
            reminder.lastBackup = .now
            UserDefaults.standard.set(Date.now, forKey: "lastBackup")
            return url
        } catch {
            report(error, "The backup could not be created.")
            return nil
        }
    }

    /// One project as a file that can be sent to another phone.
    func exportFile(of project: Project) async -> URL? {
        guard let store else { return nil }
        let name = project.name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(
            separator: "-")
        let url = URL.temporaryDirectory.appending(path: "\(name).\(ProjectStore.packageExtension)")
        do {
            try await Self.write(Backup(store: store), only: [project.id], to: url)
            return url
        } catch {
            report(error, "The project file could not be created.")
            return nil
        }
    }

    /// Opens a project file, a backup, or a project's folder in Files.
    /// - Returns: the project to show, when there is exactly one.
    func open(_ url: URL) async -> Project.ID? {
        if let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
            projects.contains(where: { $0.id == id })
        {
            return id
        }
        let summary = await restoreBackup(from: url)
        // iOS leaves a copy of files that come from other apps.
        let inbox = URL.documentsDirectory.appending(path: "Inbox").standardizedFileURL.path
        if url.standardizedFileURL.path.hasPrefix(inbox + "/") {
            try? FileManager.default.removeItem(at: url)
        }
        return summary?.projects.count == 1 ? summary?.projects.first : nil
    }

    func restoreBackup(from url: URL) async -> Backup.RestoreSummary? {
        guard let store else { return nil }
        defer { reload() }
        do {
            let summary = try await Self.restore(Backup(store: store), from: url)
            Log.info(.storage, "Backup restored: \(summary)")
            return summary
        } catch Backup.BackupError.notABackup {
            errorMessage = "That file isn't a SpaceDraft project or backup."
        } catch Backup.BackupError.newerFormat {
            errorMessage = "That file was made by a newer version of SpaceDraft."
        } catch {
            report(error, "The file could not be read.")
        }
        return nil
    }

    @concurrent private static func write(_ backup: Backup, only ids: Set<UUID>? = nil, to url: URL)
        async throws
    {
        try backup.write(ids, to: url)
    }

    @concurrent private static func restore(
        _ backup: Backup, from url: URL
    ) async throws -> Backup.RestoreSummary {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        return try backup.restore(from: url)
    }

    private func report(_ error: any Error, _ message: String) {
        errorMessage = message
        Log.error(.storage, "\(message) \(error)")
    }
}
