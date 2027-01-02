import SDAR
import SDCatalog
import SDCore
import SDDesign
import SDParametric
import SDRender
import SDSolve
import SDUIKit
import SwiftUI

struct ProjectView: View {
    let id: Project.ID
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.units) private var units
    @State private var session: ProjectSession?
    @State private var visibleFloor: Floor.ID?
    @State private var sheet: Sheet?
    @State private var scan: ScanRequest?
    /// Waits for a sheet to close.
    @State private var nextScan: ScanRequest?
    @State private var scanState = ScanState.none
    @State private var isWalking = false
    @State private var augmented: Floor?
    /// Being tried out in the real room.
    @State private var checkedItem: PlacedItem?
    /// Set while measuring in 3D.
    @State private var ruler: SpaceRuler?
    @State private var mode = Mode.model
    @State private var editor = PlanEditor()
    @State private var itemEditor = ItemEditor()
    @AppStorage("wallGap") private var wallGap = 0.0
    @AppStorage("snapGrid") private var snapGrid = 0.05
    @State private var planOptions = PlanCanvas.Options()
    @State private var showsFloorBelow = false
    /// Marks the places where space is short.
    @State private var marksSpace = false
    @State private var findings: [Finding] = []
    /// What the room being drawn will be.
    @State private var drawnType = RoomType.other
    /// The floor of a home that is being drawn from nothing. Saved with its first room.
    @State private var newFloor: Floor?

    /// Zero while no card is shown.
    @State private var cardHeight: CGFloat = 0

    private enum Mode { case model, plan }
    private struct SpaceCheck: Equatable {
        let isOn: Bool
        let revision: Int
    }
    private enum ScanState { case none, unfinished, finished }

    private struct ScanRequest: Identifiable {
        let id = UUID()
        /// Nil to look for new rooms.
        var room: Room?
    }

    /// A screen with the camera is in front. Behind other screens the 3D view stays: made again, it
    /// can be empty.
    private var isCameraInFront: Bool { augmented != nil || checkedItem != nil || scan != nil }

    /// Draws the catalog's pictures while there is time for it, which there isn't next to the camera.
    private func prepareCatalog() async {
        guard !isCameraInFront, !ProcessInfo.processInfo.arguments.contains("--reset-for-ui-tests") else {
            return
        }
        try? await Task.sleep(for: .seconds(4))
        if !Task.isCancelled { await CatalogPicture.prepareAll() }
    }

    private enum Sheet: Identifiable {
        case rooms, tapeMeasures, versions, catalog, items, shopping, export, space, designs, north, photos
        case wall(Room.ID, Wall.ID?)
        case kitchen(Room.ID, Kitchen.ID?)
        case builtIn(BuiltIn, Room.ID)
        case bathroom(Room.ID)
        case connections(Room.ID?)
        case cabinet(PlacedItem.ID)
        case stairs(Room.ID, PlacedItem.ID?)
        case surfaces(Room.ID)
        case furnish(Room.ID)
        var id: String { "\(self)" }
    }

    var body: some View {
        Group {
            if let session {
                if session.project.building.isEmpty, newFloor == nil {
                    empty(session)
                } else {
                    home(session)
                }
            } else {
                ProgressView()
            }
        }
        .designTitle(session)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard session == nil else { return }
            session = model.session(for: id)
            visibleFloor = session?.project.building.floors.first?.id
            refreshScanState()
            startWantedScan()
        }
        .onChange(of: ShortcutRequests.shared.projectToScan) { startWantedScan() }
        .onChange(of: scan != nil) { ShortcutRequests.shared.isScanning = scan != nil }
        .fullScreenCover(item: $scan, onDismiss: refreshScanState) { request in
            if let session {
                ScanScreen(
                    store: session.scan, project: session.project, replacing: request.room
                ) {
                    session.finishScan(with: $0, $1, addsFurniture: $2)
                    let floors = session.project.building.floors
                    if !floors.contains(where: { $0.id == visibleFloor }) { visibleFloor = floors.first?.id }
                }
            }
        }
        .fullScreenCover(isPresented: $isWalking) {
            if let session {
                WalkScreen(session: session, floor: visibleFloor)
            }
        }
        .fullScreenCover(item: $checkedItem) { item in
            FitScreen(item, floor: session?.floor(item.floor))
        }
        .fullScreenCover(item: $augmented) { floor in
            if let session { ARScreen(session: session, floor: floor) }
        }
        .onChange(of: scenePhase) { if scenePhase != .active { session?.flush() } }
        .task(id: isCameraInFront) { await prepareCatalog() }
        .onDisappear { session?.flush() }
    }

    /// For the shortcut "Start New Scan".
    private func startWantedScan() {
        guard session != nil, ShortcutRequests.shared.projectToScan == id else { return }
        ShortcutRequests.shared.projectToScan = nil
        if ScanScreen.isSupported { scan = .init() }
    }

    private func refreshScanState() {
        guard let scan = session?.scan, !scan.parts().isEmpty || scan.built?.isForNewHome == true else {
            scanState = .none
            return
        }
        let startsOver = scan.built?.isForNewHome == true
        scanState = scan.isUnfinished || startsOver ? .unfinished : .finished
    }

    // MARK: Without a home

    @ViewBuilder private func empty(_ session: ProjectSession) -> some View {
        if ScanScreen.isSupported {
            ContentUnavailableView {
                Label("Ready to Scan", systemImage: "camera.metering.matrix")
            } description: {
                Text(
                    "Turn on the lights and open the inside doors. On bare walls, a few strips of tape help the phone keep its position."
                )
            } actions: {
                Button(scanState == .unfinished ? "Continue Scan" : "Scan Home") { scan = .init() }
                    .buttonStyle(.borderedProminent)
                otherStarts(session)
            }
        } else {
            ContentUnavailableView {
                Label("Scanning Needs LiDAR", systemImage: "square.dashed")
            } description: {
                Text("This iPhone has no LiDAR sensor. You can draw your home instead.")
            } actions: {
                otherStarts(session)
            }
        }
    }

    @ViewBuilder private func otherStarts(_ session: ProjectSession) -> some View {
        Button("Draw Plan") {
            newFloor = Floor(name: Building().floorName(at: 0))
            mode = .plan
            draw(.other)
        }
        if session.canUndo { Button("Undo") { session.undo() } }
    }

    /// The floor on the plan, which can only show one at a time.
    private func planFloor(_ building: Building) -> Floor? {
        building.floors.first { $0.id == visibleFloor } ?? building.floors.first ?? newFloor
    }

    private func floorBelow(_ floor: Floor, in building: Building) -> Floor? {
        showsFloorBelow || editor.tool == .moveFloor ? building.floor(below: floor.id) : nil
    }

    private func home(_ session: ProjectSession) -> some View {
        let building = session.project.building
        return Group {
            if mode == .plan, let floor = planFloor(building) {
                PlanCanvas(
                    floor: floor, editor: $editor, options: planOptions,
                    underlay: floorBelow(floor, in: building),
                    margins: EdgeInsets(top: 120, leading: 16, bottom: cardHeight + 130, trailing: 16),
                    onEdit: { session.commit($0) }, items: session.project.items, itemEditor: $itemEditor,
                    findings: findings, surfaces: session.project.surfaces, wells: session.wells(),
                    onEditItems: { session.change($0) })
            } else {
                DollhouseView(
                    building: building, items: session.project.items, surfaces: session.project.surfaces,
                    visibleFloor: visibleFloor, editor: $itemEditor,
                    ruler: ruler == nil ? nil : Binding($ruler), findings: findings,
                    isCovered: isCameraInFront,
                    onEdit: { session.change($0) })
            }
        }
        .ignoresSafeArea()
        .safeAreaInset(edge: .bottom) { controls(session) }
        .overlay(alignment: .topTrailing) {
            if mode == .plan, let site = building.site { northButton(site) }
        }
        .onChange(of: building) {
            // Undo can take the visible floor away.
            if let id = visibleFloor, !building.floors.contains(where: { $0.id == id }) {
                visibleFloor = building.floors.first?.id
            }
            if let floor = planFloor(building) { editor.refresh(for: floor) }
        }
        .onChange(of: visibleFloor) {
            if let floor = planFloor(building) { editor.refresh(for: floor) }
            itemEditor.select([])
        }
        .onChange(of: session.project.items) { itemEditor.refresh(for: session.project.items) }
        .task(id: SpaceCheck(isOn: marksSpace, revision: session.revision)) {
            guard marksSpace else {
                findings = []
                return
            }
            let project = session.project
            let new = await Task.detached { DesignChecker.findings(in: project) }.value
            if !Task.isCancelled { findings = new }
        }
        .onChange(of: wallGap, initial: true) { itemEditor.gap = wallGap }
        .onChange(of: snapGrid, initial: true) { itemEditor.grid = snapGrid }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Furniture", systemImage: "sofa") { sheet = .catalog }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Rooms", systemImage: "list.bullet") { sheet = .rooms }
            }
            // Only homes with their own scan: elsewhere, new rooms have nothing to line up with.
            if scanState != .none, ScanScreen.isSupported {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(
                        scanState == .unfinished ? "Continue Scan" : "Add Rooms",
                        systemImage: "camera.metering.matrix"
                    ) { scan = .init() }
                }
            }
        }
        .sheet(item: $sheet, onDismiss: startNextScan) { sheet in
            switch sheet {
            case .rooms:
                RoomListView(session: session, onRescan: rescan, onShowFloor: show)
                    .presentationDetents([.medium, .large])
            case .catalog: catalog(session)
            case .items:
                ItemListView(session: session) { item in
                    visibleFloor = item.floor
                    self.sheet = nil
                    select(item)
                }
                .presentationDetents([.medium, .large])
            case .shopping: ShoppingScreen(session: session)
            case .versions: VersionsView(session: session).presentationDetents([.medium, .large])
            case .export: ExportScreen(project: session.project)
            case .tapeMeasures:
                if let floor = planFloor(building) {
                    TapeMeasuresView(session: session, floorID: floor.id)
                        .presentationDetents([.medium, .large])
                }
            case .wall(let id, let wall):
                if let floor = planFloor(building), let room = floor.rooms.first(where: { $0.id == id }) {
                    WallSheet(
                        floor: floor, room: room, wall: wall, surfaces: session.project.surfaces)
                }
            case .designs, .space, .north, .kitchen, .bathroom, .connections, .builtIn, .cabinet, .stairs,
                .surfaces, .furnish:
                planner(sheet, session)
            }
        }
    }

    /// Full screens that plan something big.
    @ViewBuilder private func planner(_ sheet: Sheet, _ session: ProjectSession) -> some View {
        switch sheet {
        case .designs:
            if let floor = planFloor(session.project.building) {
                DesignsScreen(session: session, floor: floor)
            }
        case .north: NorthScreen(session: session)
        case .photos: SitePhotosScreen(session: session)
        case .space:
            if let floor = planFloor(session.project.building) {
                SpaceScreen(session: session, floor: floor, isMarked: $marksSpace) { item in
                    visibleFloor = item.floor
                    select(item)
                }
            }
        case .kitchen(let room, let id): kitchenScreen(session, room, id)
        case .bathroom(let room):
            if let floor = session.floor(with: room) {
                BathroomScreen(session: session, floor: floor, room: room)
            }
        case .connections(let room):
            if let floor = planFloor(session.project.building) {
                ConnectionsScreen(session: session, floor: floor, room: room) {
                    itemEditor.select([])
                    planOptions.showsConnections = true
                    visibleFloor = floor.id
                    mode = .plan
                }
            }
        case .builtIn(let kind, let room):
            if let floor = session.floor(with: room) {
                BuiltInScreen(session: session, floor: floor, start: .new(kind), room: room, onDone: select)
            }
        case .cabinet(let id):
            if let item = session.items([id]).first, let floor = session.floor(item.floor),
                let room = floor.room(at: item.position)
            {
                BuiltInScreen(
                    session: session, floor: floor, start: .change(item), room: room.id, onDone: select)
            }
        case .stairs(let room, let id):
            if let floor = session.floor(with: room) {
                StairsScreen(
                    session: session, floor: floor, old: id.flatMap { session.items([$0]).first },
                    room: room, onDone: select)
            }
        case .surfaces(let room):
            if let floor = session.floor(with: room) {
                SurfacesScreen(session: session, floor: floor, room: room)
            }
        case .furnish(let room): FurnishScreen(session: session, room: room)
        default: EmptyView()
        }
    }

    /// Nil when a room can't be scanned again: the phone must be able to find its position, and
    /// earlier rooms must be in the home already.
    private var rescan: ((Room) -> Void)? {
        guard ScanScreen.isSupported, scanState == .finished, session?.scan.hasWorldMap == true else {
            return nil
        }
        return { room in
            if sheet == nil {
                scan = .init(room: room)
            } else {
                nextScan = .init(room: room)
                sheet = nil
            }
        }
    }

    private func startNextScan() {
        scan = nextScan
        nextScan = nil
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
            if let hint { banner(hint, isWarning: false) }
            if mode == .plan, let floor = planFloor(session.project.building), editor.selection != nil {
                if editor.preview == nil {  // Out of the way while something is being dragged.
                    PlanCard(
                        session: session, floor: floor, editor: $editor, onRescan: rescan,
                        onShowWall: { sheet = .wall($0, $1) }, onSurfaces: { sheet = .surfaces($0) }
                    )
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        cardHeight = $0
                    }
                    .onDisappear { cardHeight = 0 }
                }
            } else if !itemEditor.selection.isEmpty, !isDrawing {
                if !itemEditor.isDragging {
                    ItemCard(
                        session: session, editor: $itemEditor,
                        onEdit: { parts in
                            switch parts {
                            case .kitchen(let kitchen): sheet = .kitchen(kitchen.room, kitchen.id)
                            case .cabinet(let item): sheet = .cabinet(item.id)
                            case .stairs(let item): changeStairs(session, item)
                            }
                        }, onCheckFit: FitController.isSupported ? { checkedItem = $0 } : nil
                    )
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        cardHeight = $0
                    }
                    .onDisappear { cardHeight = 0 }
                }
            } else if floors.count > 1, !isDrawing {
                Picker("Floor", selection: $visibleFloor) {
                    ForEach(floors) { Text($0.name).tag(Floor.ID?.some($0.id)) }
                    if mode == .model { Text("All").tag(Floor.ID?.none) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
            }
            if isDrawing, let floor = planFloor(session.project.building) {
                DrawingTools(session: session, floor: floor, editor: $editor, type: drawnType) { saved in
                    if let saved { visibleFloor = saved }
                    newFloor = nil
                }
            } else {
                toolbar(session)
            }
        }
        .padding(.bottom, 8)
        .animation(.snappy, value: editor.selection)
        .animation(.snappy, value: itemEditor.selection)
        .animation(.snappy, value: session.notice)
    }
}

