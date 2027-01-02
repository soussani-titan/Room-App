import RealityKit
import SDCore
import SDDesign
import SDDiagnostics
import SDParametric
import SwiftUI

/// The home seen from outside, with the nearest walls cut away.
///
/// One finger circles, two fingers slide, pinch zooms. A tap selects furniture; then one finger on
/// it moves it, and two fingers turn it.
public struct DollhouseView: View {
    private let building: Building
    private let items: [PlacedItem]
    private let surfaces: [RoomSurfaces]
    private let visibleFloor: Floor.ID?
    @Binding private var editor: ItemEditor
    private let onEdit: ([PlacedItem]) -> Void
    private let ruler: Binding<SpaceRuler>?
    private let findings: [Finding]
    private let isCovered: Bool

    @State private var rulerOverlay = RulerOverlay()
    @State private var camera = OrbitCamera()
    @State private var renderer = HomeRenderer(.fromOutside)
    @State private var touches = ItemTouches()
    @State private var watch = Watch()

    /// Measures the speed.
    @MainActor private final class Watch {
        let meter = FrameMeter("3D view")
        var subscription: EventSubscription?
    }

    /// - Parameters:
    ///   - visibleFloor: shows one floor; nil shows the whole home.
    ///   - ruler: set while measuring. Then taps set its ends instead of selecting furniture.
    ///   - findings: places to mark on the floor.
    ///   - isCovered: a screen with the camera is in front. A virtual camera behind it can leave it
    ///     without a picture, so this view goes until the screen is closed.
    ///   - onEdit: called with the changed items when a drag ends.
    public init(
        building: Building, items: [PlacedItem], surfaces: [RoomSurfaces], visibleFloor: Floor.ID?,
        editor: Binding<ItemEditor>, ruler: Binding<SpaceRuler>? = nil,
        findings: [Finding] = [], isCovered: Bool = false,
        onEdit: @escaping ([PlacedItem]) -> Void
    ) {
        self.building = building
        self.items = items
        self.surfaces = surfaces
        self.visibleFloor = visibleFloor
        _editor = editor
        self.ruler = ruler
        self.findings = findings.filter { visibleFloor == nil || $0.floor == visibleFloor }
        self.isCovered = isCovered
        self.onEdit = onEdit
    }

    private var floors: [Floor] { building.floors.filter { visibleFloor == nil || $0.id == visibleFloor } }

    public var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Color.clear.contentShape(.rect)
                if !isCovered {
                    RealityView { content in
                        content.camera = .virtual
                        content.add(renderer.root)
                        content.add(rulerOverlay.root)
                        let meter = watch.meter
                        watch.subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                            MainActor.assumeIsolated { meter.add(event.deltaTime) }
                        }
                    }
                }
            }
            .gesture(
                SpatialTapGesture().onEnded { tap in
                    if let ruler {
                        if let point = ray(at: tap.location, size).flatMap(renderer.point) {
                            ruler.wrappedValue.add(point)
                        }
                        return
                    }
                    editor.tap(ray(at: tap.location, size).flatMap(renderer.item)?.place.id, in: items)
                }
            )
            .gesture(TouchPan(touches: 1...1, onChange: { drag($0, size) }))
            .gesture(
                TouchPan(
                    touches: 2...2,
                    onMove: { movement in
                        guard !touches.isTurning else { return }
                        camera.pan(
                            right: movement.width / size.height, down: movement.height / size.height)
                    })
            )
            .gesture(PinchZoom { factor, _ in if !touches.isTurning { camera.zoom(by: factor) } })
            .gesture(Twist { turn($0) })
            .onChange(of: visibleFloor, initial: true) { frame(size) }
            .onChange(of: size) { frame(size) }
            // Not in RealityView's closures: its setup can run late, with an outdated camera.
            .onChange(of: content, initial: true) {
                renderer.show(
                    building, editor.shown(items), surfaces: surfaces, selection: editor.selection,
                    wrong: editor.inTheWay(items, in: building.floors))
                renderer.mark(findings, in: building)
                renderer.look(from: camera, visibleFloor: visibleFloor)
            }
            .onChange(of: camera) { renderer.look(from: camera, visibleFloor: visibleFloor) }
            .onChange(of: ruler?.wrappedValue) {
                let ruler = ruler?.wrappedValue
                // One end alone is a dot.
                rulerOverlay.show(
                    from: ruler?.start, to: ruler?.end ?? ruler?.start.map { $0 + [0, 0.001, 0] })
            }
            .sensoryFeedback(.impact, trigger: ruler?.wrappedValue)
            .sensoryFeedback(.alignment, trigger: editor.snaps)
            .sensoryFeedback(.selection, trigger: editor.selection)
        }
        .onDisappear { watch.meter.finish() }
        .onChange(of: isCovered) { if isCovered { watch.meter.finish() } }
        .background {
            LinearGradient(
                colors: [Color(.systemBackground), Color(.secondarySystemBackground)], startPoint: .top,
                endPoint: .bottom)
        }
        .accessibilityElement()
        .accessibilityLabel("3D view of your home")
        .accessibilityIdentifier("dollhouse")
    }

    private struct Content: Equatable {
        let building: Building
        let items: [PlacedItem]
        let surfaces: [RoomSurfaces]
        let selection: Set<PlacedItem.ID>
        let visibleFloor: Floor.ID?
        let findings: [Finding]
    }

    private var content: Content {
        Content(
            building: building, items: editor.shown(items), surfaces: surfaces,
            selection: editor.selection, visibleFloor: visibleFloor, findings: findings)
    }

    private func frame(_ size: CGSize) {
        guard size.height > 0 else { return }
        camera.frame(floors, aspect: size.width / size.height)
    }

    // MARK: Touches

    private func ray(at point: CGPoint, _ size: CGSize) -> Ray? {
        guard size.width > 0, size.height > 0 else { return nil }
        return camera.ray(
            through: [point.x / size.width * 2 - 1, 1 - point.y / size.height * 2],
            aspect: size.width / size.height)
    }

    private func drag(_ phase: TouchPan.Phase, _ size: CGSize) {
        let outcome = touches.drag(
            phase, &editor, in: building.floors, items, ray: { ray(at: $0, size) }, hit: renderer.item)
        if case .elsewhere(let movement)? = outcome {
            camera.orbit(
                horizontal: movement.width / size.height * 4, vertical: movement.height / size.height * 3)
        }
        save(outcome)
    }

    private func turn(_ phase: Twist.Phase) {
        save(touches.turn(phase, &editor, in: building.floors, items))
    }

    private func save(_ outcome: ItemTouches.Outcome?) {
        if case .changed(let items)? = outcome, !items.isEmpty { onEdit(items) }
    }
}
