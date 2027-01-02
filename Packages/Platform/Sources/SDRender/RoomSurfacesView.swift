import RealityKit
import SDCore
import SDParametric
import SwiftUI

/// One room seen from above, or from below to see its ceiling. A tap chooses a surface.
public struct RoomSurfacesView: View {
    private let floor: Floor
    private let room: Room
    private let items: [PlacedItem]
    private let surfaces: [RoomSurfaces]
    private let chosen: RoomSurface.Place?
    private let onChoose: (RoomSurface.Place) -> Void

    @State private var camera = OrbitCamera()
    @State private var renderer = HomeRenderer(.fromOutside)

    /// - Parameter chosen: gets a frame around it.
    public init(
        _ floor: Floor, _ room: Room, items: [PlacedItem], surfaces: [RoomSurfaces],
        chosen: RoomSurface.Place?, onChoose: @escaping (RoomSurface.Place) -> Void
    ) {
        self.floor = floor
        self.room = room
        self.items = items
        self.surfaces = surfaces
        self.chosen = chosen
        self.onChoose = onChoose
    }

    private struct Content: Equatable {
        let floor: Floor
        let items: [PlacedItem]
        let surfaces: [RoomSurfaces]
        let chosen: RoomSurface.Place?
        let camera: OrbitCamera
    }

    private struct Framing: Equatable {
        let room: Room.ID
        let size: CGSize
        let looksUp: Bool
    }

    public var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            RealityView { content in
                content.camera = .virtual
                content.add(renderer.root)
            }
            .gesture(
                SpatialTapGesture().onEnded { tap in
                    guard size.width > 0, size.height > 0 else { return }
                    let ray = camera.ray(
                        through: [tap.location.x / size.width * 2 - 1, 1 - tap.location.y / size.height * 2],
                        aspect: size.width / size.height)
                    if let surface = renderer.surface(along: ray), surface.room == room.id {
                        onChoose(surface.place)
                    }
                }
            )
            .gesture(
                TouchPan(
                    touches: 1...1,
                    onMove: { movement in
                        camera.orbit(
                            horizontal: movement.width / size.height * 3,
                            vertical: movement.height / size.height * 2)
                    })
            )
            .gesture(PinchZoom { factor, _ in camera.zoom(by: factor) })
            .onChange(
                of: Framing(room: room.id, size: size, looksUp: chosen == .ceiling), initial: true
            ) {
                guard size.height > 0 else { return }
                camera.frame([floor], aspect: size.width / size.height, looksUp: chosen == .ceiling)
            }
            .onChange(
                of: Content(floor: floor, items: items, surfaces: surfaces, chosen: chosen, camera: camera),
                initial: true
            ) {
                // Seen from below, furniture would be in front of the ceiling.
                renderer.show(
                    Building(floors: [floor]), camera.looksUp ? [] : items, surfaces: surfaces,
                    framed: chosen.map { .init(room: room.id, place: $0) })
                renderer.look(from: camera, visibleFloor: floor.id)
            }
        }
        .background(Color(.secondarySystemBackground))
        .accessibilityElement()
        .accessibilityLabel("3D view of the room")
        .accessibilityIdentifier("room-surfaces")
    }
}
