import SDCatalog
import SDCore
import SDDesign
import SDPlan2D
import SDUIKit
import SwiftUI

/// The floor plan: slide, zoom, select, and drag what is selected.
public struct PlanCanvas: View {
    public struct Options: Equatable {
        /// Shows sizes after plaster, tiles and screed are on.
        public var finished = false
        public var showsDimensions = true
        public var showsFurniture = true
        /// Sockets, switches, lights and pipes.
        public var showsConnections = true
        public init() {}
    }

    private let floor: Floor
    @Binding private var editor: PlanEditor
    private let options: Options
    private let underlay: Floor?
    private let margins: EdgeInsets
    private let onEdit: (Floor) -> Void
    private let items: [PlacedItem]
    @Binding private var itemEditor: ItemEditor
    private let onEditItems: ([PlacedItem]) -> Void
    private let findings: [Finding]
    private let surfaces: [RoomSurfaces]
    private let wells: [StairWell]

    @Environment(\.units) private var units
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @State private var viewport = PlanViewport()
    @State private var isDragging = false
    @State private var itemDrag: ItemDrag?

    private enum ItemDrag {
        case move
        /// Around a point, by the handle or with two fingers.
        case turn(around: PlanPoint)
        case twist
    }

    /// How far off a finger may be, in points.
    private static let reach = 22.0
    /// The symbols of sockets and pipes stand close together.
    private static let symbolReach = 14.0

    /// - Parameter underlay: the floor below, shown faintly.
    /// - Parameter margins: space taken by controls. The plan is centred in the rest.
    /// - Parameter findings: places to mark.
    /// - Parameter onEdit: called with the changed floor when a drag ends.
    /// - Parameter onEditItems: the same for furniture.
    public init(
        floor: Floor, editor: Binding<PlanEditor>, options: Options, underlay: Floor? = nil,
        margins: EdgeInsets, onEdit: @escaping (Floor) -> Void, items: [PlacedItem],
        itemEditor: Binding<ItemEditor>, findings: [Finding] = [], surfaces: [RoomSurfaces] = [],
        wells: [StairWell] = [], onEditItems: @escaping ([PlacedItem]) -> Void
    ) {
        self.floor = floor
        _editor = editor
        self.options = options
        self.underlay = underlay
        self.margins = margins
        self.onEdit = onEdit
        self.items = items.filter { item in
            item.floor == floor.id && !item.isHidden
                && (item.isConnection ? options.showsConnections : options.showsFurniture)
        }
        _itemEditor = itemEditor
        self.onEditItems = onEditItems
        self.findings = findings
        self.surfaces = surfaces
        self.wells = wells
    }

    private func planOptions(_ shown: Floor) -> FloorPlan.Options {
        var result = FloorPlan.Options(
            scale: viewport.scale, units: units, finished: options.finished,
            showsDimensions: options.showsDimensions)
        result.underlay = underlay
        result.items = itemEditor.shown(items)
        // Where there is furniture, there is a design, with its ceilings.
        if options.showsFurniture {
            result.lowered = shown.loweredShapes(surfaces)
            result.wells = wells
        }
        return result
    }

    private var surface: SurfaceState { options.finished ? .finished : .raw }

    public var body: some View {
        GeometryReader { geometry in
            let shown = editor.preview ?? floor
            let plan = FloorPlan.drawing(of: shown, planOptions(shown))
            let marks = editor.marks(in: shown, units: units)
            let itemMarks = itemEditor.marks(for: items, in: shown, scale: viewport.scale, units: units)
            let places = findings.drawing(on: shown.id)
            let view = viewport
            Canvas { context, _ in
                for item in plan.items + places.items + marks.items + itemMarks.items {
                    context.draw(item.shape, view)
                }
            }
            .contentShape(.rect)
            .gesture(
                SpatialTapGesture().onEnded { tap(at: view.toPlan(PlanPoint($0.location))) }
            )
            .gesture(TouchPan(touches: 1...1, onChange: { drag($0) }))
            .gesture(
                TouchPan(
                    touches: 2...2,
                    onMove: {
                        if itemDrag == nil { viewport.pan(by: [Double($0.width), Double($0.height)]) }
                    })
            )
            .gesture(
                PinchZoom { factor, point in
                    if itemDrag == nil { viewport.zoom(by: factor, around: PlanPoint(point)) }
                }
            )
            .gesture(Twist { twist($0) })
            .overlay { accessibilityElements(shown) }
            .onChange(of: Fit(floor: floor.id, size: geometry.size), initial: true) {
                viewport.fit(
                    floor, in: PlanPoint(x: geometry.size.width, y: geometry.size.height),
                    margins: edges)
            }
            .onChange(
                of: Reveal(
                    selection: editor.selection, items: itemEditor.selection, bottom: margins.bottom)
            ) {
                if !isDragging, itemDrag == nil, let point = selectedPoint {
                    withAnimation(isCalm ? nil : .default) { viewport.reveal(point, margins: edges) }
                }
            }
            .sensoryFeedback(.alignment, trigger: editor.snaps + itemEditor.snaps)
            .sensoryFeedback(.selection, trigger: editor.selection)
            .sensoryFeedback(.selection, trigger: itemEditor.selection)
        }
        .background(Color(.systemBackground))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan")
    }

