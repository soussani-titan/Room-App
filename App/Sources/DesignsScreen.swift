import SDCore
import SDDesign
import SDRender
import SwiftUI

/// All ways to furnish this home: choose, copy, rename, delete and compare them.
struct DesignsScreen: View {
    let session: ProjectSession
    let floor: Floor
    @Environment(\.dismiss) private var dismiss
    @State private var naming: Naming?
    @State private var name = ""

    private enum Naming {
        case copy(Design)
        case empty
        case rename(Design)

        var title: LocalizedStringKey {
            switch self {
            case .copy(let design): "Copy \(design.name)"
            case .empty: "New Design"
            case .rename: "Rename Design"
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(session.project.designs) { row($0) }
                } footer: {
                    Text(
                        "All designs share the walls of your home. When you move a wall, it moves in all of them."
                    )
                }
                Section {
                    if let design = session.project.design(session.project.activeDesign) {
                        Button("Copy \(design.name)", systemImage: "plus.square.on.square") {
                            ask(.copy(design))
                        }
                    }
                    Button("Start Empty", systemImage: "plus.square") { ask(.empty) }
                }
                if session.project.hasVariants {
                    Section {
                        NavigationLink {
                            CompareScreen(session: session, floor: floor)
                        } label: {
                            Label("Compare", systemImage: "rectangle.split.2x1")
                        }
                    }
                }
            }
            .navigationTitle("Designs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert(
                naming?.title ?? "",
                isPresented: .init(get: { naming != nil }, set: { if !$0 { naming = nil } }),
                presenting: naming
            ) { naming in
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save") { save(naming) }
            }
        }
    }

    private func ask(_ naming: Naming) {
        name = if case .rename(let design) = naming { design.name } else { session.project.nextDesignName }
        self.naming = naming
    }

    private func save(_ naming: Naming) {
        let project = session.project
        let name = Project.validatedName(name) ?? project.nextDesignName
        let edit: Edit? =
            switch naming {
            case .copy(let design): project.addingDesign(copying: design.id, named: name)
            case .empty: project.addingDesign(copying: nil, named: name)
            case .rename(let design): project.renamingDesign(design.id, to: name)
            }
        if let edit { session.apply(edit) }
    }

    private func row(_ design: Design) -> some View {
        let isShown = design.id == session.project.activeDesign
        return HStack(spacing: 12) {
            Button {
                session.show(design.id)
            } label: {
                HStack(spacing: 12) {
                    FurnishedPlan(floor, design.items)
                        .frame(width: 104, height: 78)
                        .background(.fill.quaternary, in: .rect(cornerRadius: 10))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(design.name).font(.headline)
                        Text("^[\(design.items.count) piece](inflect: true) of furniture")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if isShown {
                        Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isShown ? .isSelected : [])
            Menu("Change \(design.name)", systemImage: "ellipsis.circle") {
                Button("Rename", systemImage: "pencil") { ask(.rename(design)) }
                Button("Copy", systemImage: "plus.square.on.square") { ask(.copy(design)) }
                if let deletion = session.project.deletingDesign(design.id) {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        session.apply(deletion)
                        session.notice = .init(text: "\(design.name) was deleted. Undo brings it back.")
                    }
                }
            }
            .labelStyle(.iconOnly)
        }
    }
}

/// Chooses the design that is shown, where there is more than one.
struct DesignPicker: View {
    let session: ProjectSession

    var body: some View {
        if session.project.hasVariants {
            Picker(
                "Design",
                selection: .init(get: { session.project.activeDesign }, set: { session.show($0) })
            ) {
                ForEach(session.project.designs) { Text($0.name).tag($0.id) }
            }
        }
    }
}

extension View {
    /// Says which design is shown, and lets you choose another one from the title.
    func designTitle(_ session: ProjectSession?, onManage: @escaping () -> Void) -> some View {
        let project = session?.project
        let name = project.flatMap { $0.hasVariants ? $0.design($0.activeDesign)?.name : nil }
        return navigationTitle(project?.name ?? "")
            .navigationSubtitle(name ?? "")
            .toolbarTitleMenu {
                if let session, !session.project.building.isEmpty {
                    DesignPicker(session: session)
                    Button("Designs", systemImage: "square.on.square", action: onManage)
                }
            }
    }
}