// MARK: - Furniture

extension ProjectView {
    private func catalog(_ session: ProjectSession) -> some View {
        let floor = planFloor(session.project.building)
        return CatalogView(rooms: floor?.rooms ?? [], room: chosenRoom(session)) { item, room in
            guard let floor, let placed = session.add(item, in: room, on: floor.id) else {
                session.notice = .init(
                    text: "Add a room first. Furniture needs one to stand in.", isWarning: true)
                return
            }
            select(placed)
        } onPlanKitchen: {
            planKitchen(session, in: $0)
        } onPlanBathroom: {
            planBathroom(session, in: $0)
        } onPlanConnections: {
            sheet = .connections($0)
        } onBuild: {
            build(session, $0, in: $1)
        }
    }

    /// The room that is selected, or that the selected furniture stands in.
    private func chosenRoom(_ session: ProjectSession) -> Room.ID? {
        if case .room(let id) = editor.selection { return id }
        guard let item = session.items(itemEditor.selection).first else { return nil }
        return session.floor(item.floor)?.room(at: item.position)?.id
    }

    private func select(_ item: PlacedItem) {
        editor.use(.select)
        itemEditor.select([item.id])
    }

    private func show(_ floor: Floor.ID?) {
        visibleFloor = floor
        // In 3D there is nothing to see of an empty floor.
        if let floor, session?.floor(floor)?.walls.isEmpty == true {
            mode = .plan
            showsFloorBelow = true
        }
    }

