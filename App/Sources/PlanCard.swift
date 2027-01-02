import SDCore
import SDDesign
import SDPlan2D
import SDUIKit
import SwiftUI

/// Details of what is selected on the plan, and what can be done with it.
struct PlanCard: View {
    let session: ProjectSession
    let floor: Floor
    @Binding var editor: PlanEditor
    /// Nil when rooms can't be scanned again.
    let onRescan: ((Room) -> Void)?
    /// Shows a room's walls from inside, starting with one of them.
    let onShowWall: (Room.ID, Wall.ID?) -> Void
    /// Changes what the walls, floor and ceiling are covered with.
    let onSurfaces: (Room.ID) -> Void
    @Environment(\.units) private var units
    @State private var request: LengthRequest?
    /// The door or window whose look is being changed.
    @State private var styling: Opening?
    @State private var isRenaming = false
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch editor.selection {
            case .room(let id): if let room = floor.rooms.first(where: { $0.id == id }) { roomCard(room) }
            case .wall(let id): if let wall = floor.wall(id) { wallCard(wall) }
            case .opening(let id):
                if let wall = floor.wall(containing: id), let opening = floor.opening(id) {
                    openingCard(opening, in: wall)
                }
            case nil: EmptyView()
            }
        }
        .padding(16)
        .background(.regularMaterial, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 12)
        .sheet(item: $request) { LengthSheet(request: $0) }
        .sheet(item: $styling) { OpeningScreen(session: session, floor: floor, opening: $0) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card")
    }

    // MARK: Room

    @ViewBuilder private func roomCard(_ room: Room) -> some View {
        header(Text(room.name), symbol: room.type.symbol) {
            Button("Rename", systemImage: "pencil") {
                name = room.name
                isRenaming = true
            }
            Picker(
                "Room Type",
                selection: .init(get: { room.type }, set: { session.apply(.setRoomType(room.id, $0)) })
            ) {
                ForEach(RoomType.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.menu)
            Menu("Divide Room", systemImage: "rectangle.split.2x1") {
                Button("With a Wall") { divide(room, thickness: 0.12) }
                Button("Open, Without a Wall") { divide(room, thickness: nil) }
            }
            if let onRescan {
                Button("Scan Again", systemImage: "camera.metering.matrix") { onRescan(room) }
            }
            Button("Delete Room", systemImage: "trash", role: .destructive) {
                session.deleteRoom(room.id, on: floor.id)
                editor.select(nil)
            }
        }
        .alert("Rename Room", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let name = Project.validatedName(name) { session.apply(.renameRoom(room.id, name)) }
            }
        }
        let hasLayers = (floor.wallBuildUp(of: room) ?? 1) > 0
        row("Floor Area", units.area(floor.area(of: room)))
        if hasLayers { row("Finished Area", units.area(floor.area(of: room, .finished))) }
        let isOutdoor = room.type.isOutdoor
        row(
            isOutdoor ? "Railing Height" : "Ceiling Height", units.length(room.ceilingHeight),
            isMeasured: room.ceilingProvenance == .measured
        ) {
            request = .init(
                title: isOutdoor ? "Railing Height" : "Ceiling Height",
                message: isOutdoor
                    ? "From the floor as it is now to the top of the railing."
                    : "From the floor as it is now to the ceiling as it is now.",
                current: room.ceilingHeight,
                scanned: room.ceilingProvenance == .scanned ? room.ceilingHeight : nil
            ) { height in
                session.edit(floor.id, orSay: "That height isn't possible.") {
                    $0.setCeilingHeight(room.id, height)
                }
            }
        }
        if room.finishedHeight < room.ceilingHeight {
            row("Finished Height", units.length(room.finishedHeight))
        }
        row("Walls From Inside", "") { onShowWall(room.id, nil) }
        row("Paint, Tiles and Flooring", "") { onSurfaces(room.id) }
        if let quality = session.scanQuality[room.id] { row("Scan Quality", quality.title) }
        Divider().padding(.vertical, 6)
        Text("Still to Be Added").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        row("Walls", floor.wallBuildUp(of: room).map(layer) ?? String(localized: "Varies")) {
            askLayer("Walls", "Plaster and tiles on every wall of this room.", floor.wallBuildUp(of: room)) {
                $0.setWallBuildUp(room.id, $1)
            }
        }
        row("Floor", layer(room.floorBuildUp)) {
            askLayer("Floor", "Screed, insulation and flooring.", room.floorBuildUp) { floor, value in
                floor.update(room.id) { $0.floorBuildUp = value }
            }
        }
        if !isOutdoor {
            row("Ceiling", layer(room.ceilingBuildUp)) {
                askLayer("Ceiling", "Plaster or a lowered ceiling.", room.ceilingBuildUp) { floor, value in
                    floor.update(room.id) { $0.ceilingBuildUp = value }
                }
            }
        }
    }

    private func layer(_ thickness: Double) -> String {
        thickness > 0 ? units.smallLength(thickness) : String(localized: "None")
    }

    private func askLayer(
        _ title: LocalizedStringKey, _ message: LocalizedStringKey, _ current: Double?,
        _ change: @escaping (inout Floor, Double) -> Void
    ) {
        request = .init(title: title, message: message, current: current, scale: .small, allowsZero: true) {
            value in
            session.edit(floor.id, orSay: "A layer can be at most 50 cm thick.") {
                guard value <= 0.5 else { return false }
                change(&$0, value)
                return true
            }
        }
    }

    // MARK: Wall

    @ViewBuilder private func wallCard(_ wall: Wall) -> some View {
        let beside = floor.roomsBeside(wall.id)
        let isInside = beside.positive != nil && beside.negative != nil
        header(Text(wall.kind == .open ? "Open Boundary" : "Wall"), symbol: "square.split.2x1") {
            ForEach([beside.positive, beside.negative].compactMap(\.self)) { room in
                Button("See From \(room.name)", systemImage: "eye") { onShowWall(room.id, wall.id) }
            }
            if isInside {
                if wall.kind == .solid {
                    Button("Remove Wall, Keep Both Rooms", systemImage: "square.dashed") {
                        session.edit(floor.id, orSay: "This wall can't be removed.") {
                            $0.setOpen(wall.id, true)
                        }
                    }
                } else {
                    Button("Build a Wall Here", systemImage: "square.split.2x1") {
                        session.edit(floor.id, orSay: "A wall doesn't fit here.") {
                            $0.setOpen(wall.id, false)
                        }
                    }
                }
                if beside.positive?.id != beside.negative?.id {
                    Button("Join Both Rooms", systemImage: "rectangle.center.inset.filled") {
                        session.edit(
                            floor.id,
                            orSay: "These rooms touch in more than one place, so they can't be joined."
                        ) { $0.joinRooms(across: wall.id) }
                        editor.refresh(for: session.floor(floor.id) ?? floor)
                    }
                }
            }
        }
        ForEach(Wall.Side.allCases, id: \.self) { side in
            if let roomSide = floor.side(wall.id, side),
                let room = side == .positive ? beside.positive : beside.negative
            {
                sideRow(roomSide, of: room, wall.id, side)
            }
        }
        if wall.kind == .solid {
            let measurement = floor.measurement(ofThickness: wall.id)
            row("Thickness", units.smallLength(wall.thickness), isMeasured: measurement != nil) {
                request = .init(
                    title: "Wall Thickness",
                    message: isInside
                        ? "Measure at a door, without the frame." : "Measure at a window or the front door.",
                    current: wall.thickness, scale: .small
                ) { session.measure(.thickness(wall.id), $0, on: floor.id, units: units) }
            }
            HStack {
                ForEach([Opening.Kind.door, .window, .passage], id: \.self) { kind in
                    Button {
                        var new: Opening.ID?
                        session.edit(floor.id, orSay: "There is no room left in this wall.") {
                            new = $0.add(kind, to: wall.id, at: wall.length / 2)
                            return new != nil
                        }
                        if let new { editor.select(.opening(new)) }
                    } label: {
                        Label(kind.title, systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .lineLimit(1)
                }
            }
            .buttonStyle(.bordered)
            .padding(.top, 8)
        }
        hint("Drag the wall or its corners to move it. Tap a length to enter what you measured.")
    }

    private func sideRow(_ side: RoomSide, of room: Room, _ wall: Wall.ID, _ face: Wall.Side) -> some View {
        let measurement = floor.measurement(ofSide: side)
        return row(
            "\(room.name), \(Text(Floor.position(of: side).title))", units.length(side.length),
            isMeasured: measurement != nil
        ) {
            request = .init(
                title: "Measured Length",
                message: "Measure from wall to wall in \(room.name), along the whole side.",
                current: side.length, scanned: side.length
            ) { session.measure(.side(wall, face), $0, on: floor.id, units: units) }
        }
    }

}

// MARK: Dividing

extension PlanCard {
    /// - Parameter thickness: nil where one area just goes over into the next.
    private func divide(_ room: Room, thickness: Double?) {
        var new: Room.ID?
        session.edit(floor.id, orSay: "There is no free spot for a wall in this room.") {
            new = $0.divide(room.id, name: String(localized: "New Room"), thickness: thickness)
            return new != nil
        }
        if let new, let changed = session.floor(floor.id),
            let wall = changed.rooms.first(where: { $0.id == new })?.boundary.first(where: {
                let beside = changed.roomsBeside($0.wall)
                return beside.positive?.id == room.id || beside.negative?.id == room.id
            })
        {
            editor.select(.wall(wall.wall))  // Ready to be dragged into place.
        }
    }
}

// MARK: Opening

extension PlanCard {
    @ViewBuilder private func openingCard(_ opening: Opening, in wall: Wall) -> some View {
        header(Text(opening.kind.title), symbol: opening.kind.symbol) {
            Picker(
                "Kind",
                selection: .init(
                    get: { opening.kind },
                    set: { kind in
                        update(opening) {
                            $0.kind = kind
                            if kind != .window { $0.sill = 0 }
                        }
                    })
            ) {
                ForEach([Opening.Kind.door, .window, .passage], id: \.self) {
                    Label($0.title, systemImage: $0.symbol).tag($0)
                }
            }
            .pickerStyle(.menu)
            Button("Delete", systemImage: "trash", role: .destructive) {
                session.edit(floor.id, orSay: "") {
                    $0.removeOpening(opening.id)
                    return true
                }
                editor.select(nil)
            }
        }
        sizeRow("Width", opening.width, opening) { $0.width = $1 }
        sizeRow("Height", opening.height, opening) { $0.height = $1 }
        if opening.kind == .window {
            row("Height Above Floor", units.length(opening.sill)) {
                request = .init(title: "Height Above Floor", current: opening.sill, allowsZero: true) {
                    value in
                    update(opening) { $0.sill = value }
                }
            }
        }
        if let corner = floor.cornerDistance(of: opening.id) {
            row("Distance to Corner", units.length(corner.distance)) {
                request = .init(title: "Distance to Corner", current: corner.distance, allowsZero: true) {
                    value in
                    session.edit(floor.id, orSay: "It doesn't fit there.") {
                        $0.setCornerDistance(of: opening.id, value, fromStart: corner.isFromStart)
                    }
                }
            }
        }
        row("Style", styleName(opening)) { styling = opening }
        if opening.kind == .window { WindowDressing(session: session, floor: floor, window: opening.id) }
        if opening.kind == .door {
            let style = opening.shownStyle
            let swing = floor.swing(of: opening, in: wall)
            HStack {
                if style.motion != .double {
                    Button(style.motion == .sliding ? "Slide Other Way" : "Hinges on Other Side") {
                        update(opening) {
                            $0.swing = .init(hingeAtStart: !swing.hingeAtStart, opensTo: swing.opensTo)
                        }
                    }
                }
                Button(style.motion == .sliding ? "Hang on Other Side" : "Open Other Way") {
                    update(opening) {
                        $0.swing = .init(
                            hingeAtStart: swing.hingeAtStart,
                            opensTo: swing.opensTo.opposite)
                    }
                }
            }
            .buttonStyle(.bordered)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.top, 8)
        }
        hint("Drag it along the wall to move it.")
    }

    private func styleName(_ opening: Opening) -> String {
        let style = opening.shownStyle
        return switch opening.kind {
        case .door: String(localized: style.leaf.title)
        case .window: String(AttributedString(localized: "^[\(style.sashes) part](inflect: true)").characters)
        case .passage: style.casing == nil ? String(localized: "Open") : String(localized: "Framed")
        }
    }

    private func sizeRow(
        _ title: LocalizedStringKey, _ value: Double, _ opening: Opening,
        _ set: @escaping (inout Opening, Double) -> Void
    ) -> some View {
        row(title, units.length(value)) {
            request = .init(title: title, current: value) { new in update(opening) { set(&$0, new) } }
        }
    }

    private func update(_ opening: Opening, _ change: (inout Opening) -> Void) {
        session.edit(floor.id, orSay: "That doesn't fit in this wall.") {
            $0.updateOpening(opening.id, change)
        }
    }

}

