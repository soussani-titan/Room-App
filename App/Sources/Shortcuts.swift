import AppIntents
import Observation
import SDCore

/// What Siri, the Shortcuts app or the Action button asked for, until a screen does it.
@MainActor
@Observable
final class ShortcutRequests {
    enum Request { case lastProject, newScan }

    static let shared = ShortcutRequests()

    private(set) var request: Request?
    /// Starts to scan as soon as it is open.
    var projectToScan: Project.ID?
    /// Nothing may take the screen away from a scan.
    var isScanning = false

    fileprivate func ask(for request: Request) { if !isScanning { self.request = request } }

    func take() -> Request? {
        defer { request = nil }
        return request
    }
}

struct OpenLastProject: AppIntent {
    static let title: LocalizedStringResource = "Open Last Project"
    static let description = IntentDescription("Opens the home you worked on last.")
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        ShortcutRequests.shared.ask(for: .lastProject)
        return .result()
    }
}

struct StartNewScan: AppIntent {
    static let title: LocalizedStringResource = "Start New Scan"
    static let description = IntentDescription("Makes a new project and starts to scan.")
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        ShortcutRequests.shared.ask(for: .newScan)
        return .result()
    }
}

struct SpaceDraftShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenLastProject(),
            phrases: ["Open my last project in \(.applicationName)", "Open my home in \(.applicationName)"],
            shortTitle: "Last Project", systemImageName: "house")
        AppShortcut(
            intent: StartNewScan(),
            phrases: ["Start a new scan in \(.applicationName)", "Scan my home with \(.applicationName)"],
            shortTitle: "New Scan", systemImageName: "camera.metering.matrix")
    }
}
