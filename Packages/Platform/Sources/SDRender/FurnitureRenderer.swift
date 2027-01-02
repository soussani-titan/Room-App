import RealityKit
import SDCatalog
import SDCore
import SDParametric
import UIKit

/// Keeps the furniture on screen in step with the design.
///
/// Items of the same shape and size share one mesh, and everything of one finish shares a material.
@MainActor
final class FurnitureRenderer {
    let root = Entity()
    private var building: Building?
    private var items: [PlacedItem] = []
    private var shown: [PlacedItem.ID: Shown] = [:]
    private var frames: [PlacedItem.ID: ModelEntity] = [:]
    private var meshes: [MeshKey: Mesh] = [:]
    private var materials: [Finish: any RealityKit.Material] = [:]

    private struct Shown {
        var place: ItemPlace
        let entity: ModelEntity
    }

    private struct MeshKey: Hashable {
        let shape: Shape
        let size: SIMD3<Double>
        let isMirrored: Bool

        init(_ item: PlacedItem) {
            shape = item.shape
            size = item.size
            isMirrored = item.isMirrored
        }
    }

    private struct Mesh {
        let resource: MeshResource
        /// What each of its materials is for.
        let slots: [Slot]
    }

    func show(_ items: [PlacedItem], in building: Building, selection: Set<PlacedItem.ID>) {
        if items != self.items || building != self.building {
            self.items = items
            self.building = building
            update(ItemScene.places(of: items, in: building))
        }
        for (id, frame) in frames where !selection.contains(id) || shown[id] == nil {
            frame.removeFromParent()
            frames[id] = nil
        }
        for id in selection {
            guard let item = shown[id]?.place.item, let entity = shown[id]?.entity, frames[id] == nil else {
                continue
            }
            guard let mesh = try? Self.resource([ItemScene.frame(item.size)]) else { continue }
            let frame = ModelEntity(
                mesh: mesh, materials: [UnlitMaterial(color: UIColor(named: "AccentColor") ?? .systemBlue)])
            entity.addChild(frame)
            frames[id] = frame
        }
    }

    private func update(_ places: [ItemPlace]) {
        let current = Set(places.map(\.id))
        for (id, old) in shown where !current.contains(id) {
            old.entity.removeFromParent()
            shown[id] = nil
        }
        for place in places {
            let item = place.item
            if let old = shown[place.id]?.place {
                if old == place { continue }
                if MeshKey(old.item) == MeshKey(item), old.item.colors == item.colors,
                    old.item.catalogID == item.catalogID
                {
                    shown[place.id]?.place = place
                    shown[place.id].map { Self.put($0.entity, at: place) }
                    continue
                }
                shown[place.id]?.entity.removeFromParent()
                shown[place.id] = nil
                frames[place.id] = nil
            }
            guard let mesh = mesh(for: item) else { continue }
            let entity = ModelEntity(
                mesh: mesh.resource, materials: mesh.slots.map { material(for: item.finish($0)) })
            Self.put(entity, at: place)
            root.addChild(entity)
            shown[place.id] = Shown(place: place, entity: entity)
        }
    }

    private static func put(_ entity: ModelEntity, at place: ItemPlace) {
        entity.position = SIMD3<Float>(place.base)
        // Plan angles turn from x to z, the other way around than RealityKit's.
        entity.orientation = simd_quatf(angle: Float(-place.item.angle), axis: [0, 1, 0])
    }

    /// What hangs on a wall disappears with it.
    func look(from orbit: OrbitCamera, visibleFloor: Floor.ID?) {
        for item in shown.values {
            item.entity.isEnabled =
                (visibleFloor == nil || item.place.item.floor == visibleFloor)
                && !ItemScene.isCutAway(item.place, towardCamera: orbit.towardCamera)
        }
    }

    func item(along ray: Ray) -> (place: ItemPlace, point: SIMD3<Double>)? {
        ItemScene.hit(ray, shown.values.filter { $0.entity.isEnabled }.map(\.place))
    }

    var boxes: [MeshData] { shown.values.filter { $0.entity.isEnabled }.map { ItemScene.box($0.place) } }

    // MARK: Meshes

    private func mesh(for item: PlacedItem) -> Mesh? {
        let key = MeshKey(item)
        if let mesh = meshes[key] { return mesh }
        let parts = FurnitureMesher.parts(item).filter { !$0.mesh.isEmpty }
        guard let resource = try? Self.resource(parts.map(\.mesh)) else { return nil }
        // Resizing leaves sizes behind that nobody needs any more.
        if meshes.count > 400 {
            let used = Set(shown.values.map { MeshKey($0.place.item) })
            meshes = meshes.filter { used.contains($0.key) }
        }
        let mesh = Mesh(resource: resource, slots: parts.map(\.slot))
        meshes[key] = mesh
        return mesh
    }

    private static func resource(_ meshes: [MeshData]) throws -> MeshResource {
        try MeshResource.generate(
            from: meshes.enumerated().map { index, mesh in
                var descriptor = MeshDescriptor(name: "part\(index)")
                descriptor.positions = MeshBuffers.Positions(mesh.positions)
                descriptor.normals = MeshBuffers.Normals(mesh.normals)
                descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(mesh.textureCoordinates)
                descriptor.primitives = .triangles(mesh.indices)
                descriptor.materials = .allFaces(UInt32(index))
                return descriptor
            })
    }

    // MARK: Materials

    private func material(for finish: Finish) -> any RealityKit.Material {
        if let material = materials[finish] { return material }
        let material = Self.material(finish)
        materials[finish] = material
        return material
    }

    private static func material(_ finish: Finish) -> any RealityKit.Material {
        let color = UIColor(red: finish.tint.red, green: finish.tint.green, blue: finish.tint.blue, alpha: 1)
        if finish.material == .glow { return UnlitMaterial(color: color) }
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = 0.0
        switch finish.material {
        case .wood: material.roughness = 0.6
        case .fabric, .plant: material.roughness = 0.95
        case .leather: material.roughness = 0.45
        case .lacquer, .plastic: material.roughness = 0.4
        case .stone: material.roughness = 0.3
        case .ceramic: material.roughness = 0.15
        case .screen: material.roughness = 0.12
        // There is little to reflect yet, so full metal would look black.
        case .metal:
            material.roughness = 0.4
            material.metallic = 0.5
        case .chrome:
            material.roughness = 0.15
            material.metallic = 0.5
        case .mirror:
            material.roughness = 0.05
            material.metallic = 0.4
        case .glass:
            material.roughness = 0.05
            material.blending = .transparent(opacity: 0.25)
        case .glow: break
        }
        return material
    }
}
