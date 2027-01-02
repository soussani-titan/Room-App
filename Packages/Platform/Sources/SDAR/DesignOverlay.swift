import RealityKit
import SDCore
import SDParametric
import SDRender
import UIKit

/// How much of the design AR shows.
public enum RealityLook: String, CaseIterable, Identifiable, Sendable {
    case furniture
    /// Walls, floors and ceilings as they will be.
    case finished
    /// Only the edges of the bare rooms, to see how well they fit the real ones.
    case edges
    /// Only what walls, floors and ceilings are covered with, over the real ones.
    case colors
    /// Only photos of the walls, where they were taken.
    case photos

    public var id: Self { self }
}

/// The design as entities in the home's own coordinates. Moving `root` moves the whole home.
@MainActor
final class DesignOverlay {
    let root = Entity()
    private let home = HomeRenderer(.overReality)
    private let colors = HomeRenderer(.colorsOverReality)
    let photos = PhotoOverlay()
    private let bareWalls = Entity()
    private let edges = ModelEntity()
    private var floor: Floor?
    private var surfaces: [RoomSurfaces] = []
    private let hidesOtherRooms: Bool
    private var placement: HomePlacement?

    init(hidesOtherRooms: Bool) {
        self.hidesOtherRooms = hidesOtherRooms
        root.addChild(home.root)
        root.addChild(colors.root)
        // Some of the real light and shadow stays visible.
        colors.root.components.set(OpacityComponent(opacity: 0.9))
        root.addChild(photos.root)
        root.addChild(bareWalls)
        root.addChild(edges)
        root.isEnabled = false
    }

    func show(
        _ floor: Floor, _ items: [PlacedItem], _ surfaces: [RoomSurfaces], _ look: RealityLook,
        selection: Set<PlacedItem.ID>, framed: RoomSurface? = nil
    ) {
        self.surfaces = surfaces
        home.show(Building(floors: [floor]), items, surfaces: surfaces, selection: selection)
        home.showsShell = look == .finished
        home.showsFurniture = look == .furniture || look == .finished
        colors.root.isEnabled = look == .colors
        if look == .colors {
            colors.show(Building(floors: [floor]), [], surfaces: surfaces, framed: framed)
        }
        photos.root.isEnabled = look == .photos
        bareWalls.isEnabled = hidesOtherRooms && look != .finished && look != .edges
        edges.isEnabled = look == .edges
        guard floor != self.floor else { return }
        self.floor = floor
        bareWalls.children.removeAll()
        for (index, mesh) in HomeOverlay.bareWalls(of: floor).enumerated() {
            guard let mesh = try? HomeRenderer.resource(mesh, name: "bare-\(index)") else { continue }
            bareWalls.addChild(ModelEntity(mesh: mesh, materials: [OcclusionMaterial()]))
        }
        let color = UIColor(named: "AccentColor") ?? .systemTeal
        edges.model = (try? HomeRenderer.resource(HomeOverlay.edges(of: floor), name: "edges"))
            .map { ModelComponent(mesh: $0, materials: [UnlitMaterial(color: color)]) }
    }

    /// - Parameter smoothly: glides there, for small corrections.
    func put(_ placement: HomePlacement?, smoothly: Bool) {
        root.isEnabled = placement != nil
        if smoothly, placement == self.placement { return }
        self.placement = placement
        guard let placement else { return }
        let transform = Transform(
            // Plan angles turn from x to z, the other way around than RealityKit's.
            rotation: simd_quatf(angle: Float(-placement.frame.angle), axis: [0, 1, 0]),
            translation: [
                Float(placement.frame.origin.x), Float(placement.ground), Float(placement.frame.origin.y),
            ])
        if smoothly {
            root.move(to: transform, relativeTo: root.parent, duration: 0.45, timingFunction: .linear)
        } else {
            root.stopAllAnimations()
            root.transform = transform
        }
    }

    /// The wall, floor or ceiling along a line of sight, whether or not there is anything on it.
    func surface(along ray: Ray) -> RoomSurface? {
        guard let floor else { return nil }
        let building = Building(floors: [floor])
        return HomeScene.surface(along: ray, HomeScene.parts(for: building, surfaces: surfaces), in: building)
    }

    func item(along ray: Ray) -> (place: ItemPlace, point: SIMD3<Double>)? { home.item(along: ray) }
}
