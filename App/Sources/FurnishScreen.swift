import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// Furnishes a room, or all of them, in a style someone picks.
struct FurnishScreen: View {
    let session: ProjectSession
    /// The one in the preview.
    @State var room: Room.ID

    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var wishes = FurnishingWishes()
    @State private var isEverywhere = false
    @State private var isNewDesign = true
    /// The ways to furnish each room, as far as they are known.
    @State private var ways: [Room.ID: [FurnishedRoom]] = [:]
    /// Which of them is chosen. The first one where there is no number.
    @State private var chosen: [Room.ID: Int] = [:]
    @State private var view = Preview.model

    private enum Preview { case model, plan }
    private struct Request: Equatable {
        let room: Room.ID
        let isEverywhere: Bool
        let wishes: FurnishingWishes
    }

    private var building: Building { session.project.building }
    private var floor: Floor? { session.floor(with: room) }
    private var current: Room? { floor?.rooms.first { $0.id == room } }
    private var rooms: [Room.ID] {
        isEverywhere ? building.floors.flatMap(\.rooms).map(\.id) : [room]
    }
    private var result: [FurnishedRoom] { rooms.compactMap(way) }
    private var isReady: Bool { result.count == rooms.count }
    private var hasLooseFurniture: Bool {
        session.project.items.contains { item in
            Furnisher.isLoose(item)
                && rooms.contains(session.floor(item.floor)?.room(at: item.position)?.id ?? UUID())
        }
    }

