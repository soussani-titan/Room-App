import SDCore
import SwiftUI

struct RecentlyDeletedView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingDeletion: Project?

    var body: some View {
        List {
            ForEach(model.deleted) { item in
                VStack(alignment: .leading) {
                    Text(item.project.name).font(.headline)
                    Text("Deleted \(item.deletedAt, format: .relative(presentation: .named))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .swipeActions(edge: .leading) {
                    Button("Restore", systemImage: "arrow.uturn.backward") { model.restore(item.id) }
                        .tint(.accentColor)
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash") { pendingDeletion = item.project }.tint(.red)
                }
                .contextMenu {
                    Button("Restore", systemImage: "arrow.uturn.backward") { model.restore(item.id) }
                    Button("Delete Now", systemImage: "trash", role: .destructive) {
                        pendingDeletion = item.project
                    }
                }
            }
        }
        .overlay {
            if model.deleted.isEmpty {
                ContentUnavailableView(
                    "Nothing Here", systemImage: "trash",
                    description: Text("Deleted projects stay here for 30 days."))
            }
        }
        .navigationTitle("Recently Deleted")
        .confirmationDialog(
            "Delete this project for good?", isPresented: .init(presenting: $pendingDeletion),
            titleVisibility: .visible, presenting: pendingDeletion
        ) { project in
            Button("Delete \(project.name)", role: .destructive) { model.deletePermanently(project.id) }
        } message: { _ in
            Text("This can't be undone.")
        }
    }
}