    private struct Fit: Equatable {
        let floor: Floor.ID
        let size: CGSize
    }

    private struct Reveal: Equatable {
        let selection: PlanEditor.Selection?
        let items: Set<PlacedItem.ID>
        let bottom: CGFloat
    }

    private var edges: (PlanPoint, PlanPoint) {
        (
            PlanPoint(x: Double(margins.leading), y: Double(margins.top)),
            PlanPoint(x: Double(margins.trailing), y: Double(margins.bottom))
        )
    }

    private var selectedPoint: PlanPoint? {
        if let selection = editor.selection { return middle(of: selection) }
        return items.first { itemEditor.selection.contains($0.id) }?.position
    }

    private func middle(of selection: PlanEditor.Selection) -> PlanPoint? {
        switch selection {
        case .room(let id):
            floor.rooms.first { $0.id == id }.map { PlanGeometry.labelPoint(in: floor.outline(of: $0)) }
        case .wall(let id): floor.wall(id).map { ($0.start + $0.end) / 2 }
        case .opening(let id):
            floor.wall(containing: id).flatMap { wall in
                floor.opening(id).map { wall.start + wall.direction * $0.center }
            }
        }
    }

    private var reach: Double { Self.reach / viewport.scale }

    // MARK: Touches

    private func tap(at point: PlanPoint) {
        guard editor.tool == .select else {
            editor.tap(at: point, in: floor, surface: surface, reach: reach)
            return
        }
        if let room = touchedName(at: point), !itemEditor.selectsMore {
            itemEditor.select([])
            editor.select(.room(room.id))
        } else if let item = touchedItem(at: point) {
            editor.select(nil)
            itemEditor.tap(item.id, in: items)
        } else if !itemEditor.selectsMore {
            itemEditor.select([])
            editor.tap(at: point, in: floor, surface: surface, reach: reach)
        }
    }

    /// The room whose name was touched. That selects it even when furniture covers the floor.
    private func touchedName(at point: PlanPoint) -> Room? {
        guard !items.isEmpty else { return nil }
        return floor.rooms.first { room in
            let away = (point - PlanGeometry.labelPoint(in: floor.outline(of: room))) * viewport.scale
            return abs(away.x) < 32 && abs(away.y) < 15
        }
    }

    /// Furniture wins inside its outline. Just beside it, a wall is more likely what was meant.
    private func touchedItem(at point: PlanPoint) -> PlacedItem? {
        if let item = symbols(of: items).item(at: point, reach: Self.symbolReach / viewport.scale) {
            return item
        }
        let pipes = items.first { item in
            item.connection == .floorHeating && item.contains(point)
                && !item.contains(point, margin: -2 * reach)
        }
        let items = items.furniture
        if let item = items.item(at: point, on: floor.id) { return item }
        switch PlanHit.find(at: point, in: floor, reach: reach) {
        case .wall, .opening: return nil
        // In the middle of the room, a tap means the room, and not the heating under it.
        case .room, nil: return items.item(at: point, on: floor.id, reach: reach) ?? pipes
        }
    }

    private func symbols(of items: [PlacedItem]) -> ConnectionPlan {
        ConnectionPlan(items, scale: viewport.scale)
    }

    private func beginItemDrag(at point: PlanPoint) -> ItemDrag? {
        guard editor.tool == .select, !itemEditor.selection.isEmpty else { return nil }
        if let handle = itemEditor.handle(for: items, scale: viewport.scale),
            (handle - point).length < reach
        {
            let chosen = items.filter { itemEditor.selection.contains($0.id) }
            guard let bounds = PlanGeometry.bounds(chosen.flatMap(\.footprint)) else { return nil }
            let middle = (bounds.min + bounds.max) / 2
            let angle = atan2(point.y - middle.y, point.x - middle.x)
            return itemEditor.beginTurn(towards: angle, in: floor, items) ? .turn(around: middle) : nil
        }
        let own = items.filter { itemEditor.selection.contains($0.id) }
        // Symbols have their places among all of them.
        let symbol = symbols(of: items).item(at: point, reach: reach)
        let touched = symbol.flatMap { own.contains($0) ? $0 : nil }
        guard let item = touched ?? own.item(at: point, on: floor.id, reach: reach) else { return nil }
        return itemEditor.beginMove(item.id, at: point, in: floor, items) ? .move : nil
    }

