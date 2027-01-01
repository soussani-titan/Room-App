#if canImport(RoomPlan) && !targetEnvironment(simulator)
    import ARKit
    import RoomPlan
    import SDCore
    import SDDiagnostics
    import SDPersistence
    import SDScan
    import UIKit

    /// Runs RoomPlan on one ARSession for the whole home, so all rooms share coordinates.
    @MainActor
    public final class RoomPlanDriver: NSObject, CaptureDriver {
        public var onEvent: ((CaptureEvent) -> Void)?
        public var view: UIView { captureView }

        private let arSession = ARSession()
        private let captureView: RoomCaptureView
        private let presentation = NoPresentation()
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
        }

        public func startCapture() {
            captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
        }

        public func stopCapture() { captureView.captureSession.stop(pauseARSession: false) }

        public func endTracking() {
            onEvent = nil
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
            return CaptureReading(tracking: tracking, position: [Double(position.x), Double(position.z)])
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
            let data = try JSONDecoder().decode(CapturedRoomData.self, from: store.raw(part))
            return try await build(data, part: part, in: store)
        }

        /// Saves the raw data first, so a failure later never costs the scan.
        @concurrent fileprivate static func save(
            _ data: CapturedRoomData, part: ScanStore.PartInfo, in store: ScanStore
        ) async throws -> ScannedRoom {
            try store.saveRaw(JSONEncoder().encode(data), for: part)
            return try await build(data, part: part.id, in: store)
        }

        private nonisolated static func build(
            _ data: CapturedRoomData, part: UUID, in store: ScanStore
        ) async throws -> ScannedRoom {
            let captured = try await RoomBuilder(options: [.beautifyObjects]).capturedRoom(from: data)
            let room = ScannedRoom(captured, id: part)
            try store.saveRoom(room, captured: JSONEncoder().encode(captured), for: part)
            return room
        }

        @concurrent private static func align(
            _ parts: [UUID], in store: ScanStore
        ) async throws -> [ScannedRoom] {
            let rooms = try parts.map {
                try JSONDecoder().decode(CapturedRoom.self, from: store.captured($0))
            }
            let structure = try await StructureBuilder(options: [.beautifyObjects])
                .capturedStructure(from: rooms)
            guard structure.rooms.count == rooms.count else { return [] }
            let ids = Dictionary(
                zip(rooms.map(\.identifier), parts), uniquingKeysWith: { first, _ in first })
            let isMatched = structure.rooms.allSatisfy { ids[$0.identifier] != nil }
            return structure.rooms.enumerated().map { index, room in
                ScannedRoom(room, id: isMatched ? ids[room.identifier]! : parts[index])
            }
        }
    }

    extension RoomPlanDriver: RoomCaptureSessionDelegate {
        public nonisolated func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
            let walls = room.walls.count
            let doorways = room.doorways
            Task { @MainActor in onEvent?(.roomChanged(walls: walls, doorways: doorways)) }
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
            let part = CapturedPart { info, store in
                try await RoomPlanDriver.save(data, part: info, in: store)
            }
            Task { @MainActor in onEvent?(.ended(part, problem)) }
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
