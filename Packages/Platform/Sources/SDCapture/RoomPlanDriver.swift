#if canImport(RoomPlan) && !targetEnvironment(simulator)
    import ARKit
    import CoreMotion
    import RoomPlan
    import SDCore
    import SDDiagnostics
    import SDPersistence
    import SDScan
    import Synchronization
    import UIKit

    /// Runs RoomPlan on one ARSession for the whole home, so all rooms share coordinates.
    @MainActor
    public final class RoomPlanDriver: NSObject, CaptureDriver {
        public var onEvent: ((CaptureEvent) -> Void)?
        public var view: UIView { captureView }

        private let arSession = ARSession()
        private let motion = CMMotionManager()
        private let captureView: RoomCaptureView
        private let presentation = NoPresentation()
        /// RoomPlan's running result. If processing the raw data fails, the room is made from this.
        private nonisolated let live = Mutex<(room: CapturedRoom?, updates: Int)>((nil, 0))
        private nonisolated let namer = ObjectNamer()
        /// Frames up to this time belong to the tracking before the last restart.
        private var staleUntil = 0.0

        override public init() {
            captureView = RoomCaptureView(frame: .zero, arSession: arSession)
            super.init()
            captureView.captureSession.delegate = self
            captureView.delegate = presentation
        }

        public func beginTracking(worldMap: URL?) {
            staleUntil = arSession.currentFrame?.timestamp ?? 0
            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal, .vertical]
            if let worldMap {
                do {
                    configuration.initialWorldMap = try NSKeyedUnarchiver.unarchivedObject(
                        ofClass: ARWorldMap.self, from: Data(contentsOf: worldMap))
                } catch {
                    Log.error(.capture, "World map unreadable: \(error)")
                }
            }
            arSession.run(configuration, options: [.resetTracking, .removeExistingAnchors])
            if CMMotionManager.availableAttitudeReferenceFrames().contains(.xMagneticNorthZVertical) {
                motion.deviceMotionUpdateInterval = 0.1
                motion.startDeviceMotionUpdates(using: .xMagneticNorthZVertical)
            }
        }

        public func startCapture() {
            live.withLock { $0 = (nil, 0) }
            namer.reset()
            captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
        }

        public func stopCapture() { captureView.captureSession.stop(pauseARSession: false) }

        public func endTracking() {
            onEvent = nil
            motion.stopDeviceMotionUpdates()
            captureView.captureSession.stop(pauseARSession: true)
            arSession.pause()
        }

        public func reading() -> CaptureReading {
            guard let frame = arSession.currentFrame, frame.timestamp > staleUntil else {
                return CaptureReading(tracking: .unavailable)
            }
            let position = frame.camera.transform.columns.3
            let tracking: ScanFlow.Tracking =
                switch frame.camera.trackingState {
                case .normal: .normal
                case .limited: .limited
                case .notAvailable: .unavailable
                }
            return CaptureReading(
                tracking: tracking, position: [Double(position.x), Double(position.z)],
                north: north(frame.camera.transform))
        }

        private func north(_ camera: simd_float4x4) -> Double? {
            guard let motion = motion.deviceMotion,
                [.medium, .high].contains(motion.magneticField.accuracy)
            else { return nil }
            func direction(_ column: SIMD4<Float>) -> SIMD3<Double> {
                [Double(column.x), Double(column.y), Double(column.z)]
            }
            // The first column of the attitude is where north is, seen from the phone.
            let attitude = motion.attitude.rotationMatrix
            return NorthFinder.north(
                [attitude.m11, attitude.m21, attitude.m31],
                down: [motion.gravity.x, motion.gravity.y, motion.gravity.z],
                camera: (
                    direction(camera.columns.0), direction(camera.columns.1), direction(camera.columns.2)
                ))
        }

        public func saveWorldMap(to store: ScanStore) {
            arSession.getCurrentWorldMap { map, error in
                do {
                    guard let map else { throw error ?? CocoaError(.featureUnsupported) }
                    let data = try NSKeyedArchiver.archivedData(
                        withRootObject: map, requiringSecureCoding: true)
                    try store.saveWorldMap(data)
                    Log.info(.capture, "World map saved, \(data.count / 1024) KB")
                } catch {
                    Log.error(.capture, "World map not saved: \(error)")
                }
            }
        }

        public func processSaved(_ part: UUID, in store: ScanStore) async throws -> ScannedRoom {
            try await Self.reprocess(part, in: store)
        }

        public func alignedRooms(_ parts: [UUID], in store: ScanStore) async -> [ScannedRoom] {
            guard parts.count > 1 else { return [] }
            do {
                return try await Self.align(parts, in: store)
            } catch {
                // The rooms still share coordinates, so the home can be built without this.
                Log.error(.capture, "RoomPlan could not line up the rooms: \(error)")
                return []
            }
        }

        // MARK: Off the main thread

        @concurrent private static func reprocess(
            _ part: UUID, in store: ScanStore
        ) async throws -> ScannedRoom {
            let data = try Coding.decoder.decode(CapturedRoomData.self, from: store.raw(part))
            let sightings = store.parts().first { $0.id == part }?.sightings
            return try await build(data, live: nil, sightings, part: part, in: store)
        }

        /// Saves the raw data first, so a failure later never costs the scan. And when that can't be
        /// saved, the room still can.
        @concurrent fileprivate static func save(
            _ data: CapturedRoomData, live: CapturedRoom?, part: ScanStore.PartInfo, in store: ScanStore
        ) async throws -> ScannedRoom {
            do {
                try store.saveRaw(Coding.encoder.encode(data), for: part)
            } catch {
                Log.error(.capture, "Raw scan not saved: \(error)")
                try store.saveInfo(part)
            }
            return try await build(data, live: live, part.sightings, part: part.id, in: store)
        }

        private nonisolated static func build(
            _ data: CapturedRoomData, live: CapturedRoom?, _ sightings: Sightings?, part: UUID,
            in store: ScanStore
        ) async throws -> ScannedRoom {
            var captured: CapturedRoom
            do {
                captured = try await RoomBuilder(options: [.beautifyObjects]).capturedRoom(from: data)
                Log.info(
                    .capture,
                    "Room built: \(captured.walls.count) walls, \(captured.doors.count) doors, "
                        + "\(captured.windows.count) windows, \(captured.objects.count) objects")
                if captured.walls.isEmpty, let live, !live.walls.isEmpty { captured = live }
            } catch {
                Log.error(.capture, "RoomPlan could not build the room: \(error)")
                guard let live, !live.walls.isEmpty else { throw error }
                Log.info(.capture, "Using the running result with \(live.walls.count) walls")
                captured = live
            }
            let found = ScannedRoom(captured, id: part)
            let room = sightings?.naming(found) ?? found
            let named = zip(room.objects, found.objects).filter { $0 != $1 }.map {
                $0.0.kind ?? $0.0.category
            }
            Log.info(.capture, "Recognized by looking: \(named.sorted().joined(separator: ", "))")
            // Only lining up with other rooms needs RoomPlan's own version.
            let own = try? Coding.encoder.encode(captured)
            if own == nil { Log.error(.capture, "RoomPlan's room not saved") }
            try store.saveRoom(room, captured: own, for: part)
            return room
        }

        @concurrent private static func align(
            _ parts: [UUID], in store: ScanStore
        ) async throws -> [ScannedRoom] {
            let rooms = try parts.map {
                try Coding.decoder.decode(CapturedRoom.self, from: store.captured($0))
            }
            let structure = try await StructureBuilder(options: [.beautifyObjects])
                .capturedStructure(from: rooms)
            guard structure.rooms.count == rooms.count else { return [] }
            let ids = Dictionary(
                zip(rooms.map(\.identifier), parts), uniquingKeysWith: { first, _ in first })
            let isMatched = structure.rooms.allSatisfy { ids[$0.identifier] != nil }
            let sightings = Dictionary(
                store.parts().map { ($0.id, $0.sightings) }, uniquingKeysWith: { first, _ in first })
            return structure.rooms.enumerated().map { index, room in
                let id = isMatched ? ids[room.identifier]! : parts[index]
                let found = ScannedRoom(room, id: id)
                return (sightings[id] ?? nil)?.naming(found) ?? found
            }
        }
    }

    extension RoomPlanDriver: RoomCaptureSessionDelegate {
        public nonisolated func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
            live.withLock { $0 = (room, $0.updates + 1) }
            if let frame = session.arSession.currentFrame { namer.look(at: room, in: frame) }
            let (seen, doorways) = (room.seen(namer.sightings), room.doorways)
            Task { @MainActor in onEvent?(.roomChanged(seen, doorways: doorways)) }
        }

        public nonisolated func captureSession(
            _ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction
        ) {
            let isPlain = instruction == .lowTexture
            Task { @MainActor in onEvent?(.plainWalls(isPlain)) }
        }

        public nonisolated func captureSession(
            _ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?
        ) {
            let problem = error.map(ScanFlow.Problem.init)
            if let error { Log.error(.capture, "Room capture ended: \(error)") }
            let (live, updates) = live.withLock { last in
                defer { last = (nil, 0) }
                return (last.room, last.updates)
            }
            Log.info(
                .capture, "Room capture ended after \(updates) updates, \(live?.walls.count ?? 0) walls seen")
            let sightings = namer.finish()
            let part = CapturedPart { info, store in
                var info = info
                info.sightings = sightings
                return try await RoomPlanDriver.save(data, live: live, part: info, in: store)
            }
            Task { @MainActor in onEvent?(.ended(part, problem)) }
        }
    }

    /// Scans can hold infinite numbers, which plain JSON refuses.
    private enum Coding {
        static var encoder: JSONEncoder {
            let encoder = JSONEncoder()
            encoder.nonConformingFloatEncodingStrategy = .convertToString(
                positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
            return encoder
        }
        static var decoder: JSONDecoder {
            let decoder = JSONDecoder()
            decoder.nonConformingFloatDecodingStrategy = .convertFromString(
                positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
            return decoder
        }
    }

    extension ScanFlow.Problem {
        fileprivate init(_ error: any Error) {
            self =
                switch error as? RoomCaptureSession.CaptureError {
                case .deviceTooHot: .tooHot
                case .exceedSceneSizeLimit: .tooLarge
                case .worldTrackingFailure: .tracking
                case .deviceNotSupported: .unsupported
                default: .other
                }
        }
    }

    /// Stops RoomPlan's view from processing and presenting each room itself. We do that in the
    /// background while the next room is scanned.
    @objc(SDNoPresentation)  // The protocol requires NSCoding, which needs a stable name.
    private final class NoPresentation: NSObject, RoomCaptureViewDelegate {
        override init() { super.init() }
        required init?(coder: NSCoder) { super.init() }
        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent data: CapturedRoomData, error: (any Error)?) -> Bool { false }
    }
#endif
