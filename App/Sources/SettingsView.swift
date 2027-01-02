import SDCore
import SDDiagnostics
import SDParametric
import SDPersistence
import SDUIKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("developerMenu") private var showsDeveloperMenu = false
    @AppStorage("showsReadings") private var showsReadings = false
    @AppStorage("splitsAtDoorways") private var splitsAtDoorways = true
    @AppStorage("eyeHeight") private var eyeHeight = 1.65
    @AppStorage(UnitSystem.storageKey) private var units = UnitSystem.systemDefault
    @State private var includesScan = false
    @State private var bundle: URL?
    @State private var failure: String?
    @State private var backup: URL?
    @State private var isWorking = false
    @State private var choosesBackup = false
    @State private var restored: Backup.RestoreSummary?

    var body: some View {
        NavigationStack {
            Form {
                if showsDeveloperMenu {
                    Section("Developer") {
                        NavigationLink("Device Lab") { DeviceLabView() }
                        Toggle("Show Speed and Memory", isOn: $showsReadings)
                            .onChange(of: showsReadings) { ReadingsPanel.show(showsReadings) }
                    }
                }
                Section("Measurements") {
                    Picker("Units", selection: $units) {
                        Text("Metres").tag(UnitSystem.metric)
                        Text("Feet and Inches").tag(UnitSystem.imperial)
                    }
                }
                Section {
                    Toggle("Start a New Room at Doorways", isOn: $splitsAtDoorways)
                } header: {
                    Text("Scanning")
                } footer: {
                    Text("When this is off, tap Next Room each time you enter another room.")
                }
                Section("Walking Through") {
                    Stepper(
                        "Eye Height: \(units.length(eyeHeight))", value: $eyeHeight, in: Walker.eyeHeights,
                        step: 0.05)
                }
                projects
                diagnostics
                about
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var projects: some View {
        Section {
            if let backup {
                ShareLink("Save Backup", item: backup)
            } else {
                Button("Back Up All Projects") {
                    isWorking = true
                    Task {
                        backup = await model.makeBackup()
                        isWorking = false
                    }
                }
            }
            Button("Restore From Backup") { choosesBackup = true }
            NavigationLink("Recently Deleted") { RecentlyDeletedView() }
        } header: {
            Text("Projects")
        } footer: {
            Text(
                "Keep backups outside the app, for example in Files. Restoring never replaces a project you have."
            )
        }
        .disabled(isWorking)
        .fileImporter(isPresented: $choosesBackup, allowedContentTypes: [.data]) { result in
            guard case .success(let url) = result else { return }
            isWorking = true
            Task {
                restored = await model.restoreBackup(from: url)
                isWorking = false
            }
        }
        .alert("Backup Restored", isPresented: .init(presenting: $restored), presenting: restored) { _ in
            Button("OK") {}
        } message: {
            Text("Added \($0.added + $0.copied), already here \($0.unchanged), unreadable \($0.failed).")
        }
    }

    private var diagnostics: some View {
        Section {
            if !model.lab.scanFiles().isEmpty {
                Toggle("Include my lab scan", isOn: $includesScan)
                    .onChange(of: includesScan) { bundle = nil }
            }
            if let bundle {
                ShareLink("Share Diagnostics", item: bundle)
            } else {
                Button("Prepare Diagnostics") { prepare() }
            }
            if let failure { Text(failure).foregroundStyle(.red) }
        } header: {
            Text("Diagnostics")
        } footer: {
            Text(
                includesScan
                    ? "The file will contain the layout of your home. Don't post it publicly."
                    : "Contains logs, test results and device details. No room data or project names.")
        }
    }

    private var about: some View {
        Section("About") {
            LabeledContent("Version", value: DeviceEnvironment.appVersion)
                .contentShape(.rect)
                .onTapGesture(count: 3) { showsDeveloperMenu = true }
                .accessibilityIdentifier("version")
                .accessibilityAction(named: "Show Developer Menu") { showsDeveloperMenu = true }
            LabeledContent("Build", value: String(DeviceEnvironment.commit.prefix(7)))
        }
    }

    private func prepare() {
        failure = nil
        do {
            bundle = try DiagnosticsBundle.make(
                environment: DeviceEnvironment.current(), labReport: model.lab.report,
                extraFiles: includesScan ? model.lab.scanFiles() : [])
        } catch {
            failure = "The file could not be created."
            Log.error(.app, "Diagnostics failed: \(error)")
        }
    }
}
