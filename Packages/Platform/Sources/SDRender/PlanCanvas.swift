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
        public init() {}
    }

    private let floor: Floor
    @Binding private var editor: PlanEditor
    private let options: Options
    private let underlay: Floor?
    private let margins: EdgeInsets
    private let onEdit: (Floor) -> Void

    @Environment(\.units) private var units
    @State private var viewport = PlanViewport()
    @State private var isDragging = false

    /// How far off a finger may be, in points.
    private static let reach = 22.0

    /// - Parameter underlay: the floor below, shown faintly.
    /// - Parameter margins: space taken by controls. The plan is centred in the rest.
    /// - Parameter onEdit: called with the changed floor when a drag ends.
    public init(
        floor: Floor, editor: Binding<PlanEditor>, options: Options, underlay: Floor? = nil,
        margins: EdgeInsets,
        onEdit: @escaping (Floor) -> Void
    ) {
        self.floor = floor
        _editor = editor
        self.options = options
        self.underlay = underlay
        self.margins = margins
        self.onEdit = onEdit
    }

    private var planOptions: FloorPlan.Options {
        var result = FloorPlan.Options(
            scale: viewport.scale, units: units, finished: options.finished,
            showsDimensions: options.showsDimensions)
        result.underlay = underlay
        return result
    }

    private var surface: SurfaceState { options.finished ? .finished : .raw }

    public var body: some View {
        GeometryReader { geometry in
            let shown = editor.preview ?? floor
            let plan = FloorPlan.drawing(of: shown, planOptions)
            let marks = editor.marks(in: shown, units: units)
            let view = viewport
            Canvas { context, _ in
                for item in plan.items + marks.items { context.draw(item.shape, view) }
            }
            .contentShape(.rect)
            .gesture(
                SpatialTapGesture().onEnded { tap in
                    editor.tap(
                        at: view.toPlan(PlanPoint(tap.location)), in: floor, surface: surface, reach: reach)
                }
            )
            .gesture(TouchPan(touches: 1...1, onChange: { drag($0) }))
            .gesture(
                TouchPan(
                    touches: 2...2,
                    onMove: { viewport.pan(by: [Double($0.width), Double($0.height)]) })
            )
            .gesture(PinchZoom { factor, point in viewport.zoom(by: factor, around: PlanPoint(point)) })
            .overlay { accessibilityElements(shown) }
            .onChange(of: Fit(floor: floor.id, size: geometry.size), initial: true) {
                viewport.fit(
                    floor, in: PlanPoint(x: geometry.size.width, y: geometry.size.height),
                    margins: edges)
            }
            .onChange(of: Reveal(selection: editor.selection, bottom: margins.bottom)) {
                if let selection = editor.selection, !isDragging, let point = middle(of: selection) {
                    withAnimation { viewport.reveal(point, margins: edges) }
                }
            }
            .sensoryFeedback(.alignment, trigger: editor.snaps)
            .sensoryFeedback(.selection, trigger: editor.selection)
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
        let bottom: CGFloat
    }

    private var edges: (PlanPoint, PlanPoint) {
        (
            PlanPoint(x: Double(margins.leading), y: Double(margins.top)),
            PlanPoint(x: Double(margins.trailing), y: Double(margins.bottom))
        )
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

    private func drag(_ phase: TouchPan.Phase) {
        switch phase {
        case .began(let point):
            isDragging = editor.beginDrag(at: viewport.toPlan(PlanPoint(point)), in: floor, reach: reach)
        case .moved(let point, let movement):
            if isDragging {
                editor.moveDrag(
                    to: viewport.toPlan(PlanPoint(point)), in: floor, surface: surface, reach: reach)
            } else {
                viewport.pan(by: [Double(movement.width), Double(movement.height)])
            }
        case .ended:
            if isDragging, let changed = editor.endDrag(in: floor) { onEdit(changed) }
            isDragging = false
        case .cancelled:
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
        }
        .allowsHitTesting(false)
    }

    private func element(
        _ label: LocalizedStringKey, _ selection: PlanEditor.Selection, at point: PlanPoint
    ) -> some View {
        let place = viewport.toScreen(point)
        return Color.clear
            .frame(width: 30, height: 30)
            .accessibilityElement()
            .accessibilityLabel(Text(label))
            .accessibilityAddTraits(editor.selection == selection ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { editor.select(selection) }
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