    private func finishItemDrag() {
        let changed = itemEditor.end()
        if !changed.isEmpty { onEditItems(changed) }
        itemDrag = nil
    }

    private func twist(_ phase: Twist.Phase) {
        switch phase {
        case .began:
            if itemDrag == nil, itemEditor.beginTurn(towards: 0, in: floor, items) { itemDrag = .twist }
        case .turned(let angle): if case .twist = itemDrag { itemEditor.turn(towards: angle, isFree: true) }
        case .ended: if case .twist = itemDrag { finishItemDrag() }
        case .cancelled:
            guard case .twist = itemDrag else { return }
            itemEditor.cancel()
            itemDrag = nil
        }
    }

    private func drag(_ phase: TouchPan.Phase) {
        switch phase {
        case .began(let point):
            let place = viewport.toPlan(PlanPoint(point))
            itemDrag = beginItemDrag(at: place)
            isDragging = itemDrag == nil && editor.beginDrag(at: place, in: floor, reach: reach)
        case .moved(let point, let movement):
            let place = viewport.toPlan(PlanPoint(point))
            switch itemDrag {
            case .move: itemEditor.move(to: place, reach: min(reach / 2, 0.15))
            case .turn(let middle):
                itemEditor.turn(towards: atan2(place.y - middle.y, place.x - middle.x))
            case .twist: break
            case nil:
                if isDragging {
                    editor.moveDrag(to: place, in: floor, surface: surface, reach: reach)
                } else {
                    viewport.pan(by: [Double(movement.width), Double(movement.height)])
                }
            }
        case .ended:
            if itemDrag != nil { finishItemDrag() }
            if isDragging, let changed = editor.endDrag(in: floor) { onEdit(changed) }
            isDragging = false
        case .cancelled:
            if itemDrag != nil { itemEditor.cancel() }
            itemDrag = nil
            editor.cancelDrag()
            isDragging = false
        }
    }

    // MARK: Accessibility

    /// A canvas is one picture to VoiceOver, so rooms, walls and openings get invisible stand-ins.
    private func accessibilityElements(_ floor: Floor) -> some View {
        ZStack {
            ForEach(floor.rooms) { room in
                element(
                    "\(room.name), \(units.area(floor.area(of: room)))", .room(room.id),
                    at: PlanGeometry.labelPoint(in: floor.outline(of: room)))
            }
            ForEach(floor.walls) { wall in
                element(
                    "Wall, \(units.length(wall.length))", .wall(wall.id), at: Self.freeSpot(on: wall))
                ForEach(wall.openings) { opening in
                    element(
                        "\(Text(opening.kind.title)), \(units.length(opening.width))", .opening(opening.id),
                        at: wall.start + wall.direction * opening.center)
                }
            }
            ForEach(symbols(of: itemEditor.shown(items)).symbols, id: \.item.id) { symbol in
                let item = symbol.item
                element(
                    "\(item.name), \(units.smallLength(item.middleHeight)) above the floor",
                    isSelected: itemEditor.selection.contains(item.id), at: symbol.center
                ) {
                    editor.select(nil)
                    itemEditor.tap(item.id, in: items)
                }
            }
            ForEach(itemEditor.shown(items).furniture) { item in
                element(
                    "\(item.name), \(units.length(item.size.x)) by \(units.length(item.size.z))",
                    isSelected: itemEditor.selection.contains(item.id), at: item.position
                ) {
                    editor.select(nil)
                    itemEditor.tap(item.id, in: items)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func element(
        _ label: LocalizedStringKey, _ selection: PlanEditor.Selection, at point: PlanPoint
    ) -> some View {
        element(label, isSelected: editor.selection == selection, at: point) {
            itemEditor.select([])
            editor.select(selection)
        }
    }

    private func element(
        _ label: LocalizedStringKey, isSelected: Bool, at point: PlanPoint, action: @escaping () -> Void
    ) -> some View {
        let place = viewport.toScreen(point)
        return Color.clear
            .frame(width: 30, height: 30)
            .accessibilityElement()
            .accessibilityLabel(Text(label))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
            .position(x: place.x, y: place.y)
    }

    /// The middle of the longest stretch of wall without an opening.
    private static func freeSpot(on wall: Wall) -> PlanPoint {
        var (best, width, from) = (wall.length / 2, 0.0, 0.0)
        let stops =
            wall.openings.map(\.range).sorted { $0.lowerBound < $1.lowerBound }
            + [wall.length...wall.length]
        for stop in stops {
            if stop.lowerBound - from > width {
                (best, width) = ((from + stop.lowerBound) / 2, stop.lowerBound - from)
            }
            from = stop.upperBound
        }
        return wall.start + wall.direction * best
    }
}

extension PlanPoint {
    fileprivate init(_ point: CGPoint) { self.init(x: point.x, y: point.y) }
}
