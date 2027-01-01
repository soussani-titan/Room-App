import SDCore
import SDPersistence
import SDUIKit
import SwiftUI

/// Saved states of a home, and how to go back to one.
struct VersionsView: View {
    let session: ProjectSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var versions: [VersionStore.Version] = []
    @State private var isNaming = false
    @State private var label = ""
    @State private var restoring: VersionStore.Version?
    @State private var failure: LocalizedStringKey?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Save This Version", systemImage: "plus") {
                        label = ""
                        isNaming = true
                    }
                } footer: {
                    Text("The app also saves a version before rooms are scanned again.")
                }
                if !versions.isEmpty {
                    Section("Saved Versions") {
                        ForEach(versions) { row($0) }
                            .onDelete { offsets in
                                for version in offsets.map({ versions[$0] }) {
                                    try? session.versions.delete(version.id)
                                }
                                reload()
                            }
                    }
                }
            }
            .navigationTitle("Versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onAppear(perform: reload)
        .alert("Save This Version", isPresented: $isNaming) {
            TextField("Name", text: $label)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if !session.saveVersion(.saved, label: Project.validatedName(label)) {
                    failure = "The version could not be saved. Free up some storage."
                }
                reload()
            }
        } message: {
            Text("A name is optional.")
        }
        .confirmationDialog(
            "Go back to this version?",
            isPresented: .init(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
            titleVisibility: .visible, presenting: restoring
        ) { version in
            Button("Go Back") {
                if session.restore(version) {
                    dismiss()
                } else {
                    failure = "This version could not be read."
                }
            }
        } message: { _ in
            Text("Your home as it is now is saved as a version first.")
        }
        .alert(
            "Something went wrong",
            isPresented: .init(get: { failure != nil }, set: { if !$0 { failure = nil } }),
            presenting: failure
        ) { _ in
            Button("OK") {}
        } message: {
            Text($0)
        }
    }

    private func reload() { versions = session.versions.list() }

    private func row(_ version: VersionStore.Version) -> some View {
        Button {
            restoring = version
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                title(version).font(.headline)
                Text(version.date, format: .dateTime.day().month().year().hour().minute())
                    .font(.subheadline)
                Text("^[\(version.roomCount) room](inflect: true), \(units.area(version.area))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityHint("Goes back to this version")
    }

    private func title(_ version: VersionStore.Version) -> Text {
        if let label = version.label { return Text(label) }
        return switch version.origin {
        case .saved: Text("Saved Version")
        case .beforeScan: Text("Before Scanning")
        case .beforeRestore: Text("Before Going Back")
        }
    }
}
