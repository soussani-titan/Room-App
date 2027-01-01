#if canImport(RoomPlan) && !targetEnvironment(simulator)
    import ARKit
    import Observation
    import RoomPlan
    import SDCore
    import SDDiagnostics

    /// Runs RoomPlan on our own ARSession and records what keeps working alongside it.
    ///
    /// Question under test: do mesh anchors and scene depth survive RoomPlan starting?
    /// If neither shows up within a few seconds, the configuration is applied again while
    /// RoomPlan runs, and the two periods are counted separately.
    @MainActor
    @Observable
    public final class ScanLabController: NSObject {
        public enum Phase: Equatable { case ready, scanning, processing, merging }

        public private(set) var phase = Phase.ready
        public private(set) var current = LabReport.RoomScan(index: 1)
        public private(set) var roomCount = 0
        public private(set) var lastError: String?

        @ObservationIgnored public let captureView: RoomCaptureView
        @ObservationIgnored private let arSession = ARSession()
        @ObservationIgnored private let store: LabStore
        @ObservationIgnored private var rooms: [CapturedRoom] = []
        @ObservationIgnored private var sampling: Task<Void, Never>?
        @ObservationIgnored private var startedAt = Date.now

        private static let reapplyDelay = 8.0

        public init(store: LabStore) {
            self.store = store
            captureView = RoomCaptureView(frame: .zero, arSession: arSession)
            super.init()
            captureView.captureSession.delegate = self
        }

        public func startRoom() {
            guard phase == .ready else { return }
            lastError = nil
            if rooms.isEmpty {
                store.removeScanFiles()
                store.update {
                    $0.scan = []
                    $0.merge = nil
                }
                arSession.run(Self.configuration())
            }
            current = LabReport.RoomScan(index: rooms.count + 1)
            startedAt = .now
            phase = .scanning
            captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
            sampling = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                    self?.sample()
                }
            }
            Log.info(.lab, "Room \(current.index) started")
        }

        /// Ends the room but keeps tracking alive for the next one.
        public func finishRoom() {
            guard phase == .scanning else { return }
            phase = .processing
            sampling?.cancel()
            current.seconds = Date.now.timeIntervalSince(startedAt)
            captureView.captureSession.stop(pauseARSession: false)
        }

        public func mergeRooms() {
            guard phase == .ready, rooms.count > 1 else { return }
            phase = .merging
            let rooms = rooms
            let folder = store.folder
            Task {
                let start = Date.now
                do {
                    let walls = try await Self.merge(rooms, into: folder)
                    let seconds = Date.now.timeIntervalSince(start)
                    store.update { $0.merge = .init(rooms: rooms.count, walls: walls, seconds: seconds) }
                    Log.info(.lab, "Merged \(rooms.count) rooms")
                } catch {
                    lastError = error.localizedDescription
                    let seconds = Date.now.timeIntervalSince(start)
                    store.update {
                        $0.merge = .init(
                            rooms: rooms.count, walls: 0, seconds: seconds, error: "\(error)")
                    }
                    Log.error(.lab, "Merge failed: \(error)")
                }
                phase = .ready
            }
        }

        public func close() {
            sampling?.cancel()
            if phase == .scanning { captureView.captureSession.stop(pauseARSession: true) }
            arSession.pause()
        }

        private static func configuration() -> ARWorldTrackingConfiguration {
            let configuration = ARWorldTrackingConfiguration()
            if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
                configuration.sceneReconstruction = .meshWithClassification
            }
            if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                configuration.frameSemantics.insert(.sceneDepth)
            }
            return configuration
        }

        private func sample() {
            guard phase == .scanning, let frame = arSession.currentFrame else { return }
            let meshes = frame.anchors.count { $0 is ARMeshAnchor }
            let hasDepth = frame.sceneDepth != nil
            current.totalSamples += 1
            if case .normal = frame.camera.trackingState {} else { current.limitedTrackingSamples += 1 }
            if current.configurationReapplied {
                current.meshAnchorsAfterReapply = max(current.meshAnchorsAfterReapply, meshes)
                current.depthSeenAfterReapply = current.depthSeenAfterReapply || hasDepth
            } else {
                current.meshAnchorsBeforeReapply = max(current.meshAnchorsBeforeReapply, meshes)
                current.depthSeenBeforeReapply = current.depthSeenBeforeReapply || hasDepth
                let missing = current.meshAnchorsBeforeReapply == 0 || !current.depthSeenBeforeReapply
                if missing, Date.now.timeIntervalSince(startedAt) > Self.reapplyDelay {
                    arSession.run(Self.configuration())
                    current.configurationReapplied = true
                    Log.info(.lab, "Re-applied AR configuration during the scan")
                }
            }
            let thermal = ProcessInfo.processInfo.thermalState
            if thermal.rawValue > Self.rank(current.worstThermalState) {
                current.worstThermalState = Self.thermalNames[min(thermal.rawValue, 3)]
            }
        }

        private static let thermalNames = ["nominal", "fair", "serious", "critical"]
        private static func rank(_ name: String) -> Int { thermalNames.firstIndex(of: name) ?? 0 }

        private func received(_ data: CapturedRoomData, error: String?) {
            // RoomPlan can also end a scan by itself, for example when the phone is too hot.
            sampling?.cancel()
            if phase == .scanning { current.seconds = Date.now.timeIntervalSince(startedAt) }
            phase = .processing
            current.error = error
            lastError = error
            let index = current.index
            let folder = store.folder
            saveWorldMap()
            Task {
                do {
                    let room = try await Self.process(data, index: index, folder: folder)
                    rooms.append(room)
                    roomCount = rooms.count
                    current.walls = room.walls.count
                    current.doors = room.doors.count
                    current.windows = room.windows.count
                    current.openings = room.openings.count
                    current.objects = room.objects.count
                } catch {
                    current.error = current.error ?? "\(error)"
                    lastError = error.localizedDescription
                    Log.error(.lab, "Room \(index) failed: \(error)")
                }
                let result = current
                store.update { $0.scan.append(result) }
                phase = .ready
            }
        }

        private func saveWorldMap() {
            let url = store.worldMapURL
            let index = current.index
            arSession.getCurrentWorldMap { map, error in
                var bytes: Int?
                do {
                    guard let map else { throw error ?? CocoaError(.featureUnsupported) }
                    let data = try NSKeyedArchiver.archivedData(
                        withRootObject: map, requiringSecureCoding: true)
                    try data.write(to: url, options: .atomic)
                    bytes = data.count
                } catch {
                    Log.error(.lab, "World map not saved: \(error)")
                }
                let size = bytes
                Task { @MainActor [weak self] in self?.recordWorldMap(bytes: size, room: index) }
            }
        }

        /// The map can arrive before or after the room itself has been stored.
        private func recordWorldMap(bytes: Int?, room: Int) {
            if current.index == room { current.worldMapBytes = bytes }
            store.update { report in
                if let position = report.scan.firstIndex(where: { $0.index == room }) {
                    report.scan[position].worldMapBytes = bytes
                }
            }
        }

        /// Saves raw data first, so a processing failure never loses the scan.
        private nonisolated static func process(
            _ data: CapturedRoomData, index: Int, folder: URL
        ) async throws -> CapturedRoom {
            try JSONEncoder().encode(data).write(to: folder.appending(path: "room-\(index)-raw.json"))
            let room = try await RoomBuilder(options: [.beautifyObjects]).capturedRoom(from: data)
            try JSONEncoder().encode(room).write(to: folder.appending(path: "room-\(index).json"))
            return room
        }

        private nonisolated static func merge(_ rooms: [CapturedRoom], into folder: URL) async throws -> Int {
            let structure = try await StructureBuilder(options: [.beautifyObjects])
                .capturedStructure(from: rooms)
            try JSONEncoder().encode(structure).write(to: folder.appending(path: "structure.json"))
            return structure.walls.count
        }
    }

    extension ScanLabController: RoomCaptureSessionDelegate {
        public nonisolated func captureSession(
            _ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction
        ) {
            let name = String(describing: instruction)
            Task { @MainActor in current.instructions[name, default: 0] += 1 }
        }

        public nonisolated func captureSession(
            _ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?
        ) {
            let message = error.map { "\($0)" }
            Task { @MainActor in received(data, error: message) }
        }
    }
#endif
