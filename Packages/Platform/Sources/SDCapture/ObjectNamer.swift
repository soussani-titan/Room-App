#if canImport(RoomPlan) && !targetEnvironment(simulator)
    import ARKit
    import CoreImage
    import RoomPlan
    import SDCore
    import SDDiagnostics
    import Synchronization
    import Vision

    /// Looks at things RoomPlan has no word for, with the phone's own image recognition. Nothing
    /// leaves the phone, and no picture is kept.
    final class ObjectNamer: Sendable {
        private struct State {
            var sightings = Sightings()
            var isLooking = false
            var last = 0.0
        }

        private let state = Mutex(State())
        private let queue = DispatchQueue(label: "objects", qos: .utility)
        private static let pause = 0.7
        /// Farther away, a picture shows more of the room than of the thing.
        private static let reach: Float = 4.5

        /// Core Video's pictures may be read anywhere.
        private struct Picture: @unchecked Sendable {
            let image: CVPixelBuffer
            let crop: Sightings.Crop
            let turn: CGImagePropertyOrientation
        }

        func reset() { state.withLock { $0.sightings = Sightings() } }

        /// - Returns: what was seen since the last reset.
        func finish() -> Sightings {
            state.withLock { state in
                defer { state.sightings = Sightings() }
                return state.sightings
            }
        }

        var sightings: Sightings { state.withLock { $0.sightings } }

        /// Takes one look at the unclear thing that was looked at least. Returns at once.
        func look(at room: CapturedRoom, in frame: ARFrame) {
            let isHot = ProcessInfo.processInfo.thermalState.rawValue >= 2
            guard !isHot, case .normal = frame.camera.trackingState else { return }
            let now = frame.timestamp
            let known: Sightings? = state.withLock { state in
                guard !state.isLooking, abs(now - state.last) > Self.pause else { return nil }
                (state.isLooking, state.last) = (true, now)
                return state.sightings
            }
            guard let known else { return }
            let unclear = room.objects.filter { Sightings.isUnclear($0.category.name) }
                .map { (object: $0, looks: known.looks(at: $0.middle)) }
                .filter { $0.looks < Sightings.mostLooks }
                .sorted { $0.looks < $1.looks }
            for (object, _) in unclear {
                guard let crop = Self.crop(object, in: frame) else { continue }
                let picture = Picture(
                    image: frame.capturedImage, crop: crop, turn: Self.turn(frame.camera.transform))
                let center = object.middle
                queue.async { [self] in
                    let labels = Self.labels(picture)
                    state.withLock { state in
                        if let labels { state.sightings.add(labels, at: center) }
                        state.isLooking = false
                    }
                }
                return
            }
            state.withLock { $0.isLooking = false }
        }

        private static func crop(_ object: CapturedRoom.Object, in frame: ARFrame) -> Sightings.Crop? {
            let size = frame.camera.imageResolution
            let toCamera = frame.camera.transform.inverse
            var corners: [PlanPoint] = []
            for index in 0..<8 {
                let sign = SIMD3<Float>(
                    index & 1 == 0 ? -0.5 : 0.5, index & 2 == 0 ? -0.5 : 0.5, index & 4 == 0 ? -0.5 : 0.5)
                let world = object.transform * SIMD4<Float>(object.dimensions * sign, 1)
                let ahead = -(toCamera * world).z
                guard ahead > 0.1, ahead < reach else { return nil }
                let point = frame.camera.projectPoint(
                    SIMD3<Float>(world.x, world.y, world.z), orientation: .landscapeRight, viewportSize: size)
                corners.append([Double(point.x), Double(point.y)])
            }
            return Sightings.crop(corners, in: [Double(size.width), Double(size.height)])
        }

        /// How the picture has to be turned to stand upright. The sensor lies on its side.
        private static func turn(_ camera: simd_float4x4) -> CGImagePropertyOrientation {
            let (right, up) = (camera.columns.0.y, camera.columns.1.y)
            if abs(up) >= abs(right) { return up > 0 ? .up : .down }
            return right < 0 ? .right : .left
        }

        private static func labels(_ picture: Picture) -> [String: Double]? {
            let whole = CIImage(cvPixelBuffer: picture.image)
            let crop = picture.crop
            // Core Image counts from the bottom.
            let part = CGRect(
                x: crop.x, y: whole.extent.height - crop.y - crop.height, width: crop.width,
                height: crop.height
            ).integral.intersection(whole.extent)
            let image = whole.cropped(to: part)
                .transformed(by: CGAffineTransform(translationX: -part.minX, y: -part.minY))
            let request = VNClassifyImageRequest()
            do {
                try VNImageRequestHandler(ciImage: image, orientation: picture.turn).perform([request])
            } catch {
                Log.error(.capture, "Image recognition failed: \(error)")
                return nil
            }
            let found = (request.results ?? []).filter { Sightings.names[$0.identifier] != nil }
            return Dictionary(
                found.map { ($0.identifier, Double($0.confidence)) }, uniquingKeysWith: { first, _ in first })
        }
    }

    extension CapturedRoom.Object {
        fileprivate var middle: SIMD3<Double> {
            let place = transform.columns.3
            return [Double(place.x), Double(place.y), Double(place.z)]
        }
    }
#endif
