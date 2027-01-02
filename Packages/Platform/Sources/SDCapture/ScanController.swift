import Foundation
import Observation
import SDCore
import SDDesign
import SDDiagnostics
import SDPersistence
import SDScan
import SDSolve
import UIKit

/// Connects the scan flow to the hardware and to storage.
@MainActor
@Observable
public final class ScanController {
    public private(set) var flow: ScanFlow
    public private(set) var tip = ScanCoach.Tip.findPosition
    /// The home so far, rebuilt after every part.
    public private(set) var preview = Building()
    public private(set) var result: ScannedHome?
    /// To be stored once the user has accepted `result`.
    public private(set) var outcome: ScanStore.Built?
    public private(set) var saveFailed = false
    /// What was recognized in the current room.
    public private(set) var seen = Seen()
    /// The room being scanned again. Nil when looking for new rooms.
    public let replacing: Room.ID?

    @ObservationIgnored public var view: UIView { driver.view }
    @ObservationIgnored private let driver: any CaptureDriver
    @ObservationIgnored private let store: ScanStore
    @ObservationIgnored private var coach = ScanCoach()
    @ObservationIgnored private var watcher = DoorwayWatcher()
    @ObservationIgnored private var northFinder = NorthFinder()
    @ObservationIgnored private var doorways: [DoorwayWatcher.Doorway] = []
    @ObservationIgnored private var seesPlainWalls = false
    @ObservationIgnored private var captured: CapturedPart?
    /// The home as the user left it.
    @ObservationIgnored private var before: ScannedHome.Before
    /// What the home was built from.
    @ObservationIgnored private var built: ScanStore.Built
    /// The room each part shows.
    @ObservationIgnored private var roomIDs: [UUID: Room.ID] = [:]
    @ObservationIgnored private var rooms: [UUID: ScannedRoom] = [:]
    @ObservationIgnored private var sampling: Task<Void, Never>?

    /// False on devices without LiDAR.
    public static var isSupported: Bool {
        #if targetEnvironment(simulator)
            true
        #else
            DeviceEnvironment.roomPlanSupported
        #endif
    }

    public static func makeDriver() -> (any CaptureDriver)? {
        guard isSupported else { return nil }
        #if targetEnvironment(simulator)
            return SimulatedDriver()
        #else
            return RoomPlanDriver()
        #endif
    }

    public init(
        store: ScanStore, driver: any CaptureDriver, project: Project, replacing: Room.ID? = nil,
        splitsAtDoorways: Bool
    ) {
        let scannedItems = store.built?.items ?? []
        let scanned = Set(scannedItems)
        self.store = store
        self.driver = driver
        let home = store.built?.isForNewHome == true ? Building() : project.building
        before = .init(
            home: home, items: project.items, scannedItems: scannedItems, built: store.built?.home,
            isFurnished: project.designs.contains { !scanned.isSuperset(of: $0.items) })
        let parts = store.parts()
        // An open kitchen was scanned as a part of the living room, so both are scanned again.
        let replacing = replacing.map { OpenAreas.scannedRoom(of: $0, among: parts.map(\.room)) }
        self.replacing = replacing
        let existing = Set(home.floors.flatMap(\.rooms).map(\.id))
        // Homes from before 0.3.1 don't say which parts they used.
        built =
            home.isEmpty
            ? .init(parts: [], home: nil)
            : store.built
                ?? .init(parts: Set(parts.filter { existing.contains($0.room) }.map(\.id)), home: nil)
        var saved: [UUID: ScannedRoom] = [:]
        for part in parts { saved[part.id] = store.room(part) }
        for part in parts { roomIDs[part.id] = part.room }
        let unprocessed = parts.map(\.id).filter { saved[$0] == nil }
        rooms = saved
        flow = ScanFlow(now: .now, existing: parts.map(\.id), unprocessed: Set(unprocessed))
        flow.splitsAtDoorways = splitsAtDoorways && replacing == nil
    }

