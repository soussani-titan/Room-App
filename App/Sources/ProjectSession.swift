import Foundation
import Observation
import SDCore
import SDDiagnostics
import SDPersistence

/// One open project. Each edit is on disk before this returns; the full file follows
/// once editing pauses.
@MainActor
@Observable
final class ProjectSession {
    private(set) var project: Project
    private(set) var saveFailed = false

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    init(project: Project, store: ProjectStore) {
        self.project = project
        self.store = store
    }

    var scan: ScanStore { store.scan(of: project.id) }

    /// Takes over a scanned home. The scan counts as finished only once the home is saved.
    func finishScan(with building: Building) {
        apply(.replaceBuilding(building.adoptingRoomDetails(from: project.building)))
        save()
        guard !saveFailed else { return }
        do {
            try scan.markFinished()
        } catch {
            Log.error(.storage, "Scan not marked as finished: \(error)")
        }
    }

    func apply(_ edit: Edit) {
        project.apply(edit, at: .now)
        do {
            try store.append(edit, to: project)
        } catch {
            Log.error(.storage, "Journal write failed: \(error)")
            save()  // The full save doesn't depend on the journal.
            return
        }
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Saves now if anything is waiting. Call when leaving the project or the app.
    func flush() {
        if pendingSave != nil { save() }
    }

    private func save() {
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try store.save(project)
            saveFailed = false
        } catch {
            saveFailed = true
            Log.error(.storage, "Save failed: \(error)")
        }
    }
}
