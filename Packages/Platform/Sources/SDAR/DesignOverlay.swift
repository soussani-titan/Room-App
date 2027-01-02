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

    public var id: Self { self }
}

/// The design as entities in the home's own coordinates. Moving `root` moves the whole home.
@MainActor
final class DesignOverlay {
    let root = Entity()
    private let home = HomeRenderer(.overReality)
    private let bareWalls = Entity()
    private let edges = ModelEntity()
    private var floor: Floor?
    private let hidesOtherRooms: Bool
    private var placement: HomePlacement?

    init(hidesOtherRooms: Bool) {
        self.hidesOtherRooms = hidesOtherRooms
        root.addChild(home.root)
        root.addChild(bareWalls)
        root.addChild(edges)
        root.isEnabled = false
    }

    func show(
        _ floor: Floor, _ items: [PlacedItem], _ surfaces: [RoomSurfaces], _ look: RealityLook,
        selection: Set<PlacedItem.ID>
    ) {
        home.show(Building(floors: [floor]), items, surfaces: surfaces, selection: selection)
        home.showsShell = look == .finished
        home.showsFurniture = look != .edges
        bareWalls.isEnabled = hidesOtherRooms && look == .furniture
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

    func item(along ray: Ray) -> (place: ItemPlace, point: SIMD3<Double>)? { home.item(along: ray) }
}
