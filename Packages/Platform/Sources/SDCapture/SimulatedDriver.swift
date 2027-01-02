#if targetEnvironment(simulator)
    import SDCatalog
    import SDCore
    import SDDesign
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

        /// Like a phone on which RoomPlan reports nothing until the room is finished.
        private let isSilent = UserDefaults.standard.bool(forKey: "simulatesSilentScan")

        private static let secondsInRoom = 14.0
        private static let doorway = DoorwayWatcher.Doorway(center: [0, 0], direction: [1, 0], width: 0.9)

        public init() {
            var scan = SimulatedScan()
            scan.drift = 0.01
            scan.noise = 0.005
            let home = DemoHome.studio.makeFurnishedProject()
            scan.objects = home.items.compactMap(ScannedRoom.Object.init)
            rooms = scan.rooms(of: home.building.floors[0])
            view.backgroundColor = .darkGray
        }

        public func beginTracking(worldMap: URL?) {
            trackingSince = .now
            if worldMap != nil { next = max(next, 1) }  // The first room is already in the map.
        }

        public func startCapture() {
            captureSince = .now
            guard !isSilent else { return }
            let objects = rooms[next % rooms.count].objects
            playback = Task { [weak self] in
                for walls in 1...5 {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled, let self else { return }
                    let found = objects.prefix(objects.count * walls / 5).map { ($0.category, 1) }
                    let seen = Seen(
                        walls: walls, doors: walls / 3, furniture: Dictionary(found, uniquingKeysWith: +))
                    onEvent?(.roomChanged(seen, doorways: [Self.doorway]))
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
                    id: info.id, walls: room.walls, openings: room.openings, objects: room.objects,
                    floor: room.floor,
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

    extension ScannedRoom.Object {
        /// What RoomPlan would say about a piece of furniture. Nil for what it doesn't recognize.
        fileprivate init?(_ item: PlacedItem) {
            let category: String
            switch item.shape {
            case .sofa: category = "sofa"
            case .bed: category = "bed"
            case .table: category = "table"
            case .chair, .officeChair, .stool: category = "chair"
            case .cabinet: category = "storage"
            case .television: category = "television"
            case .fridge: category = "refrigerator"
            case .oven: category = "oven"
            case .dishwasher: category = "dishwasher"
            case .washer: category = "washerDryer"
            case .toilet: category = "toilet"
            case .bathtub: category = "bathtub"
            case .insetSink, .kitchenSink, .washbasin, .vanity: category = "sink"
            default: return nil
            }
            self.init(
                category: category, center: item.position, direction: item.along, size: item.size,
                bottom: item.elevation)
        }
    }
#endif