// MARK: Parts

extension PlanCard {
    private func header(
        _ title: Text, symbol: String, @ViewBuilder actions: () -> some View
    ) -> some View {
        HStack {
            Label {
                title
            } icon: {
                Image(systemName: symbol).foregroundStyle(.tint)
            }
            .font(.headline)
            .lineLimit(1)
            Spacer()
            Menu("More", systemImage: "ellipsis.circle", content: actions)
                .labelStyle(.iconOnly)
                .font(.title3)
            Button("Close", systemImage: "xmark.circle.fill") { editor.select(nil) }
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 6)
    }

    /// A value. With an action, it can be tapped to change it.
    private func row(
        _ title: LocalizedStringKey, _ value: String, isMeasured: Bool = false, action: (() -> Void)? = nil
    ) -> some View {
        Button {
            action?()
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if isMeasured {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.tint)
                        .accessibilityLabel("Measured")
                }
                Text(value).foregroundStyle(.secondary).monospacedDigit()
                if action != nil {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.subheadline)
            .padding(.vertical, 7)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(action != nil)
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
    }
}

extension Floor {
    fileprivate mutating func update(_ id: Room.ID, _ change: (inout Room) -> Void) {
        if let index = rooms.firstIndex(where: { $0.id == id }) { change(&rooms[index]) }
    }
}
