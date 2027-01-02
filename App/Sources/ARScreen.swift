import SDAR
import SDCatalog
import SDCore
import SDDesign
import SDParametric
import SDSolve
import SDUIKit
import SwiftUI

/// The design in the real home, full screen.
struct ARScreen: View {
    let session: ProjectSession
    let floorID: Floor.ID
    @State private var controller: ARController
    @State private var editor = ItemEditor()
    @State private var look = RealityLook.furniture
    @State private var showsCatalog = false
    /// The one being changed.
    @State private var parts: ItemCard.Parts?
    @State private var pointingRoom: Room.ID?
    /// While walls and floors are being chosen.
    @State private var colors: SurfacesDraft?
    @State private var colored: ARColors.Choice?
    @State private var changesAllWalls = true
    @AppStorage("wallGap") private var wallGap = 0.0
    @AppStorage("simpleCameraPicture") private var simplePicture = false
    @AppStorage("snapGrid") private var snapGrid = 0.05
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units

    init(session: ProjectSession, floor: Floor) {
        self.session = session
        floorID = floor.id
        _controller = State(
            initialValue: ARController(floor: floor, store: session.scan, photos: session.photos))
    }

    private var phase: PlacementGuide.Phase { controller.guide.phase }

    var body: some View {
        if let floor = session.floor(floorID) {
            ARDesignView(
                controller: controller, floor: floor, items: session.project.items,
                surfaces: colors?.all ?? session.project.surfaces, look: look, framed: framed,
                onSurface: { choose($0, floor) },
                editor: $editor, onEdit: { session.change($0) }
            )
            .ignoresSafeArea()
            .overlay { if phase == .pointing || controller.isMeasuring { crosshair } }
            .overlay { beforeAfter }
            .overlay(alignment: .top) { top }
            .overlay(alignment: .bottom) { bottom(floor).padding(.bottom, 8) }
            .sheet(isPresented: $showsCatalog) { catalog(floor) }
            .sheet(isPresented: choosesColors) { colorChoice }
            .sheet(item: $parts) { partsEditor($0, floor) }
            .environment(\.cameraIsBusy, true)
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                editor.gap = wallGap
                editor.grid = snapGrid
                controller.usesSimplePicture = simplePicture
                controller.start()
            }
            .onChange(of: simplePicture) { controller.usesSimplePicture = simplePicture }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                controller.stop()
            }
            .onChange(of: session.project.items) { editor.refresh(for: session.project.items) }
            .animation(.snappy, value: phase)
            .animation(.snappy, value: editor.selection)
            .animation(.snappy, value: controller.trouble)
            .sensoryFeedback(.success, trigger: phase) { $1 == .placed }
        }
    }

    // MARK: Top

    private var top: some View {
        HStack(alignment: .top) {
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
            Spacer()
            if let status {
                Text(status)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.overCamera, in: .rect(cornerRadius: 20))
                    .accessibilityIdentifier("ar-status")
            }
            Spacer()
            if phase == .placed {
                menu
            } else {
                Color.clear.frame(width: 44, height: 44)  // Keeps the text centred.
            }
        }
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .padding()
    }

    private var status: String? {
        if let trouble = controller.trouble { return trouble.advice }
        switch phase {
        case .looking: return "Walk slowly and point the phone at the walls"
        case .asking: return "Do the walls fit?"
        case .pointing:
            return controller.nextCorner == nil
                ? "All corners are marked" : "Aim at the marked corner, at any height"
        case .placed:
            if controller.isMeasuring { return rulerText ?? "Aim at the first point" }
            guard let misfit = controller.guide.misfit else { return nil }
            return "Walls fit within \(units.smallLength(max(misfit, 0.005)))"
        }
    }

    private var rulerText: String? {
        let ruler = controller.ruler
        guard let lengths = ruler.lengths ?? controller.target.flatMap(ruler.lengths(to:)) else { return nil }
        let direct = units.length(lengths.direct)
        guard lengths.isSloped else { return direct }
        return "\(direct)\n\(units.length(lengths.level)) across, \(units.length(lengths.upright)) up"
    }

    private var menu: some View {
        Menu("View Options", systemImage: "ellipsis") {
            Picker("Show", selection: $look) {
                Label("Furniture", systemImage: "sofa").tag(RealityLook.furniture)
                Label("Finished Home", systemImage: "house").tag(RealityLook.finished)
                Label("Walls and Floors", systemImage: "paintbrush").tag(RealityLook.colors)
                Label("Photos of Walls", systemImage: "photo.on.rectangle").tag(RealityLook.photos)
                Label("Edges of Rooms", systemImage: "cube.transparent").tag(RealityLook.edges)
            }
            .pickerStyle(.inline)
            Section {
                Toggle("Before and After", isOn: showsBefore)
                Toggle("Hide Behind Real Things", isOn: $controller.hidesBehindRealThings)
                    .disabled(look == .finished)
                Toggle("Fix Black Camera Picture", isOn: $simplePicture)
            }
            Section {
                Button("Place Again With Corners", systemImage: "viewfinder") { point() }
                Button("Find Walls Again", systemImage: "arrow.clockwise") {
                    editor.select([])
                    controller.lookAgain()
                }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
    }

    private var crosshair: some View {
        Image(systemName: "plus")
            .font(.title.weight(.light))
            .foregroundStyle(controller.target == nil ? Color.white.opacity(0.5) : .white)
            .shadow(radius: 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Bottom

    @ViewBuilder private func bottom(_ floor: Floor) -> some View {
        switch phase {
        case .looking:
            Button("Point at Corners Instead") { point() }.buttonStyle(.glass).controlSize(.large)
        case .asking:
            VStack(spacing: 12) {
                Button("Point at Corners Instead") { point() }.buttonStyle(.glass)
                HStack(spacing: 12) {
                    if controller.guide.hasOtherSuggestions {
                        Button("Try Another Way") { controller.tryAnother() }.buttonStyle(.glass)
                    }
                    Button("Yes, They Fit") { controller.confirm() }.buttonStyle(.glassProminent)
                }
                .controlSize(.large)
            }
        case .pointing: pointing(floor)
        case .placed:
            if controller.isMeasuring {
                measuring
            } else if colors != nil {
                EmptyView()
            } else if look == .photos {
                photoTools
            } else if !editor.selection.isEmpty {
                if !editor.isDragging {
                    ItemCard(session: session, editor: $editor, onEdit: { parts = $0 }, isOverCamera: true)
                }
            } else {
                VStack(spacing: 12) {
                    designs
                    tools
                }
            }
        }
    }

    /// One tap shows another design in the same place.
    @ViewBuilder private var designs: some View {
        if session.project.hasVariants {
            Group {
                if session.project.designs.count < 4 {
                    DesignPicker(session: session).pickerStyle(.segmented)
                } else {
                    DesignPicker(session: session).pickerStyle(.menu).buttonStyle(.glass)
                }
            }
            .frame(maxWidth: 360)
            .padding(.horizontal)
        }
    }

    private var tools: some View {
        GlassEffectContainer {
            HStack(spacing: 12) {
                Button("Undo", systemImage: "arrow.uturn.backward") { session.undo() }
                    .labelStyle(.iconOnly)
                    .disabled(!session.canUndo)
                Button("Add Furniture", systemImage: "sofa") { showsCatalog = true }
                Group {
                    Button("Walls and Floors", systemImage: "paintbrush") {
                        look = .colors
                        colors = SurfacesDraft(session.project)
                    }
                    Button("Measure", systemImage: "ruler") { controller.isMeasuring = true }
                }
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
    }

    private var photoTools: some View {
        VStack(spacing: 12) {
            photoHint
                .font(.footnote)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.overCamera, in: .rect(cornerRadius: 20))
                .padding(.horizontal)
            HStack(spacing: 12) {
                Button("Done") { look = .furniture }.buttonStyle(.glass)
                Button("Take Photo", systemImage: "camera") {
                    Task { await controller.takePhoto() }
                }
                .buttonStyle(.glassProminent)
                .disabled(controller.isTakingPhoto || controller.trouble != nil)
            }
            .controlSize(.large)
        }
        .sensoryFeedback(.impact, trigger: controller.photos)
        .onAppear { editor.select([]) }
    }

    private var photoHint: Text {
        let count = controller.photosHere.count
        if controller.photoFailed { return Text("That photo didn't work. Try again.") }
        if count == 0 {
            return Text(
                "Photograph pipes and cables before they are covered. Later you see them here, in their place on the finished wall."
            )
        }
        return Text("^[\(count) photo](inflect: true) in this room. Newer ones are in front.")
    }

    private var measuring: some View {
        HStack(spacing: 12) {
            Button("Done") { controller.isMeasuring = false }.buttonStyle(.glass)
            Button(
                controller.ruler.start == nil || controller.ruler.end != nil
                    ? "Set First Point" : "Set Second Point"
            ) {
                controller.setRulerPoint()
            }
            .buttonStyle(.glassProminent)
            .disabled(controller.target == nil)
        }
        .controlSize(.large)
        .sensoryFeedback(.impact, trigger: controller.ruler)
    }

    // MARK: Before and after

    private var showsBefore: Binding<Bool> {
        Binding {
            controller.before != nil
        } set: { isOn in
            controller.before = isOn ? 0.5 : nil
        }
    }

    @ViewBuilder private var beforeAfter: some View {
        if let share = controller.before, phase == .placed {
            let line = Binding {
                share
            } set: { new in
                controller.before = new
            }
            BeforeAfterLine(share: line)
        }
    }

    // MARK: Walls and floors

    private var choosesColors: Binding<Bool> {
        Binding {
            colors != nil
        } set: { isOn in
            if !isOn { finishColors() }
        }
    }

    @ViewBuilder private var colorChoice: some View {
        if let draft = colors {
            let binding = Binding {
                colors ?? draft
            } set: { new in
                colors = new
            }
            ARColors(
                draft: binding, choice: colored, changesAllWalls: $changesAllWalls, onDone: finishColors)
        }
    }

    private func choose(_ surface: RoomSurface, _ floor: Floor) {
        guard let room = floor.rooms.first(where: { $0.id == surface.room }) else { return }
        if colors == nil { colors = SurfacesDraft(session.project) }
        let choice: SurfaceChoice =
            switch surface.place {
            case .floor: .floor
            case .ceiling: .ceiling
            case .wall(let edge):
                .wall(floor.sides(of: room, .finished).first { $0.edges.contains(edge) }?.edges ?? [edge])
            }
        colored = .init(room: room.id, surface: choice)
    }

    private var framed: RoomSurface? {
        guard let colored else { return nil }
        switch colored.surface {
        case .floor: return .init(room: colored.room, place: .floor)
        case .ceiling: return .init(room: colored.room, place: .ceiling)
        case .wall(let edges):
            return changesAllWalls ? nil : edges.first.map { .init(room: colored.room, place: .wall($0)) }
        case .allWalls: return nil
        }
    }

    /// What was chosen stays in view, without furniture in front.
    private func finishColors() {
        if let edits = colors?.edits, !edits.isEmpty { session.apply(edits) }
        (colors, colored) = (nil, nil)
    }

    // MARK: Corners

    private func point() {
        editor.select([])
        controller.isMeasuring = false
        controller.before = nil
        look = .edges
        pointingRoom = controller.room
        controller.startPointing(in: pointingRoom)
    }

    private func pointing(_ floor: Floor) -> some View {
        let marks = controller.guide.marks
        return VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                CornerMap(
                    floor: floor, room: room(floor), corners: controller.corners, next: controller.nextCorner,
                    marked: marks.map(\.plan), onChoose: { controller.choose($0) }
                )
                .frame(width: 130, height: 130)
                VStack(alignment: .leading, spacing: 8) {
                    if marks.isEmpty {
                        Picker("Room", selection: $pointingRoom) {
                            ForEach(floor.rooms) { Text($0.name).tag(Room.ID?.some($0.id)) }
                        }
                        .onChange(of: pointingRoom) { controller.startPointing(in: pointingRoom) }
                    }
                    Text(advice(marks.count)).font(.footnote)
                    if !marks.isEmpty {
                        Button("Undo Last Corner") { controller.removeLastMark() }.font(.footnote)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                if marks.count > 1 {
                    Button("Finish") {
                        controller.finishPointing()
                        look = .furniture
                    }
                    .buttonStyle(.glass)
                }
                Button("Mark Corner") { controller.markCorner() }
                    .buttonStyle(.glassProminent)
                    .disabled(controller.target == nil || controller.nextCorner == nil)
            }
            .controlSize(.large)
        }
        .padding(16)
        .background(.overCamera, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 12)
        .sensoryFeedback(.impact, trigger: marks)
        .onAppear { if pointingRoom == nil { pointingRoom = floor.rooms.first?.id } }
    }

    private func room(_ floor: Floor) -> Room? {
        floor.rooms.first { $0.id == pointingRoom } ?? floor.rooms.first
    }

    private func advice(_ marks: Int) -> String {
        if marks == 0 { return "Choose the room you are in. Then mark two corners that are far apart." }
        if marks == 1 { return "Now the next corner. Tap another one if it is blocked." }
        guard let misfit = controller.guide.misfit else { return "These corners are too close together." }
        let off = units.smallLength(max(misfit, 0.005))
        if misfit > PlacementGuide.goodMarks {
            return "The corners are off by \(off). Did you mark the right ones?"
        }
        return marks == 2
            ? "Off by \(off). A third corner makes it more exact." : "All corners fit within \(off)."
    }

    // MARK: Furniture

    @ViewBuilder private func partsEditor(_ parts: ItemCard.Parts, _ floor: Floor) -> some View {
        switch parts {
        case .kitchen(let kitchen):
            KitchenScreen(session: session, floor: floor, room: kitchen.room, kitchen: kitchen) { pieces in
                editor.select(Set(pieces.map(\.id)))
            }
        case .cabinet(let item):
            if let room = floor.room(at: item.position) {
                BuiltInScreen(session: session, floor: floor, start: .change(item), room: room.id) {
                    editor.select([$0.id])
                }
            }
        case .stairs(let item):
            if let room = floor.room(at: item.position) ?? floor.rooms.first {
                StairsScreen(session: session, floor: floor, old: item, room: room.id) {
                    editor.select([$0.id])
                }
            }
        }
    }

    private func catalog(_ floor: Floor) -> some View {
        CatalogView(rooms: floor.rooms, room: controller.room) { item, room in
            // Somewhere else than the room the phone is in, the middle of the picture means nothing.
            let spot = room == nil || room == controller.room ? controller.aimedSpot : nil
            guard let placed = session.add(item, at: spot, in: room ?? controller.room, on: floor.id) else {
                return
            }
            if look != .finished { look = .furniture }
            editor.select([placed.id])
        }
    }
}

extension ARController.Trouble {
    /// What to do about it.
    var advice: String {
        switch self {
        case .starting: "Starting the camera"
        case .searchingMap: "Point the phone at a part of your home that you scanned"
        case .tooFast: "Move more slowly"
        case .tooDark:
            "Too dark or too plain to see. Turn on a light or point at something with more detail"
        case .lost: "Point the phone at the room again"
        }
    }
}

/// A small plan of one room with the corners to point at.
private struct CornerMap: View {
    let floor: Floor
    let room: Room?
    let corners: [PlanPoint]
    let next: PlanPoint?
    let marked: [PlanPoint]
    let onChoose: (PlanPoint) -> Void

    var body: some View {
        GeometryReader { geometry in
            let outline = room.map { floor.outline(of: $0) } ?? []
            let place = placing(outline, in: geometry.size)
            ZStack {
                Path { path in
                    path.addLines(outline.map(place))
                    path.closeSubpath()
                }
                .stroke(.primary, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                openings(place)
                ForEach(corners.indices, id: \.self) { index in
                    let corner = corners[index]
                    Button("Corner \(index + 1)") { onChoose(corner) }
                        .buttonStyle(CornerStyle(isNext: corner == next, isMarked: isMarked(corner)))
                        .position(place(corner))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("corner-map")
    }

    /// Doors and windows tell which way around the room is.
    private func openings(_ place: @escaping (PlanPoint) -> CGPoint) -> some View {
        let edges = room?.boundary ?? []
        return ForEach(edges.indices, id: \.self) { index in
            if let wall = floor.wall(edges[index].wall) {
                let face = wall.faceShift(edges[index].side, finished: false)
                ForEach(wall.openings) { opening in
                    Path { path in
                        path.move(to: place(wall.start + wall.direction * opening.range.lowerBound + face))
                        path.addLine(to: place(wall.start + wall.direction * opening.range.upperBound + face))
                    }
                    .stroke(opening.kind == .window ? Color.cyan : .brown, lineWidth: 5)
                }
            }
        }
    }

    private func isMarked(_ corner: PlanPoint) -> Bool { marked.contains { ($0 - corner).length < 0.01 } }

    private func placing(_ outline: [PlanPoint], in size: CGSize) -> (PlanPoint) -> CGPoint {
        let bounds = PlanGeometry.bounds(outline) ?? (.zero, [1, 1])
        let extent = bounds.max - bounds.min
        let margin = 16.0
        let scale = min(
            (size.width - 2 * margin) / max(extent.x, 0.1), (size.height - 2 * margin) / max(extent.y, 0.1))
        let middle = (bounds.min + bounds.max) / 2
        return { point in
            CGPoint(
                x: size.width / 2 + (point.x - middle.x) * scale,
                y: size.height / 2 + (point.y - middle.y) * scale)
        }
    }
}

private struct CornerStyle: ButtonStyle {
    let isNext: Bool
    let isMarked: Bool

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            Circle().fill(isNext ? Color.accentColor : isMarked ? .green : Color(.systemBackground))
            Circle().strokeBorder(.primary, lineWidth: 1.5)
            if isMarked { Image(systemName: "checkmark").font(.caption2.bold()).foregroundStyle(.white) }
        }
        .frame(width: isNext ? 24 : 18, height: isNext ? 24 : 18)
        .frame(width: 40, height: 40)  // Easier to hit.
        .contentShape(.circle)
    }
}
