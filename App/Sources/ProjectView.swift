import SDCore
import SDRender
import SDUIKit
import SwiftUI

struct ProjectView: View {
    let id: Project.ID
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: ProjectSession?
    @State private var visibleFloor: Floor.ID?
    @State private var showsRooms = false

    var body: some View {
        Group {
            if let session {
                if session.project.building.isEmpty {
                    ContentUnavailableView(
                        "Nothing Here Yet", systemImage: "square.dashed",
                        description: Text("Room scanning arrives in the next version."))
                } else {
                    home(session)
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(session?.project.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard session == nil else { return }
            session = model.session(for: id)
            visibleFloor = session?.project.building.floors.first?.id
        }
        .onChange(of: scenePhase) { if scenePhase != .active { session?.flush() } }
        .onDisappear { session?.flush() }
    }

    private func home(_ session: ProjectSession) -> some View {
        let floors = session.project.building.floors
        return DollhouseView(building: session.project.building, visibleFloor: visibleFloor)
            .ignoresSafeArea()
            .safeAreaInset(edge: .bottom) {
                VStack {
                    if session.saveFailed {
                        Label(
                            "Changes aren't being saved. Free up some storage.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.footnote)
                        .padding(10)
                        .background(.regularMaterial, in: .capsule)
                    }
                    if floors.count > 1 {
                        Picker("Floor", selection: $visibleFloor) {
                            ForEach(floors) { Text($0.name).tag(Floor.ID?.some($0.id)) }
                            Text("All").tag(Floor.ID?.none)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                    }
                }
                .padding(.bottom, 8)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Rooms", systemImage: "list.bullet") { showsRooms = true }
                }
            }
            .sheet(isPresented: $showsRooms) {
                RoomListView(session: session).presentationDetents([.medium, .large])
            }
    }
}

struct RoomListView: View {
    let session: ProjectSession
    @Environment(\.dismiss) private var dismiss
    @State private var renaming: Room?
    @State private var name = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(session.project.building.floors) { floor in
                    Section(floor.name) {
                        ForEach(floor.rooms) { room in row(room, in: floor) }
                    }
                }
                Section {
                    LabeledContent("Total", value: session.project.building.area.squareMetres)
                } footer: {
                    Text("Areas are estimates. Measure on site before ordering.")
                }
            }
            .navigationTitle("Rooms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert("Rename Room", isPresented: .init(presenting: $renaming), presenting: renaming) { room in
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    if let name = Project.validatedName(name) { session.apply(.renameRoom(room.id, name)) }
                }
            }
        }
    }

    private func row(_ room: Room, in floor: Floor) -> some View {
        Menu {
            Button("Rename", systemImage: "pencil") {
                name = room.name
                renaming = room
            }
            Picker(
                "Room Type",
                selection: .init(get: { room.type }, set: { session.apply(.setRoomType(room.id, $0)) })
            ) {
                ForEach(RoomType.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.menu)
        } label: {
            HStack {
                Label(room.name, systemImage: room.type.symbol)
                Spacer()
                Text(floor.area(of: room).squareMetres).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityHint("Rename or change the room type")
    }
}
