import RealityKit
import SDCatalog
import SDCore
import SDParametric
import UIKit

/// Keeps RealityKit entities in step with the model, touching only what changed.
@MainActor
package final class HomeRenderer {
    package let root = Entity()
    private let home = Entity()
    private let furniture = FurnitureRenderer()
    private let camera = PerspectiveCamera()
    /// What one sees outside the windows.
    private let ground = ModelEntity()
    private var building: Building?
    private var shown: [String: (part: ScenePart, entity: ModelEntity)] = [:]
    private var materials: [String: any RealityKit.Material] = [:]

    package enum Style {
        case fromOutside, walkingThrough
        /// The camera and the light are the real ones.
        case overReality
    }

    /// Hides everything but furniture.
    package var showsShell: Bool {
        get { home.isEnabled }
        set { home.isEnabled = newValue }
    }
    package var showsFurniture: Bool {
        get { furniture.root.isEnabled }
        set { furniture.root.isEnabled = newValue }
    }

    private let style: Style

    package init(_ style: Style) {
        self.style = style
        root.addChild(home)
        root.addChild(furniture.root)
        guard style != .overReality else { return }
        camera.camera.fieldOfViewInDegrees = Float(
            style == .fromOutside ? OrbitCamera.fieldOfViewDegrees : Walker.fieldOfViewDegrees)
        camera.camera.near = 0.05
        root.addChild(camera)

        let sun = DirectionalLight()
        sun.light.intensity = 2600
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 2)
        sun.look(at: .zero, from: [5, 12, 7], relativeTo: nil)
        root.addChild(sun)

        if style == .walkingThrough {
            // Ceilings keep the sun out, so whoever walks here carries a soft light.
            let lamp = PointLight()
            lamp.light.intensity = 9000
            lamp.light.attenuationRadius = 14
            lamp.position = [0, 0.3, 0.2]
            camera.addChild(lamp)
            ground.model = ModelComponent(
                mesh: .generatePlane(width: 120, depth: 120),
                materials: [
                    SimpleMaterial(
                        color: UIColor(red: 0.62, green: 0.66, blue: 0.58, alpha: 1), roughness: 1.0,
                        isMetallic: false)
                ])
            root.addChild(ground)
        }
    }

    func look(from walker: Walker) {
        camera.look(at: SIMD3<Float>(walker.gaze), from: SIMD3<Float>(walker.eye), relativeTo: nil)
    }

    /// - Parameter selection: items that get a frame around them.
    package func show(_ building: Building, _ items: [PlacedItem], selection: Set<PlacedItem.ID> = []) {
        furniture.show(items, in: building, selection: selection)
        guard building != self.building else { return }
        self.building = building
        ground.position.y = Float(min(building.floors.map(\.elevation).min() ?? 0, 0)) - 0.03
        let parts = HomeScene.parts(for: building)
        let current = Set(parts.map(\.id))
        for (id, item) in shown where !current.contains(id) {
            item.entity.removeFromParent()
            shown[id] = nil
        }
        for part in parts where shown[part.id]?.part != part {
            shown[part.id]?.entity.removeFromParent()
            shown[part.id] = nil
            guard let mesh = try? Self.resource(part.mesh, name: part.id) else { continue }
            let entity = ModelEntity(mesh: mesh, materials: [material(for: part.role)])
            // Whoever walks through finds every door open.
            entity.isEnabled = style == .fromOutside || part.role != .door
            home.addChild(entity)
            shown[part.id] = (part, entity)
        }
    }

    func look(from orbit: OrbitCamera, visibleFloor: Floor.ID?) {
        camera.look(
            at: SIMD3<Float>(orbit.target), from: SIMD3<Float>(orbit.position), relativeTo: nil)
        furniture.look(from: orbit, visibleFloor: visibleFloor)
        for (part, entity) in shown.values {
            entity.isEnabled =
                (visibleFloor == nil || part.floor == visibleFloor)
                && !HomeScene.isCutAway(part, towardCamera: orbit.towardCamera)
        }
    }

    /// The visible item under a point of the screen, and where it was touched.
    package func item(along ray: Ray) -> (place: ItemPlace, point: SIMD3<Double>)? {
        furniture.item(along: ray)
    }

    /// The visible point along a line of sight, pulled to corners and edges nearby.
    func point(along ray: Ray) -> SIMD3<Double>? {
        let surfaces = shown.values.filter { $0.entity.isEnabled && $0.part.role != .glass }.map(\.part.mesh)
        return PointSnapper.hit(ray, surfaces + furniture.boxes, reach: 0.02)
    }

    package static func resource(_ mesh: MeshData, name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(mesh.positions)
        descriptor.normals = MeshBuffers.Normals(mesh.normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(mesh.textureCoordinates)
        descriptor.primitives = .triangles(mesh.indices)
        return try MeshResource.generate(from: [descriptor])
    }

    private func material(for role: ScenePart.Role) -> any RealityKit.Material {
        let key = "\(role)"
        if let material = materials[key] { return material }
        var material = PhysicallyBasedMaterial()
        material.metallic = 0.0
        material.roughness = 0.85
        switch role {
        case .exteriorWall: material.baseColor = .init(tint: UIColor(white: 0.9, alpha: 1))
        case .interiorWall: material.baseColor = .init(tint: UIColor(white: 0.95, alpha: 1))
        case .door:
            material.baseColor = .init(tint: UIColor(red: 0.62, green: 0.46, blue: 0.32, alpha: 1))
            material.roughness = 0.5
        case .glass:
            material.baseColor = .init(tint: UIColor(red: 0.6, green: 0.78, blue: 0.85, alpha: 1))
            material.roughness = 0.1
            material.blending = .transparent(opacity: 0.35)
        case .ceiling: material.baseColor = .init(tint: UIColor(white: 0.97, alpha: 1))
        case .floor(let type): material.baseColor = .init(tint: Self.floorColor(type))
        }
        materials[key] = material
        return material
    }

    private static func floorColor(_ type: RoomType) -> UIColor {
        switch type {
        case .kitchen, .bathroom, .toilet, .laundry: UIColor(red: 0.72, green: 0.78, blue: 0.8, alpha: 1)
        case .hallway, .storage: UIColor(red: 0.74, green: 0.68, blue: 0.6, alpha: 1)
        case .balcony: UIColor(red: 0.68, green: 0.7, blue: 0.66, alpha: 1)
        case .living, .bedroom, .office, .kids, .other: UIColor(red: 0.78, green: 0.62, blue: 0.45, alpha: 1)
        }
    }
}
