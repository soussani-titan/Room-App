import SDCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @State private var isNaming = false
    @State private var newName = ""
    @State private var showsSettings = false
    @State private var pendingDeletion: Project?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Group {
                if model.projects.isEmpty {
                    empty
                } else {
                    list
                }
            }
            .navigationTitle("Projects")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Project", systemImage: "plus") { startNaming() }
                }
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .alert("New Project", isPresented: $isNaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { model.createProject(named: newName) }
        }
        .alert(
            "Something went wrong", isPresented: .init(presenting: $model.errorMessage),
            actions: { Button("OK") {} }, message: { Text(model.errorMessage ?? "") }
        )
        .confirmationDialog(
            "Delete this project?", isPresented: .init(presenting: $pendingDeletion),
            titleVisibility: .visible, presenting: pendingDeletion
        ) { project in
            Button("Delete \(project.name)", role: .destructive) { model.delete(project) }
        } message: { _ in
            Text("This can't be undone.")
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No Projects Yet", systemImage: "square.split.bottomrightquarter")
        } description: {
            Text("Create a project for your home. Room scanning arrives in version 0.2.")
        } actions: {
            Button("New Project") { startNaming() }
                .buttonStyle(.borderedProminent)
        }
    }

    private var list: some View {
        List {
            ForEach(model.projects) { project in
                VStack(alignment: .leading) {
                    Text(project.name).font(.headline)
                    Text(project.modifiedAt, format: .dateTime.day().month().year())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .swipeActions {
                    Button("Delete", systemImage: "trash") { pendingDeletion = project }
                        .tint(.red)
                }
            }
            if model.unreadableCount > 0 {
                Label(
                    "^[\(model.unreadableCount) project](inflect: true) could not be read. The files were kept.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func startNaming() {
        newName = ""
        isNaming = true
    }
}

extension Binding where Value == Bool {
    /// True while the optional has a value. Setting it to false clears the optional.
    init<Wrapped: Sendable>(presenting optional: Binding<Wrapped?>) {
        self.init(
            get: { optional.wrappedValue != nil },
            set: { if !$0 { optional.wrappedValue = nil } })
    }
}
