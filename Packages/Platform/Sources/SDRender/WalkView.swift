import RealityKit
import SDCore
import SDParametric
import SwiftUI

/// The home seen by someone walking through it. The stick walks, a finger anywhere else looks
/// around.
public struct WalkView: View {
    private let building: Building
    private let items: [PlacedItem]
    private let surfaces: [RoomSurfaces]
    private let floor: Floor.ID?
    private let eyeHeight: Double
    private let onRoomChange: (Room.ID?) -> Void
    @State private var walk = Walk()
    @State private var attempt = 0
    @State private var note = "-"

    /// - Parameter onRoomChange: called with the room someone just walked into.
    public init(
        building: Building, items: [PlacedItem], surfaces: [RoomSurfaces], floor: Floor.ID?,
        eyeHeight: Double,
        onRoomChange: @escaping (Room.ID?) -> Void
    ) {
        self.building = building
        self.items = items
        self.surfaces = surfaces
        self.floor = floor
        self.eyeHeight = eyeHeight
        self.onRoomChange = onRoomChange
    }

    public var body: some View {
        GeometryReader { geometry in
            RealityView { content in
                content.camera = .virtual
                content.add(walk.renderer.root)
                let walk = walk
                walk.makes += 1
                // Not held by its own subscription, or the home would stay in memory for good.
                walk.subscription = content.subscribe(to: SceneEvents.Update.self) { [weak walk] event in
                    MainActor.assumeIsolated {
                        walk?.updates += 1
                        walk?.step(event.deltaTime)
                    }
                }
            }
            .id(attempt)
            .gesture(
                TouchPan(
                    touches: 1...1,
                    onMove: { movement in
                        // The home follows the finger, as if it were held.
                        walk.turn(
                            right: -movement.width / geometry.size.height * 2.2,
                            up: movement.height / geometry.size.height * 1.6)
                    })
            )
            .accessibilityElement()
            .accessibilityLabel("View from inside your home")
            .accessibilityIdentifier("walkthrough")
            .accessibilityAction(named: "Step Ahead") { walk.take(step: 0.5) }
            .accessibilityAction(named: "Turn Left") { walk.turn(right: -.pi / 4, up: 0) }
            .accessibilityAction(named: "Turn Right") { walk.turn(right: .pi / 4, up: 0) }
        }
        .ignoresSafeArea()
        .overlay(alignment: .center) {
            VStack {
                Text(note).font(.caption2).accessibilityIdentifier("probe-note")
                Button("PNote") { note = walk.describe() }
                Button("PCam") { walk.renderer.renewCamera() }
                Button("PToggle") {
                    walk.renderer.toggle(false)
                    Task {
                        try? await Task.sleep(for: .seconds(1))
                        walk.renderer.toggle(true)
                    }
                }
                Button("PNew") {
                    walk = Walk()
                    attempt += 1
                    walk.onRoomChange = onRoomChange
                    walk.enter(building, items, surfaces, floor, eyeHeight: eyeHeight)
                }
                Button("PTurn") { walk.turn(right: 0.3, up: 0) }
            }
            .font(.caption2)
            .offset(x: 120, y: 150)
        }
        .overlay(alignment: .bottomLeading) {
            WalkingStick { walk.direction = $0 }.padding(28)
        }
        .background {
            LinearGradient(
                colors: [
                    Color(red: 0.62, green: 0.76, blue: 0.9), Color(red: 0.88, green: 0.92, blue: 0.95),
                ], startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .onChange(of: Place(building: building, floor: floor, eyeHeight: eyeHeight), initial: true) {
            walk.onRoomChange = onRoomChange
            walk.enter(building, items, surfaces, floor, eyeHeight: eyeHeight)
        }
    }

    private struct Place: Equatable {
        let building: Building
        let floor: Floor.ID?
        let eyeHeight: Double
    }
}

/// Moves once per frame, without SwiftUI redrawing anything.
@MainActor
private final class Walk {
    let renderer = HomeRenderer(.walkingThrough)
    var subscription: EventSubscription?
    var makes = 0
    var updates = 0
    func describe() -> String {
        func count(_ entity: Entity) -> Int { entity.children.reduce(1) { $0 + count($1) } }
        func cameras(_ entity: Entity) -> Int {
            entity.children.reduce(entity.components.has(PerspectiveCameraComponent.self) ? 1 : 0) {
                $0 + cameras($1)
            }
        }
        let root = renderer.root
        return "makes \(makes) updates \(updates) scene \(root.scene != nil) active \(root.isActive) "
            + "entities \(count(root)) cameras \(cameras(root)) " + renderer.describeCamera()
    }
    /// Where the stick points: x to the right, y ahead.
    var direction = PlanPoint.zero
    var onRoomChange: (Room.ID?) -> Void = { _ in }
    private var walker = Walker()
    private var floor: Floor?
    private var room: Room.ID?
    private var checked: PlanPoint?

    func enter(
        _ building: Building, _ items: [PlacedItem], _ surfaces: [RoomSurfaces], _ id: Floor.ID?,
        eyeHeight: Double
    ) {
        guard let floor = building.floors.first(where: { $0.id == id }) ?? building.floors.first else {
            return
        }
        self.floor = floor
        walker.eyeHeight = eyeHeight
        walker.enter(floor)
        renderer.show(building, items, surfaces: surfaces)
        checked = nil
        update()
    }

    func turn(right: Double, up: Double) {
        walker.turn(right: right, up: up)
        renderer.look(from: walker)
    }

    func step(_ seconds: Double) {
        guard direction != .zero else { return }
        walker.walk(direction, seconds: seconds)
        update()
    }

    func take(step length: Double) {
        for _ in 0..<5 { walker.walk([0, 1], seconds: length / Walker.speed / 5) }
        update()
    }

    private func update() {
        renderer.look(from: walker)
        if let checked, (checked - walker.position).length < 0.1 { return }
        checked = walker.position
        let now = floor?.rooms.first { room in
            floor.map { PlanGeometry.contains($0.outline(of: room, .centerline), walker.position) } ?? false
        }?.id
        if now != room {
            room = now
            onRoomChange(now)
        }
    }
}

private struct WalkingStick: View {
    let onChange: (PlanPoint) -> Void
    /// Resets itself, also when a call or an alert interrupts the touch.
    @GestureState private var offset = CGSize.zero

    private static let reach = 42.0

    var body: some View {
        Circle()
            .fill(.ultraThinMaterial)
            .overlay { Circle().strokeBorder(.white.opacity(0.5)) }
            .frame(width: 124, height: 124)
            .overlay {
                Circle().fill(.white.opacity(0.9)).shadow(radius: 3).frame(width: 52, height: 52)
                    .offset(offset)
            }
            .contentShape(.circle)
            .gesture(
                DragGesture(minimumDistance: 0).updating($offset) { drag, offset, _ in
                    let move = PlanPoint(x: drag.translation.width, y: drag.translation.height)
                    let length = min(move.length, Self.reach)
                    let point = move.normalized * length
                    offset = CGSize(width: point.x, height: point.y)
                }
            )
            .onChange(of: offset) {
                onChange([Double(offset.width) / Self.reach, -Double(offset.height) / Self.reach])
            }
            .onDisappear { onChange(.zero) }
            .accessibilityElement()
            .accessibilityLabel("Walk")
            .accessibilityHint("Drag to walk")
            .accessibilityIdentifier("walking-stick")
    }
}