    /// Starts tracking, and finishes processing that was cut short last time.
    public func begin() {
        guard sampling == nil else { return }
        driver.onEvent = { [weak self] in self?.receive($0) }
        for part in flow.parts where part.status == .processing { processSaved(part.id) }
        refreshPreview()
        relocate()
        sampling = Task { [weak self] in
            while !Task.isCancelled {
                self?.sample()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        Log.info(.capture, "Scan opened with \(flow.parts.count) earlier parts")
    }

    public func end() {
        sampling?.cancel()
        driver.endTracking()
    }

    public func send(_ event: ScanFlow.Event) {
        let before = flow.phase
        let actions = flow.handle(event)
        if flow.phase != before { Log.info(.capture, "Scan phase: \(flow.phase)") }
        for action in actions { perform(action) }
    }

    /// Deletes every scanned part and starts again. The new scan then replaces the home.
    public func startOver() {
        do {
            try store.startOver()
        } catch {
            saveFailed = true
            Log.error(.storage, "Could not start over: \(error)")
            return
        }
        before.home = Building()
        before.built = nil
        built = .init(parts: [], home: nil)
        rooms = [:]
        roomIDs = [:]
        preview = Building()
        let splits = flow.splitsAtDoorways
        flow = ScanFlow(now: .now)
        flow.splitsAtDoorways = splits
        northFinder = NorthFinder()
        driver.beginTracking(worldMap: nil)
    }

    // MARK: Actions

    private func perform(_ action: ScanFlow.Action) {
        switch action {
        case .startCapture:
            doorways = []
            seen = Seen()
            seesPlainWalls = false
            watcher.reset()
            driver.startCapture()
        case .stopCapture:
            driver.stopCapture()
        case .relocate:
            relocate()
        case .process(let id):
            process(id)
        case .discard(let id):
            captured = nil
            rooms[id] = nil
            store.discard(id)
            refreshPreview()
        case .buildHome:
            buildHome()
        }
    }

    private func relocate() {
        northFinder = NorthFinder()
        if flow.parts.isEmpty {
            driver.beginTracking(worldMap: nil)
        } else if store.hasWorldMap {
            driver.beginTracking(worldMap: store.worldMapURL)
        } else {
            send(.positionLost)
        }
    }

    private func process(_ id: UUID) {
        guard let captured, let part = flow.parts.first(where: { $0.id == id }) else { return }
        self.captured = nil
        driver.saveWorldMap(to: store)
        let info = ScanStore.PartInfo(
            id: id, startedAt: part.startedAt, seconds: part.seconds, goodTracking: part.goodTracking,
            replaces: replacing)
        roomIDs[id] = info.room
        let store = store
        finish(id) { try await captured.process(info, store) }
    }

    private func processSaved(_ id: UUID) {
        let (driver, store) = (driver, store)
        finish(id) { try await driver.processSaved(id, in: store) }
    }

    private func finish(_ id: UUID, _ work: @escaping @MainActor () async throws -> ScannedRoom) {
        Task {
            var loss: ScanFlow.Loss?
            do {
                var room = try await work()
                room.id = roomIDs[id] ?? id
                guard flow.parts.contains(where: { $0.id == id }) else {
                    return store.discard(id)  // Removed in the meantime.
                }
                if room.walls.isEmpty { loss = .noWalls } else { rooms[id] = room }
                Log.info(.capture, "Part processed: \(room.walls.count) walls")
            } catch {
                if (error as? CocoaError)?.code == .fileWriteOutOfSpace { saveFailed = true }
                Log.error(.capture, "Part could not be processed: \(error)")
                loss = .unreadable(error.localizedDescription)
            }
            send(loss.map { .lost(id, $0) } ?? .processed(id))
            refreshPreview()
        }
    }

    private var readyParts: [UUID] { flow.parts.map(\.id).filter { rooms[$0] != nil } }

    private func refreshPreview() {
        let scans = currentParts.compactMap { rooms[$0] }
        Task { preview = await Self.assemble(scans) }
    }

    /// The parts a home needs: of a room scanned twice, only the newer one.
    private var currentParts: [UUID] {
        let newest = Dictionary(readyParts.map { (roomIDs[$0] ?? $0, $0) }, uniquingKeysWith: { $1 })
        return readyParts.filter { newest[roomIDs[$0] ?? $0] == $0 }
    }

    private func buildHome() {
        let old = readyParts.filter(built.parts.contains).compactMap { rooms[$0] }
        let new = readyParts.filter { !built.parts.contains($0) }.compactMap { rooms[$0] }
        let before = before
        let parts = Set(readyParts)
        let north = northFinder.north
        Log.info(.capture, "Compass: \(north == nil ? "no clear north" : "north found")")
        Task {
            var aligned = before.isUntouched ? await driver.alignedRooms(currentParts, in: store) : []
            for index in aligned.indices {
                aligned[index].id = roomIDs[aligned[index].id] ?? aligned[index].id
            }
            let scanned = await Self.update(before, old: old, new: new, aligned: aligned, north: north)
            let result = scanned.assembly
            Log.info(
                .capture,
                "Home \(scanned.isRebuilt ? "built" : "updated"): \(result.building.roomCount) rooms, "
                    + "\(result.measuredWalls) measured walls, \(result.issues.count) issues, "
                    + "\(scanned.furniture.count) pieces of furniture")
            self.result = scanned
            outcome = .init(
                parts: parts, home: scanned.isRebuilt ? result.building : nil, items: scanned.scannedItems)
            send(.homeBuilt)
        }
    }

    @concurrent private static func update(
        _ before: ScannedHome.Before, old: [ScannedRoom], new: [ScannedRoom], aligned: [ScannedRoom],
        north: Double?
    ) async -> ScannedHome {
        ScannedHome(before, old: old, new: new, aligned: aligned, north: north)
    }

    @concurrent private static func assemble(_ scans: [ScannedRoom]) async -> Building {
        HomeAssembler().assembleBest(of: [scans]).building
    }

    // MARK: Input

    private func receive(_ event: CaptureEvent) {
        switch event {
        case .roomChanged(let seen, let doorways):
            self.doorways = doorways
            if seen != self.seen { self.seen = seen }
            send(.roomChanged(walls: seen.walls))
        case .plainWalls(let isPlain):
            seesPlainWalls = isPlain
        case .ended(let part, let problem):
            captured = part
            send(.captureEnded(problem))
        }
    }

    private func sample() {
        let reading = driver.reading()
        send(.clock(.now))
        if flow.phase == .scanning, reading.tracking == .normal, let north = reading.north {
            northFinder.add(north)
        }
        if reading.tracking != flow.tracking { send(.tracking(reading.tracking)) }
        let heat = ScanFlow.Heat(rawValue: ProcessInfo.processInfo.thermalState.rawValue) ?? .normal
        if heat != flow.heat { send(.heat(heat)) }
        if flow.phase == .scanning, reading.tracking == .normal, let position = reading.position,
            watcher.update(position: position, doorways: doorways)
        {
            send(.leftThroughDoorway)
        }
        coach.update(flow, seesPlainWalls: seesPlainWalls, now: .now)
        if coach.tip != tip { tip = coach.tip }
    }
}
