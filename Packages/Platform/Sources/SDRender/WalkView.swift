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
    private let light: LightSetting
    private let onRoomChange: (Room.ID?) -> Void
    @State private var walk = Walk()

    /// - Parameter onRoomChange: called with the room someone just walked into.
    public init(
        building: Building, items: [PlacedItem], surfaces: [RoomSurfaces], floor: Floor.ID?,
        eyeHeight: Double, light: LightSetting,
        onRoomChange: @escaping (Room.ID?) -> Void
    ) {
        self.building = building
        self.items = items
        self.surfaces = surfaces
        self.floor = floor
        self.eyeHeight = eyeHeight
        self.light = light
        self.onRoomChange = onRoomChange
    }

    public var body: some View {
        GeometryReader { geometry in
            RealityView { content in
                content.camera = .virtual
                content.add(walk.renderer.root)
                let walk = walk
                walk.subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                    MainActor.assumeIsolated { walk.step(event.deltaTime) }
                }
            }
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
        .overlay(alignment: .bottomLeading) {
            WalkingStick { walk.direction = $0 }.padding(28)
        }
        .background {
            let sky = Sky(building.sun(at: light.date, in: light.zone)).colors
            LinearGradient(
                colors: [Color(UIColor(sky.top)), Color(UIColor(sky.horizon))], startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .onChange(of: light, initial: true) { walk.light(light) }
        .onChange(of: place, initial: true) {
            walk.onRoomChange = onRoomChange
            walk.enter(building, items, surfaces, floor, eyeHeight: eyeHeight)
        }
    }

    private var place: Place {
        Place(building: building, items: items, surfaces: surfaces, floor: floor, eyeHeight: eyeHeight)
    }

    private struct Place: Equatable {
        let building: Building
        let items: [PlacedItem]
        let surfaces: [RoomSurfaces]
        let floor: Floor.ID?
        let eyeHeight: Double
    }
}

/// Moves once per frame, without SwiftUI redrawing anything.
@MainActor
private final class Walk {
    let renderer = HomeRenderer(.walkingThrough)
    var subscription: EventSubscription?
    /// Where the stick points: x to the right, y ahead.
    var direction = PlanPoint.zero
    var onRoomChange: (Room.ID?) -> Void = { _ in }
    private var walker = Walker()
    private var floor: Floor?
    private var room: Room.ID?
    private var checked: PlanPoint?
    private var setting: LightSetting?
    /// Nothing is lit yet.
    private var isNew = true

    func enter(
        _ building: Building, _ items: [PlacedItem], _ surfaces: [RoomSurfaces], _ id: Floor.ID?,
        eyeHeight: Double
    ) {
        guard let floor = building.floors.first(where: { $0.id == id }) ?? building.floors.first else {
            return
        }
        self.floor = floor
        walker.eyeHeight = eyeHeight
        walker.enter(floor, among: items)
        renderer.show(building, items, surfaces: surfaces)
        (checked, isNew) = (nil, true)
        update()
    }

    func light(_ setting: LightSetting) {
        self.setting = setting
        guard floor != nil else { return }
        light(isSudden: true)
    }

    private func light(isSudden: Bool) {
        guard let setting else { return }
        let isOutside = floor?.rooms.first { $0.id == room }?.type.isOutdoor ?? true
        renderer.light(
            setting, in: isOutside ? nil : room, at: walker.eye, isSudden: isSudden || isNew)
        isNew = false
    }

    func turn(right: Double, up: Double) {
        walker.turn(right: right, up: up)
        renderer.look(from: walker)
    }

    func step(_ seconds: Double) {
        renderer.step(seconds)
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
        let isChanged = now != room
        room = now
        if isChanged { onRoomChange(now) }
        if isChanged || isNew { light(isSudden: false) }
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
