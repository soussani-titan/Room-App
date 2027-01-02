#if !targetEnvironment(simulator)
    import ARKit
    import Combine
    import RealityKit
    import SDCore
    import SDDiagnostics
    import SDParametric
    import SDPersistence
    import SDSolve
    import UIKit

    /// ARKit with RealityKit's ARView, which brings people occlusion, real light and contact
    /// shadows.
    @MainActor
    final class DeviceARDriver: NSObject, ARDriver {
        let view = UIView()
        let showsPhoto = true

        private let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        private let world = AnchorEntity(world: SIMD3<Float>.zero)
        private let feed = CameraFeed()
        private let feedInput: CameraFeed.Input
        /// In front of RealityKit's picture, cut off where the design begins.
        private let before = CameraFeed()
        private let beforeInput: CameraFeed.Input
        private var usesMap = false
        /// When to compare the screen with the camera, as the time of a frame.
        private var nextCheck: TimeInterval?
        private var checksLeft = 0
        private var blackPictures = 0
        private var frames = FrameWatch(levels: 2)
        private var stretches = 0
        private let meter = FrameMeter("AR")
        private var frameEvents: (any Cancellable)?

        override init() {
            (feedInput, beforeInput) = (feed.input, before.input)
            super.init()
            for part in [feed, arView, before] as [UIView] {
                part.frame = view.bounds
                part.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                view.addSubview(part)
            }
            before.isUserInteractionEnabled = false
            arView.environment.background = .cameraFeed()
            arView.scene.addAnchor(world)
            arView.session.delegate = self
            // Effects of a film camera. They take time for every picture and blur the furniture.
            arView.renderOptions = [
                .disableMotionBlur, .disableDepthOfField, .disableCameraGrain, .disableFaceMesh,
            ]
            lowerQuality()
            frameEvents = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
                MainActor.assumeIsolated { self?.count(event.deltaTime) }
            }
        }

        // MARK: Speed

        private func count(_ seconds: TimeInterval) {
            meter.add(seconds)
            let before = frames.level
            guard frames.add(seconds) else { return }
            if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue,
                frames.level == 0
            {
                frames.lower()
            }
            stretches += 1
            // UIKit can set the scale back when the view comes on screen.
            if frames.level != before || arView.contentScaleFactor > pixels { lowerQuality() }
            if frames.level != before || stretches % 15 == 1 {
                Log.info(.ar, "\(Int(frames.rate.rounded())) pictures a second, level \(frames.level)")
            }
        }

        /// For each point. Three would be sharper than the camera picture itself.
        private var pixels: CGFloat { frames.level < 2 ? 2 : 1.5 }

        /// Leaves out what is missed least: first people in front of furniture, then sharpness and
        /// the shadows under things.
        private func lowerQuality() {
            arView.contentScaleFactor = pixels
            if frames.level >= 2 { arView.renderOptions.insert(.disableGroundingShadows) }
            guard frames.level >= 1,
                let configuration = arView.session.configuration as? ARWorldTrackingConfiguration,
                configuration.frameSemantics.contains(.personSegmentationWithDepth)
            else { return }
            configuration.frameSemantics.remove(.personSegmentationWithDepth)
            configuration.initialWorldMap = nil
            arView.session.run(configuration)
        }

        /// People are cut out of RealityKit's own picture, so they need that, and a phone that is fast
        /// enough.
        private var showsPeopleInFront: Bool {
            !feed.isOn && frames.level == 0
                && ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth)
        }

        func add(_ entity: Entity) { world.addChild(entity) }

        func start(worldMap: URL?) {
            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal, .vertical]
            configuration.environmentTexturing = .automatic
            if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
                configuration.sceneReconstruction = .mesh
            }
            if showsPeopleInFront {
                configuration.frameSemantics.insert(.personSegmentationWithDepth)
            }
            if let worldMap {
                do {
                    configuration.initialWorldMap = try NSKeyedUnarchiver.unarchivedObject(
                        ofClass: ARWorldMap.self, from: Data(contentsOf: worldMap))
                } catch {
                    Log.error(.ar, "World map unreadable: \(error)")
                }
            }
            usesMap = configuration.initialWorldMap != nil
            (nextCheck, checksLeft, blackPictures) = (nil, 5, 0)
            arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        }

        func setHidesBehindRealThings(_ isOn: Bool) {
            if isOn {
                arView.environment.sceneUnderstanding.options.insert(.occlusion)
            } else {
                arView.environment.sceneUnderstanding.options.remove(.occlusion)
            }
        }

        func expect(_ corner: PlanPoint?) {}

        // MARK: The camera picture

        func setSimplePicture(_ isOn: Bool) {
            guard feed.isOn != isOn else { return }
            usePicture(own: isOn)
        }

        func setBefore(_ share: Double?) {
            before.isOn = share != nil
            before.share = share ?? 1
        }

        private func usePicture(own isOwn: Bool) {
            feed.isOn = isOwn
            arView.isOpaque = !isOwn
            arView.backgroundColor = isOwn ? .clear : .black
            arView.environment.background = isOwn ? .color(.clear) : .cameraFeed()
            if let configuration = arView.session.configuration as? ARWorldTrackingConfiguration {
                if showsPeopleInFront {
                    configuration.frameSemantics.insert(.personSegmentationWithDepth)
                } else {
                    configuration.frameSemantics.remove(.personSegmentationWithDepth)
                }
                // Tracking goes on, and so does everything that was found.
                configuration.initialWorldMap = nil
                arView.session.run(configuration)
            }
            Log.info(.ar, "Camera picture: \(isOwn ? "own" : "RealityKit")")
        }

        /// Looks a few times after the start whether the picture on the screen is black although the
        /// camera sees something, and if so draws the picture itself.
        private func checkPicture(_ frame: ARFrame) {
            guard !feed.isOn, checksLeft > 0 else { return }
            guard let time = nextCheck else {
                nextCheck = frame.timestamp + 1
                return
            }
            guard frame.timestamp > time, view.window != nil else { return }
            nextCheck = frame.timestamp + 1
            checksLeft -= 1
            let camera = PictureCheck.darkness(of: frame.capturedImage)
            arView.snapshot(saveToHDR: false) { [weak self] image in
                let screen = image.flatMap(PictureCheck.darkness)
                Task { @MainActor in self?.judge(screen: screen, camera: camera) }
            }
        }

        private func judge(screen: Double?, camera: Double) {
            guard !feed.isOn else { return }
            let isBlack = screen.map { PictureCheck.isBlack(screen: $0, camera: camera) } ?? false
            Log.info(
                .ar,
                "Picture check: screen \(screen.map { Int($0 * 100) } ?? -1)% dark, camera \(Int(camera * 100))%"
            )
            blackPictures = isBlack ? blackPictures + 1 : 0
            // Pictures of the screen cost time, so one more is enough when this one is fine.
            if screen != nil, !isBlack { checksLeft = min(checksLeft, 1) }
            // Once can be a picture that wasn't there yet.
            if blackPictures >= 2 { usePicture(own: true) }
        }

        // MARK: Photos

        func takePhoto(on floor: Floor.ID) async -> TakenPhoto? {
            let sharp = await withCheckedContinuation { (waiting: CheckedContinuation<TakenPhoto?, Never>) in
                arView.session.captureHighResolutionFrame { frame, error in
                    guard let frame else {
                        Log.error(.ar, "No high resolution photo: \(String(describing: error))")
                        waiting.resume(returning: nil)
                        return
                    }
                    // Nothing else uses this frame, and making a JPEG would hold up the camera picture.
                    nonisolated(unsafe) let only = frame
                    DispatchQueue.global(qos: .userInitiated).async {
                        waiting.resume(returning: Self.photo(of: only, on: floor))
                    }
                }
            }
            // The camera's moving picture is less sharp but always there.
            return sharp ?? arView.session.currentFrame.flatMap { Self.photo(of: $0, on: floor) }
        }

        nonisolated private static func photo(of frame: ARFrame, on floor: Floor.ID) -> TakenPhoto? {
            let (place, lens, size) = (
                frame.camera.transform, frame.camera.intrinsics, frame.camera.imageResolution
            )
            func direction(_ column: SIMD4<Float>) -> SIMD3<Double> {
                [Double(column.x), Double(column.y), Double(column.z)]
            }
            var photo = SitePhoto(
                floor: floor, room: nil, eye: direction(place.columns.3), right: direction(place.columns.0),
                up: direction(place.columns.1),
                edges: .init(
                    size: [size.width, size.height],
                    focal: [Double(lens.columns.0.x), Double(lens.columns.1.y)],
                    middle: [Double(lens.columns.2.x), Double(lens.columns.2.y)]))
            let turns = photo.makeUpright()
            return SitePicture.jpeg(CIImage(cvPixelBuffer: frame.capturedImage), turns: turns)
                .map { TakenPhoto(photo: photo, picture: $0) }
        }

        // MARK: What the camera sees

        func reading() -> ARReading {
            guard let frame = arView.session.currentFrame else { return ARReading(tracking: .starting) }
            checkPicture(frame)
            let tracking: ARReading.Tracking =
                switch frame.camera.trackingState {
                case .normal: .good
                case .notAvailable: .starting
                case .limited(.initializing): .starting
                case .limited(.relocalizing): .searching
                case .limited(.excessiveMotion): .tooFast
                case .limited(.insufficientFeatures): .tooDark
                case .limited: .lost
                }
            Readings.shared.setTracking("\(tracking), \(Self.map(frame.worldMappingStatus))")
            let camera = SIMD3<Double>(Transform(matrix: frame.camera.transform).translation)
            let planes = frame.anchors.compactMap { $0 as? ARPlaneAnchor }
            return ARReading(
                tracking: tracking,
                sight: .init(
                    time: frame.timestamp, isTracking: tracking == .good,
                    isOnMap: usesMap && tracking == .good, camera: camera,
                    walls: planes.compactMap(Self.wall), ground: Self.ground(planes, below: camera)))
        }

        private static func map(_ status: ARFrame.WorldMappingStatus) -> String {
            switch status {
            case .notAvailable: "no map"
            case .limited: "map too small"
            case .extending: "map growing"
            case .mapped: "mapped"
            @unknown default: "map unknown"
            }
        }

        private static func wall(_ plane: ARPlaneAnchor) -> SeenWall? {
            guard plane.alignment == .vertical else { return nil }
            if ARPlaneAnchor.isClassificationSupported {
                guard case .wall = plane.classification else { return nil }
            }
            let corners = corners(plane)
            let heights = corners.map(\.y)
            guard let low = heights.min(), let high = heights.max(), high - low > 0.6 else { return nil }
            let normal = normal(plane)
            let flat = PlanPoint(x: normal.x, y: normal.z)
            guard flat.length > 0.95, let first = corners.first else { return nil }
            let along = flat.normalized.perpendicular
            let start = PlanPoint(x: first.x, y: first.z)
            let places = corners.map { along.dot(PlanPoint(x: $0.x, y: $0.z) - start) }
            return SeenWall(
                start: start + along * (places.min() ?? 0), end: start + along * (places.max() ?? 0),
                normal: flat.normalized)
        }

        /// The height of the largest floor.
        private static func ground(_ planes: [ARPlaneAnchor], below camera: SIMD3<Double>) -> Double? {
            let floors = planes.filter { plane in
                guard plane.alignment == .horizontal else { return false }
                let way = camera.y - center(plane).y
                guard way > 0.5, way < 2.4 else { return false }
                if ARPlaneAnchor.isClassificationSupported {
                    guard case .floor = plane.classification else { return false }
                }
                return plane.planeExtent.width * plane.planeExtent.height > 0.5
            }
            func area(_ plane: ARPlaneAnchor) -> Float {
                plane.planeExtent.width * plane.planeExtent.height
            }
            return floors.max { area($0) < area($1) }.map { center($0).y }
        }

        private static func center(_ plane: ARPlaneAnchor) -> SIMD3<Double> { place(plane.center, plane) }

        private static func normal(_ plane: ARPlaneAnchor) -> SIMD3<Double> {
            let up = plane.transform.columns.1
            return SIMD3<Double>(SIMD3<Float>(up.x, up.y, up.z))
        }

        private static func place(_ point: SIMD3<Float>, _ plane: ARPlaneAnchor) -> SIMD3<Double> {
            let world = plane.transform * SIMD4<Float>(point.x, point.y, point.z, 1)
            return SIMD3<Double>(SIMD3<Float>(world.x, world.y, world.z))
        }

        private static func corners(_ plane: ARPlaneAnchor) -> [SIMD3<Double>] {
            plane.geometry.boundaryVertices.map { place($0, plane) }
        }

        // MARK: Pointing

        func ray(through point: CGPoint) -> Ray? {
            arView.ray(through: point).map {
                Ray(origin: SIMD3<Double>($0.origin), direction: SIMD3<Double>($0.direction))
            }
        }

        func surface(at point: CGPoint) -> ARSurface? {
            // Estimated planes come from LiDAR and include what stands in front of a wall.
            let hit =
                arView.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first
                ?? arView.raycast(from: point, allowing: .existingPlaneInfinite, alignment: .any).first
            guard let hit, let frame = arView.session.currentFrame else { return nil }
            let place = SIMD3<Double>(Transform(matrix: hit.worldTransform).translation)
            let near = frame.anchors.compactMap { $0 as? ARPlaneAnchor }.filter { plane in
                let corners = Self.corners(plane)
                return (0..<3).allSatisfy { axis in
                    let values = corners.map { $0[axis] }
                    guard let low = values.min(), let high = values.max() else { return false }
                    return place[axis] > low - 0.3 && place[axis] < high + 0.3
                }
            }
            return ARSurface(
                point: place,
                around: near.map { FlatSurface(point: Self.center($0), normal: Self.normal($0)) })
        }

        func triangles(near point: PlanPoint, reach: Double) -> [SIMD3<Double>] {
            guard let frame = arView.session.currentFrame else { return [] }
            // Each of them covers a metre or two. Going through all corners of a whole home takes long.
            let close = frame.anchors.compactMap { $0 as? ARMeshAnchor }.filter { anchor in
                let place = SIMD3<Double>(Transform(matrix: anchor.transform).translation)
                return abs(place.x - point.x) < reach + 4 && abs(place.z - point.y) < reach + 4
            }
            return close.flatMap { anchor -> [SIMD3<Double>] in
                let vertices = Self.vertices(anchor)
                let isNear = vertices.contains {
                    abs($0.x - point.x) < reach && abs($0.z - point.y) < reach
                }
                return isNear ? Self.indices(anchor.geometry.faces).map { vertices[$0] } : []
            }
        }

        private static func vertices(_ anchor: ARMeshAnchor) -> [SIMD3<Double>] {
            let source = anchor.geometry.vertices
            let start = source.buffer.contents().advanced(by: source.offset)
            return (0..<source.count).map { index in
                // Packed: a SIMD3 would be read four bytes too far.
                let place = start.advanced(by: index * source.stride)
                    .assumingMemoryBound(to: (Float, Float, Float).self).pointee
                let world = anchor.transform * SIMD4<Float>(place.0, place.1, place.2, 1)
                return [Double(world.x), Double(world.y), Double(world.z)]
            }
        }

        private static func indices(_ faces: ARGeometryElement) -> [Int] {
            let start = faces.buffer.contents()
            return (0..<faces.count * faces.indexCountPerPrimitive).map { index in
                faces.bytesPerIndex == 2
                    ? Int(start.load(fromByteOffset: index * 2, as: UInt16.self))
                    : Int(start.load(fromByteOffset: index * 4, as: UInt32.self))
            }
        }

        // MARK: Stopping

        func stop(saving design: ScanStore.DesignMap?, to store: ScanStore) {
            meter.finish()
            Readings.shared.setTracking(nil)
            guard let design, let frame = arView.session.currentFrame, frame.worldMappingStatus.isGood else {
                arView.session.pause()
                return
            }
            // The map comes from the running session, so that stops afterwards.
            arView.session.getCurrentWorldMap { map, error in
                do {
                    guard let map else { throw error ?? CocoaError(.featureUnsupported) }
                    let data = try NSKeyedArchiver.archivedData(
                        withRootObject: map, requiringSecureCoding: true)
                    try store.saveDesignMap(data, design)
                    Log.info(.ar, "AR map saved, \(data.count / 1024) KB")
                } catch {
                    Log.error(.ar, "AR map not saved: \(error)")
                }
                Task { @MainActor in self.arView.session.pause() }
            }
        }
    }

    extension DeviceARDriver: ARSessionDelegate {
        /// After a call or another app, the home should be where it was.
        nonisolated func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { true }

        nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
            feedInput.show(frame.capturedImage, at: frame.timestamp)
            beforeInput.show(frame.capturedImage, at: frame.timestamp)
        }

        nonisolated func session(_ session: ARSession, didFailWithError error: any Error) {
            Log.error(.ar, "AR session failed: \(error)")
        }
    }

    extension ARFrame.WorldMappingStatus {
        fileprivate var isGood: Bool { self == .mapped || self == .extending }
    }
#endif
