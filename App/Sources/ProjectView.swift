import SDCore
import SDDesign
import SDRender
import SDSolve
import SDUIKit
import SwiftUI

struct ProjectView: View {
    let id: Project.ID
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: ProjectSession?
    @State private var visibleFloor: Floor.ID?
    @State private var showsRooms = false
    @State private var isScanning = false
    @State private var scanState = ScanState.none
    @State private var confirmsRescan = false
    @State private var showsTapeMeasures = false
    @State private var mode = Mode.model
    @State private var editor = PlanEditor()
    @State private var planOptions = PlanCanvas.Options()

    /// Zero while no card is shown.
    @State private var cardHeight: CGFloat = 0

    private enum Mode { case model, plan }
    private enum ScanState { case none, unfinished, finished }

    var body: some View {
        Group {
            if let session {
                if session.project.building.isEmpty {
                    empty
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
            refreshScanState()
        }
        .fullScreenCover(isPresented: $isScanning, onDismiss: refreshScanState) {
            if let session {
                ScanScreen(store: session.scan) { building in
                    session.finishScan(with: building)
                    visibleFloor = session.project.building.floors.first?.id
                }
            }
        }
        .onChange(of: scenePhase) { if scenePhase != .active { session?.flush() } }
        .onDisappear { session?.flush() }
    }

    private func refreshScanState() {
        guard let scan = session?.scan, !scan.parts().isEmpty else {
            scanState = .none
            return
        }
        scanState = scan.isUnfinished ? .unfinished : .finished
    }

    @ViewBuilder private var empty: some View {
        if ScanScreen.isSupported {
            ContentUnavailableView {
                Label("Ready to Scan", systemImage: "camera.metering.matrix")
            } description: {
                Text(
                    "Turn on the lights and open the inside doors. On bare walls, a few strips of tape help the phone keep its position."
                )
            } actions: {
                Button(scanState == .unfinished ? "Continue Scan" : "Scan Home") { isScanning = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView(
                "Scanning Needs LiDAR", systemImage: "square.dashed",
                description: Text("This iPhone has no LiDAR sensor. You can still open the demo homes."))
        }
    }

    /// The floor on the plan, which can only show one at a time.
    private func planFloor(_ building: Building) -> Floor? {
        building.floors.first { $0.id == visibleFloor } ?? building.floors.first
    }

    private func home(_ session: ProjectSession) -> some View {
        let building = session.project.building
        return Group {
            if mode == .plan, let floor = planFloor(building) {
                PlanCanvas(
                    floor: floor, editor: $editor, options: planOptions,
                    margins: EdgeInsets(top: 120, leading: 16, bottom: cardHeight + 130, trailing: 16),
                    onEdit: { session.commit($0) })
            } else {
                DollhouseView(building: building, visibleFloor: visibleFloor)
            }
        }
        .ignoresSafeArea()
        .safeAreaInset(edge: .bottom) { controls(session) }
        .onChange(of: building) { if let floor = planFloor(building) { editor.refresh(for: floor) } }
        .onChange(of: visibleFloor) { editor.select(nil) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Rooms", systemImage: "list.bullet") { showsRooms = true }
            }
            // Only homes with their own scan: in a demo home, new rooms have nothing to line up with.
            if scanState != .none, ScanScreen.isSupported {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(
                        scanState == .unfinished ? "Continue Scan" : "Add Rooms",
                        systemImage: "camera.metering.matrix"
                    ) { confirmsRescan = true }
                }
            }
        }
        .confirmationDialog("Scan More Rooms?", isPresented: $confirmsRescan, titleVisibility: .visible) {
            Button("Scan") { isScanning = true }
        } message: {
            Text(
                "The home is then built from the scan again. Room names stay, but moved walls, edited doors and tape measures are lost."
            )
        }
        .sheet(isPresented: $showsRooms) {
            RoomListView(session: session).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showsTapeMeasures) {
            if let floor = planFloor(building) {
                TapeMeasuresView(session: session, floorID: floor.id).presentationDetents([.medium, .large])
            }
        }
    }

    private func controls(_ session: ProjectSession) -> some View {
        let floors = session.project.building.floors
        return VStack(spacing: 10) {
            if session.saveFailed {
                banner("Changes aren't being saved. Free up some storage.", isWarning: true)
            } else if let notice = session.notice {
                banner(notice.text, isWarning: notice.isWarning)
                    .task(id: notice.id) {
                        try? await Task.sleep(for: .seconds(5))
                        if !Task.isCancelled { session.notice = nil }
                    }
            }
            if mode == .plan, editor.isMeasuring {
                banner(
                    editor.ruler?.end == nil
                        ? "Tap two points to measure between them." : "Drag an end, or tap to start again.",
                    isWarning: false)
            }
            if mode == .plan, let floor = planFloor(session.project.building), editor.selection != nil {
                if editor.preview == nil {  // Out of the way while something is being dragged.
                    PlanCard(session: session, floor: floor, editor: $editor)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            cardHeight = $0
                        }
                        .onDisappear { cardHeight = 0 }
                }
            } else if floors.count > 1 {
                Picker("Floor", selection: $visibleFloor) {
                    ForEach(floors) { Text($0.name).tag(Floor.ID?.some($0.id)) }
                    if mode == .model { Text("All").tag(Floor.ID?.none) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
            }
            toolbar(session)
        }
        .padding(.bottom, 8)
        .animation(.snappy, value: editor.selection)
        .animation(.snappy, value: session.notice)
    }

    private func toolbar(_ session: ProjectSession) -> some View {
        HStack {
            Picker("View", selection: $mode) {
                Text("3D").tag(Mode.model)
                Text("Plan").tag(Mode.plan)
            }
            .pickerStyle(.segmented)
            .frame(width: 130)
            .onChange(of: mode) {
                // The plan shows one floor, so "All" has no meaning there.
                if mode == .plan { visibleFloor = planFloor(session.project.building)?.id }
            }
            Spacer()
            GlassEffectContainer {
                HStack(spacing: 8) {
                    Button("Undo", systemImage: "arrow.uturn.backward") { session.undo() }
                        .disabled(!session.canUndo)
                    Button("Redo", systemImage: "arrow.uturn.forward") { session.redo() }
                        .disabled(!session.canRedo)
                    if mode == .plan {
                        Button("Measure", systemImage: "ruler") { editor.setMeasuring(!editor.isMeasuring) }
                            .tint(editor.isMeasuring ? Color.accentColor : nil)
                            .accessibilityAddTraits(editor.isMeasuring ? .isSelected : [])
                        planMenu(session)
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
            }
        }
        .padding(.horizontal)
    }

    private func planMenu(_ session: ProjectSession) -> some View {
        Menu("Plan Options", systemImage: "ellipsis") {
            Button("Tape Measures", systemImage: "ruler") { showsTapeMeasures = true }
            Button("Straighten Walls", systemImage: "square.dashed") { straighten(session) }
            Toggle("Finished Sizes", isOn: $planOptions.finished)
            Toggle("Show Lengths", isOn: $planOptions.showsDimensions)
        }
    }

    private func straighten(_ session: ProjectSession) {
        guard let floor = planFloor(session.project.building) else { return }
        guard Straightener.worstAngle(in: floor) > 1e-4 else {
            session.notice = .init(text: "All walls that should be square already are.")
            return
        }
        session.edit(floor.id, orSay: "These walls can't be straightened without breaking a room.") {
            $0.replaceWallPositions(with: Straightener.squareUp($0))
        }
    }

    private func banner(_ text: String, isWarning: Bool) -> some View {
        Label(text, systemImage: isWarning ? "exclamationmark.triangle" : "info.circle")
            .font(.footnote)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: .rect(cornerRadius: 18))
            .padding(.horizontal)
            .transition(.opacity)
    }
}

struct RoomListView: View {
    let session: ProjectSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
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
                    LabeledContent("Total", value: units.area(session.project.building.area))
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
                Text(units.area(floor.area(of: room))).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityHint("Rename or change the room type")
    }
}
