import RealityKit
import SDCatalog
import SDCore
import SDDesign
import SDDiagnostics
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
    private var surfaces: [RoomSurfaces] = []
    private var wells: [StairWell] = []
    /// Around a surface that is chosen.
    private let frame = Entity()
    private var framed: RoomSurface?
    /// Places on the floor where something is wrong.
    private let patches = ModelEntity()
    private var marked: [Finding] = []
    private var shown: [String: (part: ScenePart, entity: ModelEntity)] = [:]
    private var materials: [String: any RealityKit.Material] = [:]

    package enum Style {
        case fromOutside, walkingThrough
        /// The camera and the light are the real ones.
        case overReality
        /// The same, but only what the design puts on walls, floors and ceilings.
        case colorsOverReality

        var isOverReality: Bool { self == .overReality || self == .colorsOverReality }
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
    /// Light by time of day, for whoever walks through.
    private let rig: LightRig?

    package init(_ style: Style) {
        self.style = style
        rig = style == .walkingThrough ? LightRig() : nil
        root.addChild(home)
        root.addChild(furniture.root)
        root.addChild(frame)
        root.addChild(patches)
        guard !style.isOverReality else { return }
        camera.camera.fieldOfViewInDegrees = Float(
            style == .fromOutside ? OrbitCamera.fieldOfViewDegrees : Walker.fieldOfViewDegrees)
        camera.camera.near = 0.05
        root.addChild(camera)

        if let rig {
            root.addChild(rig.root)
            furniture.light = { rig.light(in: $0) }
            ground.model = ModelComponent(mesh: .generatePlane(width: 120, depth: 120), materials: [])
            root.addChild(ground)
            return
        }
        let sun = DirectionalLight()
        sun.light.intensity = 2600
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 60, depthBias: 2)
        sun.look(at: .zero, from: [5, 12, 7], relativeTo: nil)
        root.addChild(sun)
    }

    /// Lights the home for someone who stands in a room.
    func light(_ setting: LightSetting, in room: Room.ID?, at eye: SIMD3<Double>, isSudden: Bool) {
        guard let scene = rig?.light(setting, in: room, at: eye, isSudden: isSudden) else { return }
        furniture.lampsShine = scene.lampsOn
        stripsShine = scene.lampsOn
        ground.model?.materials = [UnlitMaterial(color: UIColor(scene.colors.ground))]
    }

    /// Whether LED strips in ceilings are on.
    private var stripsShine = true {
        didSet {
            guard stripsShine != oldValue else { return }
            for (part, entity) in shown.values {
                if case .strip = part.role { entity.model?.materials = [material(for: part)] }
                if case .shine = part.role { entity.isEnabled = stripsShine }
            }
        }
    }

    func step(_ seconds: Double) { rig?.step(seconds) }

    /// The camera, for whoever draws the home without a view.
    var eye: Entity { camera }

    /// Until then, it lacks the light around.
    func getReady() async { await rig?.getReady() }

    func look(from eye: SIMD3<Double>, heading: Double, pitch: Double, fieldOfView: Double) {
        camera.camera.fieldOfViewInDegrees = Float(fieldOfView)
        camera.camera.fieldOfViewOrientation = .vertical
        let way = SIMD3<Double>(sin(heading) * cos(pitch), sin(pitch), -cos(heading) * cos(pitch))
        camera.look(at: SIMD3<Float>(eye + way), from: SIMD3<Float>(eye), relativeTo: nil)
    }

    func look(from walker: Walker) {
        camera.look(at: SIMD3<Float>(walker.gaze), from: SIMD3<Float>(walker.eye), relativeTo: nil)
    }

    /// - Parameters:
    ///   - selection: items that get a frame around them.
    ///   - wrong: those of them that can't stand where they are.
    ///   - framed: a surface that gets one.
    package func show(
        _ building: Building, _ items: [PlacedItem], surfaces: [RoomSurfaces],
        selection: Set<PlacedItem.ID> = [], wrong: Set<PlacedItem.ID> = [], framed: RoomSurface? = nil
    ) {
        Log.measure(.render, "Showing the home") {
            update(building, items, surfaces, selection: selection, wrong: wrong, framed: framed)
        }
        let (count, triangles) = furniture.size
        Readings.shared.setScene(
            entities: count + shown.count,
            triangles: shown.values.reduce(triangles) { $0 + $1.part.mesh.triangleCount })
    }

    private func update(
        _ building: Building, _ items: [PlacedItem], _ surfaces: [RoomSurfaces],
        selection: Set<PlacedItem.ID>, wrong: Set<PlacedItem.ID>, framed: RoomSurface?
    ) {
        rig?.show(building, items, surfaces)
        furniture.show(items, in: building, selection: selection, wrong: wrong)
        if framed != self.framed || building != self.building {
            self.framed = framed
            // A new entity each time. A model given to one that is in the scene already stayed invisible.
            frame.children.removeAll()
            if let model = Self.frame(framed, in: building, isOnTop: style == .colorsOverReality) {
                frame.addChild(model)
            }
        }
        let wells = StairWell.all(in: building, items)
        guard building != self.building || surfaces != self.surfaces || wells != self.wells else { return }
        self.building = building
        self.surfaces = surfaces
        self.wells = wells
        ground.position.y = Float(min(building.floors.map(\.elevation).min() ?? 0, 0)) - 0.03
        var parts = HomeScene.parts(for: building, surfaces: surfaces, wells: wells, isLitByRoom: rig != nil)
        if style == .colorsOverReality { parts = HomeOverlay.colors(parts) }
        let current = Set(parts.map(\.id))
        for (id, item) in shown where !current.contains(id) {
            item.entity.removeFromParent()
            shown[id] = nil
        }
        for part in parts where shown[part.id]?.part != part {
            shown[part.id]?.entity.removeFromParent()
            shown[part.id] = nil
            guard let mesh = try? Self.resource(part.mesh, name: part.id) else { continue }
            let entity = ModelEntity(mesh: mesh, materials: [material(for: part)])
            // Whoever walks through finds every door open.
            if style != .fromOutside, case .leaf = part.role { entity.isEnabled = false }
            if let rig {
                entity.components.set(
                    ImageBasedLightReceiverComponent(imageBasedLight: rig.light(in: part.litIn)))
                // The sun comes in.
                if part.role == .glass {
                    entity.components.set(DynamicLightShadowComponent(castsShadow: false))
                }
                // Shadows begin a little behind what throws them, so the sun would shine on what
                // touches a ceiling this thin. A second one above it, out of sight, keeps it out.
                if part.role == .ceiling, part.id.hasPrefix("ceiling-") {
                    let roof = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: .gray)])
                    roof.position.y = 0.12
                    entity.addChild(roof)
                }
            }
            if case .shine = part.role {
                entity.components.set(DynamicLightShadowComponent(castsShadow: false))
                entity.isEnabled = stripsShine
            }
            home.addChild(entity)
            shown[part.id] = (part, entity)
        }
    }

    /// Marks places on the floor of everything that is shown.
    func mark(_ findings: [Finding], in building: Building) {
        guard findings != marked else { return }
        marked = findings
        var material = UnlitMaterial(color: .systemRed)
        material.blending = .transparent(opacity: 0.4)
        let meshes = building.floors.map { floor in
            HomeOverlay.patches(findings.filter { $0.floor == floor.id }.flatMap(\.marks), on: floor)
        }.filter { !$0.isEmpty }
        patches.model = (try? FurnitureRenderer.resource(meshes)).map { mesh in
            ModelComponent(mesh: mesh, materials: meshes.map { _ in material })
        }
    }

    private static func frame(
        _ surface: RoomSurface?, in building: Building, isOnTop: Bool
    ) -> ModelEntity? {
        guard let surface,
            let floor = building.floors.first(where: { $0.rooms.contains { $0.id == surface.room } }),
            let room = floor.rooms.first(where: { $0.id == surface.room }),
            let mesh = try? resource(HomeOverlay.frame(surface.place, of: room, in: floor), name: "frame")
        else { return nil }
        var material = UnlitMaterial(color: UIColor(named: "AccentColor") ?? .systemBlue)
        // What the wall will look like lies a little in front of it.
        material.readsDepth = !isOnTop
        return ModelEntity(mesh: mesh, materials: [material])
    }

    func look(from orbit: OrbitCamera, visibleFloor: Floor.ID?) {
        camera.look(
            at: SIMD3<Float>(orbit.target), from: SIMD3<Float>(orbit.position), relativeTo: nil)
        furniture.look(from: orbit, visibleFloor: visibleFloor)
        for (part, entity) in shown.values {
            let isVisible =
                (visibleFloor == nil || part.floor == visibleFloor)
                && !(orbit.looksUp
                    ? HomeScene.isCutAwayFromBelow(part, towardCamera: orbit.towardCamera)
                    : HomeScene.isCutAway(part, towardCamera: orbit.towardCamera))
            if entity.isEnabled != isVisible { entity.isEnabled = isVisible }
        }
    }

    /// The visible item under a point of the screen, and where it was touched.
    package func item(along ray: Ray) -> (place: ItemPlace, point: SIMD3<Double>)? {
        furniture.item(along: ray)
    }

    /// The visible surface of a room along a line of sight.
    func surface(along ray: Ray) -> RoomSurface? {
        guard let building else { return nil }
        return HomeScene.surface(
            along: ray, shown.values.filter(\.entity.isEnabled).map(\.part), in: building)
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

    private func material(for part: ScenePart) -> any RealityKit.Material {
        if let covering = part.covering { return material(for: covering) }
        let role = part.role
        if case .shine(let tint) = role {
            return StripLight.material(tint) { [weak self] material in
                guard let self else { return }
                for (part, entity) in shown.values where part.role == role {
                    entity.model?.materials = [material]
                }
            }
        }
        if case .strip = role, !stripsShine { return Finish(.plastic, 0xf2efe8).rendered }
        let key = "\(role)"
        if let material = materials[key] { return material }
        let material = role.finish.rendered
        materials[key] = material
        return material
    }

    /// A single colour at first when its picture has to be drawn.
    private func material(for covering: Covering) -> any RealityKit.Material {
        guard CoveringTexture.size(of: covering) != nil else { return covering.rendered(nil) }
        if let texture = CoveringTextures.shared.existing(covering) { return covering.rendered(texture) }
        Task { [weak self] in
            guard let texture = await CoveringTextures.shared.texture(covering), let self else { return }
            let material = covering.rendered(texture)
            for (part, entity) in shown.values where part.covering == covering {
                entity.model?.materials = [material]
            }
        }
        return covering.rendered(nil)
    }
}
