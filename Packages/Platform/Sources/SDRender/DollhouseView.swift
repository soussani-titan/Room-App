import RealityKit
import SDCore
import SDDesign
import SDParametric
import SwiftUI

/// The home seen from outside, with the nearest walls cut away.
///
/// One finger circles, two fingers slide, pinch zooms. A tap selects furniture; then one finger on
/// it moves it, and two fingers turn it.
public struct DollhouseView: View {
    private let building: Building
    private let items: [PlacedItem]
    private let visibleFloor: Floor.ID?
    @Binding private var editor: ItemEditor
    private let onEdit: ([PlacedItem]) -> Void

    @State private var camera = OrbitCamera()
    @State private var renderer = HomeRenderer(.fromOutside)
    /// Height of the touched point while an item follows the finger.
    @State private var grabHeight: Double?
    @State private var isTurning = false

    /// How far furniture jumps to walls and other furniture, in metres.
    private static let reach = 0.12

    /// - Parameters:
    ///   - visibleFloor: shows one floor; nil shows the whole home.
    ///   - onEdit: called with the changed items when a drag ends.
    public init(
        building: Building, items: [PlacedItem], visibleFloor: Floor.ID?, editor: Binding<ItemEditor>,
        onEdit: @escaping ([PlacedItem]) -> Void
    ) {
        self.building = building
        self.items = items
        self.visibleFloor = visibleFloor
        _editor = editor
        self.onEdit = onEdit
    }

    private var floors: [Floor] { building.floors.filter { visibleFloor == nil || $0.id == visibleFloor } }

    public var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            RealityView { content in
                content.camera = .virtual
                content.add(renderer.root)
            }
            .gesture(
                SpatialTapGesture().onEnded { tap in
                    editor.tap(ray(at: tap.location, size).flatMap(renderer.item)?.place.id, in: items)
                }
            )
            .gesture(TouchPan(touches: 1...1, onChange: { drag($0, size) }))
            .gesture(
                TouchPan(
                    touches: 2...2,
                    onMove: { movement in
                        guard !isTurning else { return }
                        camera.pan(
                            right: movement.width / size.height, down: movement.height / size.height)
                    })
            )
            .gesture(PinchZoom { factor, _ in if !isTurning { camera.zoom(by: factor) } })
            .gesture(Twist { turn($0) })
            .onChange(of: visibleFloor, initial: true) { frame(size) }
            .onChange(of: size) { frame(size) }
            // Not in RealityView's closures: its setup can run late, with an outdated camera.
            .onChange(of: content, initial: true) {
                renderer.show(building, editor.shown(items), selection: editor.selection)
                renderer.look(from: camera, visibleFloor: visibleFloor)
            }
            .sensoryFeedback(.alignment, trigger: editor.snaps)
            .sensoryFeedback(.selection, trigger: editor.selection)
        }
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
        let selection: Set<PlacedItem.ID>
        let camera: OrbitCamera
        let visibleFloor: Floor.ID?
    }

    private var content: Content {
        Content(
            building: building, items: editor.shown(items), selection: editor.selection, camera: camera,
            visibleFloor: visibleFloor)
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
        switch phase {
        case .began(let point):
            grabHeight = nil
            guard !isTurning, let ray = ray(at: point, size), let hit = renderer.item(along: ray),
                let floor = building.floors.first(where: { $0.id == hit.place.item.floor })
            else { return }
            if editor.beginMove(hit.place.id, at: [hit.point.x, hit.point.z], in: floor, items) {
                grabHeight = hit.point.y
            }
        case .moved(let point, let movement):
            if let grabHeight {
                if let place = ray(at: point, size)?.meets(height: grabHeight) {
                    editor.move(to: place, reach: Self.reach)
                }
            } else {
                camera.orbit(
                    horizontal: movement.width / size.height * 4, vertical: movement.height / size.height * 3)
            }
        case .ended:
            if grabHeight != nil { finish() }
            grabHeight = nil
        case .cancelled:
            if grabHeight != nil { editor.cancel() }
            grabHeight = nil
        }
    }

    private func turn(_ phase: Twist.Phase) {
        switch phase {
        case .began:
            guard let item = items.first(where: { editor.selection.contains($0.id) }),
                let floor = building.floors.first(where: { $0.id == item.floor })
            else { return }
            isTurning = editor.beginTurn(towards: 0, in: floor, items)
            if isTurning { grabHeight = nil }
        case .turned(let angle): if isTurning { editor.turn(towards: angle, isFree: true) }
        case .ended:
            if isTurning { finish() }
            isTurning = false
        case .cancelled:
            if isTurning { editor.cancel() }
            isTurning = false
        }
    }

    private func finish() {
        let changed = editor.end()
        if !changed.isEmpty { onEdit(changed) }
    }
}
