import SDCatalog
import SDCore
import SDDesign
import SDUIKit
import SwiftUI

/// All furniture, or all sockets and pipes, room by room. The place to find what is hidden.
struct ItemListView: View {
    let session: ProjectSession
    let onSelect: (PlacedItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units

    @State private var showsConnections = false

    private struct Group: Identifiable {
        let id: UUID
        let title: String
        var items: [PlacedItem]
    }

    private var groups: [Group] {
        session.project.building.floors.flatMap { floor -> [Group] in
            let own = session.project.items.filter {
                $0.floor == floor.id && $0.isConnection == showsConnections
            }
            var groups = floor.rooms.map { Group(id: $0.id, title: $0.name, items: []) }
            var others = Group(id: floor.id, title: String(localized: "Elsewhere, \(floor.name)"), items: [])
            for item in own {
                if let room = floor.room(at: item.position),
                    let index = groups.firstIndex(where: { $0.id == room.id })
                {
                    groups[index].items.append(item)
                } else {
                    others.items.append(item)
                }
            }
            return (groups + [others]).filter { !$0.items.isEmpty }
        }
    }

    var body: some View {
        NavigationStack {
            let groups = groups
            List {
                if !session.project.items.connections.isEmpty {
                    Picker("Show", selection: $showsConnections) {
                        Text("Furniture").tag(false)
                        Text("Sockets & Pipes").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                ForEach(groups) { group in
                    Section(group.title) { ForEach(group.items) { row($0) } }
                }
            }
            .overlay {
                if groups.isEmpty, !showsConnections {
                    ContentUnavailableView(
                        "No Furniture Yet", systemImage: "sofa",
                        description: Text("Add something from the catalog."))
                }
            }
            .navigationTitle("Furniture List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func row(_ item: PlacedItem) -> some View {
        HStack {
            Button {
                onSelect(item)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                    Text(
                        item.isConnection && item.connection != .floorHeating
                            ? "\(units.smallLength(item.middleHeight)) above the floor"
                            : "\(units.size(item.size))"
                    ).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(item.isHidden)
            toggle("Locked", item.isLocked ? "lock.fill" : "lock.open", item.isLocked, item) {
                $0.isLocked.toggle()
            }
            toggle("Hidden", item.isHidden ? "eye.slash.fill" : "eye", item.isHidden, item) {
                $0.isHidden.toggle()
            }
        }
        .foregroundStyle(item.isHidden ? .secondary : .primary)
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { session.delete([item]) }
        }
    }

    private func toggle(
        _ title: LocalizedStringKey, _ symbol: String, _ isOn: Bool, _ item: PlacedItem,
        _ change: @escaping (inout PlacedItem) -> Void
    ) -> some View {
        Button {
            var item = item
            change(&item)
            session.change([item])
        } label: {
            Image(systemName: symbol).foregroundStyle(isOn ? Color.accentColor : .secondary)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
