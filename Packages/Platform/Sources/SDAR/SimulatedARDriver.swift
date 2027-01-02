#if targetEnvironment(simulator)
    import RealityKit
    import SDCore
    import SDParametric
    import SDPersistence
    import SDRender
    import SDSolve
    import UIKit

    /// Plays the real home with the bare walls of the plan, somewhere else and turned.
    @MainActor
    final class SimulatedARDriver: ARDriver {
        var view: UIView { arView }
        let showsPhoto = false

        private let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        /// There is no camera picture to show.
        private let cover = UIView()
        private let world = AnchorEntity(world: SIMD3<Float>.zero)
        private let camera = PerspectiveCamera()
        private let home = Entity()
        private let floor: Floor
        private let truth = HomePlacement(frame: PlanFrame(origin: [1.5, -2.2], angle: 0.6), ground: -1.35)
        private let walls: [SeenWall]
        private let meshes: [MeshData]
        private var started = Date.now
        private var usesMap = false
        private var eye: SIMD3<Double>
        private var target: SIMD3<Double>

        private static let fieldOfView = 60.0

        init(floor: Floor) {
            self.floor = floor
            let room = floor.rooms.max { floor.area(of: $0) < floor.area(of: $1) }
            let outline = room.map { floor.outline(of: $0) } ?? []
            let middle = PlanGeometry.labelPoint(in: outline)
            // The corner up and left on the plan, where the demo homes have furniture.
            let far = outline.min { $0.x + $0.y < $1.x + $1.y } ?? [1, 0]
            // One step back from the middle, looking down a little.
            let back = middle - (far - middle).normalized * 0.8
            eye = [back.x, floor.elevation + 1.5, back.y]
            target = [far.x, floor.elevation + 0.5, far.y]
            let truth = truth
            walls = floor.rooms.flatMap { floor.sides(of: $0) }.filter { $0.length > 0.6 }.map {
                SeenWall(
                    start: truth.frame.toWorld($0.start), end: truth.frame.toWorld($0.end),
                    normal: PlanFrame.turn($0.inward, by: truth.frame.angle))
            }
            meshes = HomeOverlay.bareWalls(of: floor) + HomeOverlay.bareFloors(of: floor)
            buildRoom()
            aim()
            cover.backgroundColor = .darkGray
            cover.isHidden = true
            cover.isUserInteractionEnabled = false
            arView.addSubview(cover)
        }

        private func buildRoom() {
            arView.environment.background = .color(.darkGray)
            arView.scene.addAnchor(world)
            let concrete = SimpleMaterial(
                color: UIColor(white: 0.72, alpha: 1), roughness: 1.0, isMetallic: false)
            for (index, mesh) in meshes.enumerated() {
                guard let mesh = try? HomeRenderer.resource(mesh, name: "real-\(index)") else { continue }
                home.addChild(ModelEntity(mesh: mesh, materials: [concrete]))
            }
            home.orientation = simd_quatf(angle: Float(-truth.frame.angle), axis: [0, 1, 0])
            home.position = SIMD3<Float>(truth.toWorld(.zero))
            world.addChild(home)
            camera.camera.fieldOfViewInDegrees = Float(Self.fieldOfView)
            let lamp = PointLight()
            lamp.light.intensity = 30000
            lamp.light.attenuationRadius = 16
            lamp.position = [0, 0.4, 0.2]
            camera.addChild(lamp)
            world.addChild(camera)
        }

        private func aim() {
            camera.look(
                at: SIMD3<Float>(truth.toWorld(target)), from: SIMD3<Float>(truth.toWorld(eye)),
                relativeTo: nil)
        }

        func add(_ entity: Entity) { world.addChild(entity) }

        func start(worldMap: URL?) {
            started = .now
            usesMap = worldMap != nil
        }

        func stop(saving design: ScanStore.DesignMap?, to store: ScanStore) {
            if let design { try? store.saveDesignMap(Data("map".utf8), design) }
        }

        /// The real home is no photo here, so it can only hide things or be gone.
        func setSimplePicture(_ isOn: Bool) {}

        func setBefore(_ share: Double?) {
            cover.isHidden = share == nil
            cover.frame = CGRect(
                x: 0, y: 0, width: arView.bounds.width * (share ?? 0), height: arView.bounds.height)
        }

        func setHidesBehindRealThings(_ isOn: Bool) { home.isEnabled = isOn }

        /// The picture of the view, with two pipes drawn on it to recognize it by.
        func takePhoto(on floor: Floor.ID) async -> TakenPhoto? {
            let size = arView.bounds.size
            guard size.width > 0, size.height > 0 else { return nil }
            let seen = await withCheckedContinuation { (waiting: CheckedContinuation<UIImage?, Never>) in
                arView.snapshot(saveToHDR: false) { waiting.resume(returning: $0) }
            }
            let picture = UIGraphicsImageRenderer(size: size).image { context in
                UIColor.gray.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                seen?.draw(in: CGRect(origin: .zero, size: size))
                for (index, color) in [UIColor.systemRed, .systemBlue].enumerated() {
                    color.setFill()
                    context.fill(
                        CGRect(
                            x: size.width * (0.4 + 0.12 * Double(index)), y: size.height * 0.2, width: 12,
                            height: size.height * 0.4))
                }
                "Pipes".draw(
                    at: CGPoint(x: size.width * 0.4, y: size.height * 0.15),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 28)])
            }
            let (from, to) = (truth.toWorld(eye), truth.toWorld(target))
            let sight = Ray(
                from: from, towards: to, through: .zero, aspect: 1, fieldOfView: Self.fieldOfView)
            let ahead = sight.direction
            let level = PlanPoint(x: -ahead.z, y: ahead.x).normalized
            let right: SIMD3<Double> = [level.x, 0, level.y]
            let up: SIMD3<Double> = [
                right.y * ahead.z - right.z * ahead.y, right.z * ahead.x - right.x * ahead.z,
                right.x * ahead.y - right.y * ahead.x,
            ]
            let reach = tan(Self.fieldOfView * .pi / 360)
            let across = reach * size.width / size.height
            let photo = SitePhoto(
                floor: floor, room: nil, eye: from, right: right, up: up,
                edges: .init(left: across, right: across, top: reach, bottom: reach))
            return picture.jpegData(compressionQuality: 0.85).map { TakenPhoto(photo: photo, picture: $0) }
        }

        func reading() -> ARReading {
            let time = Date.now.timeIntervalSince(started)
            guard time > 1 else { return ARReading(tracking: usesMap ? .searching : .starting) }
            return ARReading(
                tracking: .good,
                sight: .init(
                    time: time, isTracking: true, isOnMap: usesMap, camera: truth.toWorld(eye),
                    // More walls come into view as time goes on.
                    walls: Array(walls.prefix(Int(time * 3))), ground: truth.ground + floor.elevation))
        }

        func ray(through point: CGPoint) -> Ray? {
            let size = arView.bounds.size
            guard size.width > 0, size.height > 0 else { return nil }
            return Ray(
                from: truth.toWorld(eye), towards: truth.toWorld(target),
                through: [point.x / size.width * 2 - 1, 1 - point.y / size.height * 2],
                aspect: size.width / size.height, fieldOfView: Self.fieldOfView)
        }

        func surface(at point: CGPoint) -> ARSurface? {
            guard let ray = ray(through: point)?.onPlan(truth),
                let hit = PointSnapper.hit(ray, meshes, reach: 0)
            else { return nil }
            return ARSurface(point: truth.toWorld(hit), around: [])
        }

        func triangles(near point: PlanPoint, reach: Double) -> [SIMD3<Double>] {
            meshes.flatMap { mesh in
                mesh.indices.map { truth.toWorld(SIMD3<Double>(mesh.positions[Int($0)])) }
            }
        }

        /// Turns to the corner, as a user would.
        func expect(_ corner: PlanPoint?) {
            guard let corner else { return }
            let middle = PlanPoint(x: eye.x, y: eye.z)
            // Not quite into it: nobody aims perfectly.
            let point = corner - (corner - middle).normalized * 0.01
            target = [point.x, floor.elevation + 0.6, point.y]
            aim()
        }
    }
#endif
