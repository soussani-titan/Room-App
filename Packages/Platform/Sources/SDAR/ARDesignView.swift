import SDCore
import SDDesign
import SDRender
import SwiftUI

/// The camera picture with the design in it. A tap selects furniture; then one finger moves it
/// and two fingers turn it.
public struct ARDesignView: View {
    private let controller: ARController
    private let floor: Floor
    private let items: [PlacedItem]
    private let surfaces: [RoomSurfaces]
    private let look: RealityLook
    @Binding private var editor: ItemEditor
    private let onEdit: ([PlacedItem]) -> Void
    @State private var touches = ItemTouches()

    public init(
        controller: ARController, floor: Floor, items: [PlacedItem], surfaces: [RoomSurfaces],
        look: RealityLook,
        editor: Binding<ItemEditor>, onEdit: @escaping ([PlacedItem]) -> Void
    ) {
        self.controller = controller
        self.floor = floor
        self.items = items
        self.surfaces = surfaces
        self.look = look
        _editor = editor
        self.onEdit = onEdit
    }

    private var canEdit: Bool {
        controller.guide.phase == .placed && !controller.isMeasuring && look != .edges
    }

    public var body: some View {
        CameraPicture(view: controller.driver.view)
            .gesture(
                SpatialTapGesture().onEnded { tap in
                    guard canEdit else { return }
                    editor.tap(
                        controller.ray(at: tap.location).flatMap(controller.overlay.item)?.place.id, in: items
                    )
                }
            )
            .gesture(
                TouchPan(touches: 1...1) { phase in
                    guard canEdit else { return }
                    save(
                        touches.drag(
                            phase, &editor, in: [floor], items, ray: controller.ray(at:),
                            hit: controller.overlay.item))
                }
            )
            .gesture(
                Twist { phase in
                    if canEdit { save(touches.turn(phase, &editor, in: [floor], items)) }
                }
            )
            .onChange(of: content, initial: true) {
                controller.showsFinish = look == .finished
                controller.overlay.show(
                    floor, editor.shown(items), surfaces, look, selection: editor.selection)
            }
            .sensoryFeedback(.alignment, trigger: editor.snaps)
            .sensoryFeedback(.selection, trigger: editor.selection)
            .accessibilityElement()
            .accessibilityLabel("Camera view with your design")
            .accessibilityIdentifier("ar-view")
    }

    private struct Content: Equatable {
        let floor: Floor
        let items: [PlacedItem]
        let surfaces: [RoomSurfaces]
        let selection: Set<PlacedItem.ID>
        let look: RealityLook
    }

    private var content: Content {
        Content(
            floor: floor, items: editor.shown(items), surfaces: surfaces, selection: editor.selection,
            look: look)
    }

    private func save(_ outcome: ItemTouches.Outcome?) {
        controller.isBusy = touches.isBusy
        if case .changed(let items)? = outcome, !items.isEmpty { onEdit(items) }
    }
}

struct CameraPicture: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ view: UIView, context: Context) {}
}
