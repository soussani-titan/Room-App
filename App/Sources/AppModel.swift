import Foundation
import Observation
import SDCapture
import SDCore
import SDDiagnostics
import SDPersistence

/// Owns the stores and the state shared between screens.
@MainActor
@Observable
final class AppModel {
    private(set) var projects: [Project] = []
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
        reload()
    }

    func reload() {
        guard let store else { return }
        do {
            let listing = try store.list()
            projects = listing.projects
            unreadableCount = listing.unreadable.count
        } catch {
            report(error, "Your projects could not be loaded.")
        }
    }

    func createProject(named rawName: String) {
        guard let store, let name = Project.validatedName(rawName) else { return }
        do {
            try store.save(Project(name: name))
            reload()
        } catch {
            report(error, "The project could not be saved.")
        }
    }

    func delete(_ project: Project) {
        do {
            try store?.delete(project.id)
            reload()
        } catch {
            report(error, "The project could not be deleted.")
        }
    }

    private func report(_ error: any Error, _ message: String) {
        errorMessage = message
        Log.error(.storage, "\(message) \(error)")
    }
}
