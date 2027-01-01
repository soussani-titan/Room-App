import SDDiagnostics
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("developerMenu") private var showsDeveloperMenu = false
    @State private var includesScan = false
    @State private var bundle: URL?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                if showsDeveloperMenu {
                    Section("Developer") {
                        NavigationLink("Device Lab") { DeviceLabView() }
                    }
                }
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
