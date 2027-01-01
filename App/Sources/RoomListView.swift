import SDCore
import SDDesign
import SDScan
import SDUIKit
import SwiftUI

/// All floors and rooms.
struct RoomListView: View {
    let session: ProjectSession
    /// Nil when rooms can't be scanned again.
    let onRescan: ((Room) -> Void)?
    /// Called with a floor that was just added, or that now stands in for a deleted one.
    let onShowFloor: (Floor.ID?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var renaming: Target?
    @State private var name = ""
    @State private var request: LengthRequest?
    @State private var adding: Place?
    @State private var deleting: Floor?

    private enum Target {
        case room(Room)
        case floor(Floor)
    }

    private enum Place { case above, below }

    private var building: Building { session.project.building }

    var body: some View {
        NavigationStack {
            List {
                ForEach(building.floors.reversed()) { floor in
                    Section {
                        ForEach(floor.rooms) { room in row(room, in: floor) }
                        if floor.rooms.isEmpty {
                            Text("No rooms yet. Draw them on the plan.").foregroundStyle(.secondary)
                        }
                    } header: {
                        header(floor)
                    }
                }
                Section {
                    LabeledContent("Total", value: units.area(building.area))
                    if building.outdoorArea > 0 {
                        LabeledContent("Outdoors", value: units.area(building.outdoorArea))
                    }
                } footer: {
                    Text("Areas are estimates. Measure on site before ordering.")
                }
                Section {
                    Button("Add Floor Above", systemImage: "square.stack.3d.up") { adding = .above }
                    Button("Add Floor Below", systemImage: "square.stack.3d.down.right") { adding = .below }
                }
            }
            .navigationTitle("Rooms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .sheet(item: $request) { LengthSheet(request: $0) }
        .alert(
            isRenamingFloor ? "Rename Floor" : "Rename Room",
            isPresented: .init(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            presenting: renaming
        ) { target in
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { rename(target) }
        }
        .confirmationDialog(
            "Start With", isPresented: .init(get: { adding != nil }, set: { if !$0 { adding = nil } }),
            titleVisibility: .visible, presenting: adding
        ) { place in
            Button("The Same Outer Walls") { add(place, copiesWalls: true) }
            Button("An Empty Floor") { add(place, copiesWalls: false) }
        }
        .confirmationDialog(
            "Delete this floor?",
            isPresented: .init(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting
        ) { floor in
            Button("Delete \(floor.name)", role: .destructive) {
                session.editHome { $0.deleteFloor(floor.id) }
                onShowFloor(building.floors.first?.id)
            }
        } message: { _ in
            Text("All its rooms are deleted too. Undo brings them back.")
        }
    }

    // MARK: Floors

    private func header(_ floor: Floor) -> some View {
        HStack {
            Text(floor.name)
            Spacer()
            Menu("Floor Options", systemImage: "ellipsis.circle") {
                Button("Rename", systemImage: "pencil") {
                    name = floor.name
                    renaming = .floor(floor)
                }
                if let below = building.floor(below: floor.id) {
                    let height = floor.elevation - below.elevation
                    Button(
                        "Height Above \(below.name): \(units.length(height))",
                        systemImage: "arrow.up.and.down"
                    ) {
                        request = .init(
                            title: "Height Above Floor Below",
                            message: "From floor to floor: the ceiling height below, plus the slab.",
                            current: height
                        ) { value in
                            session.editHome { $0.setHeight(of: floor.id, aboveFloorBelow: value) }
                        }
                    }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = floor }
            }
            .labelStyle(.iconOnly)
            .textCase(nil)
            .font(.body)
        }
    }

    private func add(_ place: Place, copiesWalls: Bool) {
        var new: Floor.ID?
        session.editHome {
            new = $0.addFloor(
                above: place == .above, copiesWalls: copiesWalls, roomName: String(localized: "New Room"))
        }
        onShowFloor(new)
        dismiss()
    }

    // MARK: Rooms

    private var isRenamingFloor: Bool { if case .floor = renaming { true } else { false } }

    private func rename(_ target: Target) {
        guard let name = Project.validatedName(name) else { return }
        switch target {
        case .room(let room): session.apply(.renameRoom(room.id, name))
        case .floor(let floor):
            session.editHome { home in
                guard let index = home.floors.firstIndex(where: { $0.id == floor.id }) else { return }
                home.floors[index].name = name
            }
        }
    }

    private func row(_ room: Room, in floor: Floor) -> some View {
        Menu {
            Button("Rename", systemImage: "pencil") {
                name = room.name
                renaming = .room(room)
            }
            Picker(
                "Room Type",
                selection: .init(get: { room.type }, set: { session.apply(.setRoomType(room.id, $0)) })
            ) {
                ForEach(RoomType.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.menu)
            if let onRescan {
                Button("Scan Again", systemImage: "camera.metering.matrix") { onRescan(room) }
            }
        } label: {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(room.name)
                        if let quality = session.scanQuality[room.id], let problem = quality.problem {
                            Text(problem).font(.caption)
                                .foregroundStyle(quality.grade == .poor ? .orange : .secondary)
                        }
                    }
                } icon: {
                    Image(systemName: room.type.symbol)
                }
                Spacer()
                Text(units.area(floor.area(of: room))).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityHint("Rename or change the room type")
    }
}

extension ScanQuality {
    var title: String {
        switch grade {
        case .good: String(localized: "Good")
        case .fair: String(localized: "Fair")
        case .poor: String(localized: "Poor")
        }
    }

    /// Why a new scan could be better. Nil for a good scan.
    var problem: LocalizedStringKey? {
        switch weaknesses.first {
        case .lostTracking: "The phone lost its position while scanning this room."
        case .unsureWalls: "Some walls of this room weren't seen clearly."
        case .missingWalls: "Parts of this room's outline are missing."
        case nil: nil
        }
    }
}
