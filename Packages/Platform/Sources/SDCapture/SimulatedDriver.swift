#if targetEnvironment(simulator)
    import SDCore
    import SDPersistence
    import SDScan
    import SDSolve
    import UIKit

    /// Plays back a scan of a demo home: about 15 seconds per room, then a walk through a door.
    @MainActor
    public final class SimulatedDriver: CaptureDriver {
        public var onEvent: ((CaptureEvent) -> Void)?
        public let view = UIView()

        private let rooms: [ScannedRoom]
        private var next = 0
        private var trackingSince = Date.now
        private var captureSince: Date?
        private var playback: Task<Void, Never>?

        private static let secondsInRoom = 14.0
        private static let doorway = DoorwayWatcher.Doorway(center: [0, 0], direction: [1, 0], width: 0.9)

        public init() {
            var scan = SimulatedScan()
            scan.drift = 0.01
            scan.noise = 0.005
            rooms = scan.rooms(of: DemoHome.studio.makeProject().building.floors[0])
            view.backgroundColor = .darkGray
        }

        public func beginTracking(worldMap: URL?) {
            trackingSince = .now
            if worldMap != nil { next = max(next, 1) }  // The first room is already in the map.
        }

        public func startCapture() {
            captureSince = .now
            playback = Task { [weak self] in
                for walls in 1...5 {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled, let self else { return }
                    onEvent?(.roomChanged(walls: walls, doorways: [Self.doorway]))
                }
            }
        }

        public func stopCapture() {
            guard captureSince != nil else { return }
            playback?.cancel()
            captureSince = nil
            let room = rooms[next % rooms.count]
            next += 1
            let part = CapturedPart { info, store in
                try store.saveRaw(Data("{}".utf8), for: info)
                let room = ScannedRoom(
                    id: info.id, walls: room.walls, openings: room.openings, floor: room.floor,
                    suggestedType: room.suggestedType)
                try store.saveRoom(room, captured: Data("{}".utf8), for: info.id)
                return room
            }
            onEvent?(.ended(part, nil))
        }

        public func endTracking() {
            playback?.cancel()
            onEvent = nil
        }

        public func reading() -> CaptureReading {
            guard Date.now.timeIntervalSince(trackingSince) > 1 else {
                return CaptureReading(tracking: .limited)
            }
            let seconds = captureSince.map { Date.now.timeIntervalSince($0) } ?? 0
            let walked = max(seconds - Self.secondsInRoom, 0) * 0.8
            return CaptureReading(tracking: .normal, position: [0, 0.5 - walked])
        }

        public func saveWorldMap(to store: ScanStore) { try? store.saveWorldMap(Data("map".utf8)) }

        public func processSaved(_ part: UUID, in store: ScanStore) async throws -> ScannedRoom {
            throw CocoaError(.fileReadCorruptFile)
        }

        public func alignedRooms(_ parts: [UUID], in store: ScanStore) async -> [ScannedRoom] { [] }
    }
#endif