    private func way(_ id: Room.ID) -> FurnishedRoom? {
        guard let all = ways[id], let first = all.first else { return nil }
        let index = chosen[id] ?? 0
        return all.indices.contains(index) ? all[index] : first
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if building.floors.flatMap(\.rooms).count > 1 {
                        Picker("Room", selection: $room) { roomNames }
                        Toggle("All Rooms", isOn: $isEverywhere)
                    }
                } footer: {
                    if isEverywhere { Text("Choose a room above to look at it.") }
                }
                styles
                colors
                furniture
                notes
                Section {
                    Toggle("Save as a New Design", isOn: $isNewDesign)
                } footer: {
                    Text(
                        isNewDesign
                            ? "The furniture you have now stays in \(designName)."
                            : "This changes \(designName). Undo brings it back.")
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .navigationTitle("Furnish for Me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(!isReady || edit(result) == nil)
                }
            }
        }
        .onChange(of: wishes) {
            ways = [:]
            chosen = [:]
        }
        .task(id: Request(room: room, isEverywhere: isEverywhere, wishes: wishes)) { await furnish() }
        .sensoryFeedback(.selection, trigger: chosen)
        .sensoryFeedback(.selection, trigger: wishes.palette)
    }

    @ViewBuilder private var roomNames: some View {
        if building.floors.count > 1 {
            ForEach(building.floors) { floor in
                Section(floor.name) { ForEach(floor.rooms) { Text($0.name).tag($0.id) } }
            }
        } else {
            ForEach(building.floors.flatMap(\.rooms)) { Text($0.name).tag($0.id) }
        }
    }

    private var designName: String {
        session.project.design(session.project.activeDesign)?.name ?? ""
    }

    // MARK: Furnishing

    /// Starts with the room in the preview.
    private func furnish() async {
        // Several changes in a row are worked out once.
        try? await Task.sleep(for: .milliseconds(200))
        let (project, wishes) = (session.project, wishes)
        for id in [room] + rooms.filter({ $0 != room }) where ways[id] == nil {
            guard !Task.isCancelled else { return }
            let new = await Task.detached(priority: .userInitiated) {
                await project.furnisher(for: id, wishes)?.proposals() ?? []
            }.value
            guard !Task.isCancelled else { return }
            ways[id] = new.isEmpty ? [FurnishedRoom(id: id)] : new
        }
    }

    private func edit(_ rooms: [FurnishedRoom], asDesign name: String? = nil) -> Edit? {
        session.project.furnishing(rooms, wishes, asDesign: name)
    }

    private func save() {
        let name = session.project.unusedDesignName(String(localized: wishes.style.title))
        guard let edit = edit(result, asDesign: isNewDesign ? name : nil) else { return }
        session.apply(edit)
        if isNewDesign { session.notice = .init(text: "Saved as the design \(name).") }
        dismiss()
    }

    // MARK: Preview

    /// The home with the room in the preview furnished.
    private var preview: Project {
        var project = session.project
        if let way = way(room), let edit = edit([way]) { project.apply(edit, at: .now) }
        return project
    }

    private var header: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                if let floor, let current, let alone = floor.keeping([room]) {
                    let preview = preview
                    let items = preview.items.filter {
                        $0.floor == floor.id && floor.room(at: $0.position)?.id == room
                    }
                    // Hidden, not removed: a 3D view that is made again can take long to show anything.
                    RoomSurfacesView(
                        alone, current, items: items, surfaces: preview.surfaces, chosen: nil
                    ) { _ in }
                    .opacity(view == .model ? 1 : 0)
                    .accessibilityHidden(view != .model)
                    if view == .plan {
                        SpacePlan(alone, items, way(room)?.findings ?? [], chosen: nil).padding(.horizontal)
                    }
                }
                if let all = ways[room], all.count > 1 {
                    let index = chosen[room] ?? 0
                    Button("Another Idea", systemImage: "shuffle") {
                        chosen[room] = (index + 1) % all.count
                    }
                    .buttonStyle(.glass)
                    .accessibilityValue("\(index + 1) of \(all.count)")
                    .padding(.trailing)
                }
            }
            .frame(height: 260)
            .overlay { if way(room) == nil { ProgressView().controlSize(.large) } }
            Picker("View", selection: $view) {
                Text("3D").tag(Preview.model)
                Text("Plan").tag(Preview.plan)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
        }
        .padding(.bottom, 10)
        .background(.bar)
    }

    @ViewBuilder private var notes: some View {
        let findings = way(room)?.findings.filter { $0.severity != .hint } ?? []
        if !findings.isEmpty {
            Section {
                ForEach(findings) { finding in
                    Label {
                        Text(finding.title)
                        Text(finding.detail(units)).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: finding.severity == .problem ? "xmark.octagon" : "info.circle")
                    }
                }
            } header: {
                Text("Not Ideal")
            }
            .font(.footnote)
        }
    }

    // MARK: Wishes

    private var styles: some View {
        Section("Style") {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(RoomStyle.allCases) { style in
                        let isOn = wishes.style == style
                        Button {
                            guard !isOn else { return }
                            wishes.style = style
                            wishes.palette = style.palettes[0].id
                        } label: {
                            Text(style.title)
                                .font(.subheadline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .foregroundStyle(isOn ? Color.white : .primary)
                                .background(
                                    isOn ? Color.accentColor : Color(.secondarySystemFill), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .listRowInsets(.init(top: 10, leading: 0, bottom: 10, trailing: 0))
        }
    }

    private var colors: some View {
        Section {
            Toggle("Colors, Walls and Floor", isOn: $wishes.hasColors)
            if wishes.hasColors {
                ForEach(wishes.style.palettes) { palette in
                    let isOn = wishes.palette == palette.id
                    Button {
                        wishes.palette = palette.id
                    } label: {
                        HStack {
                            Text(palette.name)
                            Spacer()
                            HStack(spacing: -6) {
                                ForEach(Array(palette.swatches.enumerated()), id: \.offset) { _, tint in
                                    Circle().fill(Color(tint)).frame(width: 26, height: 26)
                                        .overlay { Circle().strokeBorder(.background, lineWidth: 2) }
                                }
                            }
                            .accessibilityHidden(true)
                            Image(systemName: "checkmark").fontWeight(.semibold)
                                .foregroundStyle(.tint)
                                .opacity(isOn ? 1 : 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private var furniture: some View {
        Section {
            Toggle("Add Furniture", isOn: $wishes.hasFurniture)
            if wishes.hasFurniture, hasLooseFurniture {
                Toggle("Keep the Furniture I Have", isOn: $wishes.keepsFurniture)
            }
        } footer: {
            if wishes.hasFurniture, !wishes.keepsFurniture {
                Text("Kitchens, bathrooms, built-ins, appliances and locked pieces always stay.")
            } else if wishes.hasFurniture, isReady {
                Text("Adds ^[\(result.reduce(0) { $0 + $1.added.count }) piece](inflect: true).")
            }
        }
    }
}
