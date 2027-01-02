import SDCatalog
import SDCore
import SDDesign
import SDExport
import SDRender
import SDUIKit
import SwiftUI

/// What the walls, the floor and the ceiling of a room are covered with.
struct SurfacesScreen: View {
    let session: ProjectSession
    let floor: Floor
    @State var room: Room.ID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var draft: SurfacesDraft
    @State private var choice = SurfaceChoice.allWalls
    /// The lower part of a wall with two coverings.
    @State private var below = false
    @State private var asksToDiscard = false

    init(session: ProjectSession, floor: Floor, room: Room.ID) {
        self.session = session
        self.floor = floor
        _room = State(initialValue: room)
        _draft = State(initialValue: SurfacesDraft(session.project))
    }

    private enum Part { case walls, floor, ceiling }

    private var current: Room? { floor.rooms.first { $0.id == room } }
    private var surfaces: RoomSurfaces { draft.surfaces(of: room) }

    var body: some View {
        NavigationStack {
            List {
                if let current {
                    if floor.rooms.count > 1 {
                        Picker("Room", selection: $room) {
                            ForEach(floor.rooms) { Text($0.name).tag($0.id) }
                        }
                    }
                    if choice.isWall { walls(current) }
                    CoveringPicker(
                        covering: surfaces.covering(choice, below: below), place: place, change: cover)
                    amounts
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .top, spacing: 0) { if let current { header(current) } }
            .navigationTitle("Walls and Floors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .onChange(of: room) {
            if case .wall = choice { choice = .allWalls }
            below = false
        }
        .onChange(of: surfaces.dividedHeight(choice) == nil) { _, isWhole in if isWhole { below = false } }
        .interactiveDismissDisabled(draft.canUndo)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { if draft.canUndo { asksToDiscard = true } else { dismiss() } }
                .confirmationDialog("Discard your changes?", isPresented: $asksToDiscard) {
                    Button("Discard Changes", role: .destructive) { dismiss() }
                }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Undo", systemImage: "arrow.uturn.backward") { draft.undo() }.disabled(!draft.canUndo)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") {
                session.apply(draft.edits)
                dismiss()
            }
        }
    }

    // MARK: Picture

    private func header(_ current: Room) -> some View {
        VStack(spacing: 10) {
            if let plan = floor.keeping([current.id]) {
                RoomSurfacesView(
                    plan, current, items: session.project.items.filter { isInside($0, current) },
                    surfaces: [surfaces], chosen: framed
                ) { place in
                    switch place {
                    case .floor: choice = .floor
                    case .ceiling: choice = .ceiling
                    case .wall(let edge):
                        let side = floor.sides(of: current, .finished).first { $0.edges.contains(edge) }
                        choice = .wall(side?.edges ?? [edge])
                    }
                }
                .frame(height: 280)
            }
            Picker("Surface", selection: part) {
                Text("Walls").tag(Part.walls)
                Text("Floor").tag(Part.floor)
                if !current.type.isOutdoor { Text("Ceiling").tag(Part.ceiling) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
        }
        .padding(.bottom, 10)
        .background(.bar)
    }

    private func isInside(_ item: PlacedItem, _ room: Room) -> Bool {
        item.floor == floor.id && floor.room(at: item.position)?.id == room.id
    }

    private var part: Binding<Part> {
        Binding {
            switch choice {
            case .allWalls, .wall: .walls
            case .floor: .floor
            case .ceiling: .ceiling
            }
        } set: { part in
            switch part {
            case .walls: choice = .allWalls
            case .floor: choice = .floor
            case .ceiling: choice = .ceiling
            }
        }
    }

    private var framed: RoomSurface.Place? {
        switch choice {
        case .allWalls: nil
        case .wall(let edges): edges.first.map { .wall($0) }
        case .floor: .floor
        case .ceiling: .ceiling
        }
    }

    private var place: Coverings.Place {
        switch choice {
        case .allWalls, .wall: .wall
        case .floor: .floor
        case .ceiling: .ceiling
        }
    }

    // MARK: Walls

    @ViewBuilder private func walls(_ room: Room) -> some View {
        let height = surfaces.dividedHeight(choice)
        Section {
            if case .wall(let edges) = choice {
                Button("Change All Walls", systemImage: "square.3.layers.3d") { choice = .allWalls }
                if surfaces.hasOwnCovering(choice) {
                    Button("Same as the Other Walls", systemImage: "equal") {
                        draft.edit(room.id) { $0.set(nil, of: edges) }
                    }
                }
            }
            Toggle(
                "Two Parts",
                isOn: Binding {
                    height != nil
                } set: { isDivided in
                    draft.edit(room.id) { $0.divide(choice, at: isDivided ? 1.2 : nil) }
                    below = isDivided
                })
            if let height {
                DividerHeight(height: height, most: room.finishedHeight - 0.05) { height in
                    draft.edit(room.id) { $0.divide(choice, at: height) }
                }
                Picker("Part", selection: $below) {
                    Text("Below").tag(true)
                    Text("Above").tag(false)
                }
                .pickerStyle(.segmented)
            }
        } footer: {
            if choice == .allWalls { Text("Tap a wall in the picture to change only that one.") }
        }
    }

    /// - Parameter topic: for changes that come many times in a row.
    private func cover(_ covering: Covering?, about topic: String?) {
        draft.edit(room, about: topic.map { "\($0) \(choice) \(below)" }) {
            $0.cover(choice, with: covering, below: below)
        }
    }

    // MARK: Amounts

    private var rows: [[SDExport.Table.Cell]] {
        var project = session.project
        project.building.floors = [floor]
        for edit in draft.edits { project.apply(edit, at: .now) }
        // Sections are rooms with something on them, in the order of the floor.
        let covered = floor.rooms.filter { !project.surfaces(of: $0.id).isPlain }
        let sections = Schedules.finishes(project).sections
        guard covered.count == sections.count, let index = covered.firstIndex(where: { $0.id == room })
        else { return [] }
        return sections[index].rows
    }

    @ViewBuilder private var amounts: some View {
        let rows = rows
        if !rows.isEmpty {
            Section {
                ForEach(rows.indices, id: \.self) { index in
                    if case .text(let place) = rows[index][0], case .text(let name) = rows[index][1],
                        case .area(let area) = rows[index][4]
                    {
                        LabeledContent {
                            if case .area(let more) = rows[index][5] {
                                Text("\(units.area(area)), buy \(units.area(more))")
                            } else {
                                Text(units.area(area))
                            }
                        } label: {
                            Text(name)
                            Text(LocalizedStringKey(place))
                        }
                    }
                }
            } header: {
                Text("In This Room")
            } footer: {
                Text("Doors and windows are left out. What to buy includes the usual offcuts.")
            }
        }
    }
}

private struct DividerHeight: View {
    let height: Double
    let most: Double
    let save: (Double) -> Void
    @State private var request: LengthRequest?

    var body: some View {
        LengthRow(title: "Height", value: height, range: 0.05...max(most, 0.1), request: $request, save: save)
            .sheet(item: $request) { LengthSheet(request: $0) }
    }
}