    private func draw(_ type: RoomType) {
        drawnType = type
        itemEditor.select([])
        editor.use(.drawRoom)
    }
}

// MARK: - Tools

extension ProjectView {
    /// True while the plan's usual buttons make way for those of a tool.
    private var isDrawing: Bool {
        mode == .plan && (editor.tool == .drawRoom || editor.tool == .moveFloor)
    }

    private var hint: String? {
        if mode == .model { return ruler.map(text) }
        return switch editor.tool {
        case .select: nil
        case .measure:
            editor.ruler?.end == nil
                ? "Tap two points to measure between them." : "Drag an end, or tap to start again."
        case .drawRoom:
            if editor.sketch.isClosed {
                "Add this, or drag to draw it again."
            } else if editor.sketch.corners.isEmpty {
                "Drag to draw a rectangle, or tap each corner of the room."
            } else {
                "Tap the next corner. Tap the first one again to finish."
            }
        case .moveFloor: "Drag this floor until it sits right on the one below."
        }
    }

    private func text(_ ruler: SpaceRuler) -> String {
        guard let lengths = ruler.lengths else {
            return ruler.start == nil ? "Tap two points to measure between them." : "Tap the second point."
        }
        let direct = units.length(lengths.direct)
        guard lengths.isSloped else { return direct }
        return "\(direct): \(units.length(lengths.level)) across, \(units.length(lengths.upright)) up"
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
                ruler = nil
            }
            Spacer()
            GlassEffectContainer {
                HStack(spacing: 8) {
                    Button("Undo", systemImage: "arrow.uturn.backward") { session.undo() }
                        .disabled(!session.canUndo)
                    Button("Redo", systemImage: "arrow.uturn.forward") { session.redo() }
                        .disabled(!session.canRedo)
                    if mode == .model {
                        Button("Walk Through", systemImage: "figure.walk") { isWalking = true }
                        if ARController.isSupported {
                            Button("View in Your Home", systemImage: "arkit") {
                                itemEditor.select([])
                                augmented = planFloor(session.project.building)
                            }
                        }
                        modelMenu(session)
                    } else {
                        Button("Measure", systemImage: "ruler") {
                            itemEditor.select([])
                            editor.use(editor.isMeasuring ? .select : .measure)
                        }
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

    private func northButton(_ site: Site) -> some View {
        Button("Set North", systemImage: "location.north.fill") { sheet = .north }
            .labelStyle(.iconOnly)
            .rotationEffect(.radians(site.north + .pi / 2))
            .foregroundStyle(.secondary)
            .frame(width: 44, height: 44)
            .padding(.trailing, 12)
            .accessibilityIdentifier("north")
    }

    private func planMenu(_ session: ProjectSession) -> some View {
        let building = session.project.building
        let below = planFloor(building).flatMap { building.floor(below: $0.id) }
        return Menu("Plan Options", systemImage: "ellipsis") {
            Section {
                Button("Draw Room", systemImage: "plus.rectangle") { draw(.other) }
                Button("Draw Balcony", systemImage: "sun.max") { draw(.balcony) }
            }
            Section {
                Button("Tape Measures", systemImage: "ruler") { sheet = .tapeMeasures }
                Button("Straighten Walls", systemImage: "square.dashed") { straighten(session) }
                Button("Set North", systemImage: "location.north.line") { sheet = .north }
                if let below {
                    Button("Line Up With Floor Below", systemImage: "square.2.layers.3d") {
                        itemEditor.select([])
                        editor.use(.moveFloor, below: below)
                    }
                }
            }
            Section {
                Toggle("Finished Sizes", isOn: $planOptions.finished)
                Toggle("Show Lengths", isOn: $planOptions.showsDimensions)
                Toggle("Show Furniture", isOn: $planOptions.showsFurniture)
                if !session.project.items.connections.isEmpty {
                    Toggle("Show Sockets and Pipes", isOn: $planOptions.showsConnections)
                }
                if below != nil { Toggle("Show Floor Below", isOn: $showsFloorBelow) }
            }
            furnitureMenu(session)
            shareSection
        }
    }

    private func modelMenu(_ session: ProjectSession) -> some View {
        Menu("More", systemImage: "ellipsis") {
            Toggle(
                "Measure", systemImage: "ruler",
                isOn: Binding(
                    get: { ruler != nil },
                    set: {
                        itemEditor.select([])
                        ruler = $0 ? SpaceRuler() : nil
                    }))
            furnitureMenu(session)
            shareSection
        }
    }

    private func furnitureMenu(_ session: ProjectSession) -> some View {
        Section {
            Button("Furnish for Me", systemImage: "wand.and.stars") {
                let floor = planFloor(session.project.building)
                if let room = chosenRoom(session) ?? floor?.largestRoom { sheet = .furnish(room) }
            }
            .disabled(planFloor(session.project.building)?.rooms.isEmpty != false)
            Button("Walls and Floors", systemImage: "paintbrush") {
                let floor = planFloor(session.project.building)
                if let room = chosenRoom(session) ?? floor?.largestRoom { sheet = .surfaces(room) }
            }
            .disabled(planFloor(session.project.building)?.rooms.isEmpty != false)
            Button("Plan Kitchen", systemImage: "cooktop") {
                planKitchen(session, in: chosenRoom(session))
            }
            .disabled(planFloor(session.project.building)?.rooms.isEmpty != false)
            Button("Plan Bathroom", systemImage: "shower") {
                planBathroom(session, in: chosenRoom(session))
            }
            .disabled(planFloor(session.project.building)?.rooms.isEmpty != false)
            Button("Plan Sockets and Lights", systemImage: "powerplug") {
                sheet = .connections(chosenRoom(session))
            }
            .disabled(planFloor(session.project.building)?.rooms.isEmpty != false)
            Menu("Build to Measure", systemImage: "ruler") {
                ForEach(BuiltIn.allCases) { kind in
                    Button(Catalog.item(kind.catalogID)?.name ?? "") {
                        build(session, kind, in: chosenRoom(session))
                    }
                }
            }
            .disabled(planFloor(session.project.building)?.rooms.isEmpty != false)
            if let floor = planFloor(session.project.building),
                session.project.building.floor(above: floor.id) != nil
            {
                Button("Stairs", systemImage: "stairs") { planStairs(session, in: chosenRoom(session)) }
                    .disabled(floor.rooms.isEmpty)
            }
            Button("Furniture List", systemImage: "list.bullet.rectangle") { sheet = .items }
            Button("Shopping List", systemImage: "cart") { sheet = .shopping }
                .disabled(session.project.building.isEmpty)
            Button("Space Check", systemImage: "figure.walk.diamond") { sheet = .space }
                .disabled(session.project.items.isEmpty)
            if FitController.isSupported {
                Button("Does It Fit?", systemImage: "arkit") { checkedItem = FitScreen.plain }
            }
            Picker("Space to Walls", selection: $wallGap) {
                Text("None").tag(0.0)
                ForEach([0.01, 0.02, 0.05, 0.1], id: \.self) { Text(units.smallLength($0)).tag($0) }
            }
            .pickerStyle(.menu)
            Picker("Steps When Moving", selection: $snapGrid) {
                ForEach([0.01, 0.05, 0.1], id: \.self) { Text(units.smallLength($0)).tag($0) }
            }
            .pickerStyle(.menu)
        }
    }

    /// Opens the kitchen that is in a room already, or starts a new one.
    private func planKitchen(_ session: ProjectSession, in room: Room.ID?) {
        guard let floor = planFloor(session.project.building),
            let room = floor.rooms.first(where: { $0.id == room }) ?? KitchenPlanner.room(in: floor)
        else { return }
        sheet = .kitchen(room.id, session.project.kitchens.first { $0.room == room.id }?.id)
    }

    private func planBathroom(_ session: ProjectSession, in room: Room.ID?) {
        guard let floor = planFloor(session.project.building) else { return }
        // A chosen living room is no bathroom, but a storage room may become one.
        let chosen = floor.rooms.first {
            $0.id == room && [.bathroom, .toilet, .storage, .other].contains($0.type)
        }
        guard let room = chosen ?? BathroomPlanner.room(in: floor) ?? floor.rooms.first else { return }
        sheet = .bathroom(room.id)
    }

    private func planStairs(_ session: ProjectSession, in room: Room.ID?) {
        guard let floor = planFloor(session.project.building),
            let room = floor.rooms.first(where: { $0.id == room })
                ?? floor.rooms.first(where: { $0.type == .hallway }) ?? floor.rooms.first
        else { return }
        sheet = .stairs(room.id, nil)
    }

    private func changeStairs(_ session: ProjectSession, _ item: PlacedItem) {
        guard let floor = session.floor(item.floor),
            let room = floor.room(at: item.position) ?? floor.rooms.first
        else { return }
        sheet = .stairs(room.id, item.id)
    }

    private func build(_ session: ProjectSession, _ kind: BuiltIn, in room: Room.ID?) {
        guard let floor = planFloor(session.project.building),
            let room = floor.rooms.first(where: { $0.id == room }) ?? kind.room(in: floor)
        else { return }
        sheet = .builtIn(kind, room.id)
    }

    @ViewBuilder private func kitchenScreen(
        _ session: ProjectSession, _ room: Room.ID, _ id: Kitchen.ID?
    ) -> some View {
        if let floor = session.floor(with: room) {
            KitchenScreen(
                session: session, floor: floor, room: room,
                kitchen: session.project.kitchens.first { $0.id == id }
            ) { pieces in
                editor.use(.select)
                itemEditor.select(Set(pieces.map(\.id)))
            }
        }
    }

    private var shareSection: some View {
        Section {
            Button("Export", systemImage: "square.and.arrow.up") {
                session?.flush()  // The project's own file comes from what is saved.
                sheet = .export
            }
            if let session { DesignPicker(session: session).pickerStyle(.menu) }
            Button("Designs", systemImage: "square.on.square") { sheet = .designs }
            Button("Versions", systemImage: "clock.arrow.circlepath") { sheet = .versions }
            Button("Photos of Walls", systemImage: "photo.on.rectangle") { sheet = .photos }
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
