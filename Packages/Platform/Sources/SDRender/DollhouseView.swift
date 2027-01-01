import RealityKit
import SDCore
import SDParametric
import SwiftUI

/// The home seen from outside, with the nearest walls cut away.
///
/// One finger circles, two fingers slide, pinch zooms.
public struct DollhouseView: View {
    private let building: Building
    private let visibleFloor: Floor.ID?
    @State private var camera = OrbitCamera()
    @State private var renderer = DollhouseRenderer()

    /// - Parameter visibleFloor: shows one floor; nil shows the whole home.
    public init(building: Building, visibleFloor: Floor.ID?) {
        self.building = building
        self.visibleFloor = visibleFloor
    }

    private var floors: [Floor] { building.floors.filter { visibleFloor == nil || $0.id == visibleFloor } }

    public var body: some View {
        GeometryReader { geometry in
            RealityView { content in
                content.camera = .virtual
                content.add(renderer.root)
            }
            .gesture(
                TouchPan(
                    touches: 1...1,
                    onMove: { movement in
                        camera.orbit(
                            horizontal: movement.width / geometry.size.height * 4,
                            vertical: movement.height / geometry.size.height * 3)
                    })
            )
            .gesture(
                TouchPan(
                    touches: 2...2,
                    onMove: { movement in
                        camera.pan(
                            right: movement.width / geometry.size.height,
                            down: movement.height / geometry.size.height)
                    })
            )
            .gesture(PinchZoom { factor, _ in camera.zoom(by: factor) })
            .onChange(of: visibleFloor, initial: true) { frame(geometry.size) }
            .onChange(of: geometry.size) { frame(geometry.size) }
            // Not in RealityView's closures: its setup can run late, with an outdated camera.
            .onChange(of: content, initial: true) {
                renderer.show(building)
                renderer.look(from: camera, visibleFloor: visibleFloor)
            }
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
        let camera: OrbitCamera
        let visibleFloor: Floor.ID?
    }

    private var content: Content {
        Content(building: building, camera: camera, visibleFloor: visibleFloor)
    }

    private func frame(_ size: CGSize) {
        guard size.height > 0 else { return }
        camera.frame(floors, aspect: size.width / size.height)
    }
}

/// Keeps RealityKit entities in step with the model, touching only what changed.
@MainActor
final class DollhouseRenderer {
    let root = Entity()
    private let home = Entity()
    private let camera = PerspectiveCamera()
    private var building: Building?
    private var shown: [String: (part: ScenePart, entity: ModelEntity)] = [:]
    private var materials: [String: any RealityKit.Material] = [:]

    init() {
        root.addChild(home)
        camera.camera.fieldOfViewInDegrees = Float(OrbitCamera.fieldOfViewDegrees)
        camera.camera.near = 0.05
        root.addChild(camera)

        let sun = DirectionalLight()
        sun.light.intensity = 2600
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 2)
        sun.look(at: .zero, from: [5, 12, 7], relativeTo: nil)
        root.addChild(sun)
    }

    func show(_ building: Building) {
        guard building != self.building else { return }
        self.building = building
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
            home.addChild(entity)
            shown[part.id] = (part, entity)
        }
    }

    func look(from orbit: OrbitCamera, visibleFloor: Floor.ID?) {
        camera.look(
            at: SIMD3<Float>(orbit.target), from: SIMD3<Float>(orbit.position), relativeTo: nil)
        for (part, entity) in shown.values {
            entity.isEnabled =
                (visibleFloor == nil || part.floor == visibleFloor)
                && !HomeScene.isCutAway(part, towardCamera: orbit.towardCamera)
        }
    }

    private static func resource(_ mesh: MeshData, name: String) throws -> MeshResource {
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
