import Foundation
import Observation
import SDCore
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
    public private(set) var result: HomeAssembler.Result?
    public private(set) var saveFailed = false

    @ObservationIgnored public var view: UIView { driver.view }
    @ObservationIgnored private let driver: any CaptureDriver
    @ObservationIgnored private let store: ScanStore
    @ObservationIgnored private var coach = ScanCoach()
    @ObservationIgnored private var watcher = DoorwayWatcher()
    @ObservationIgnored private var doorways: [DoorwayWatcher.Doorway] = []
    @ObservationIgnored private var seesPlainWalls = false
    @ObservationIgnored private var captured: CapturedPart?
    @ObservationIgnored private var infos: [UUID: ScanStore.PartInfo] = [:]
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

    public init(store: ScanStore, driver: any CaptureDriver, splitsAtDoorways: Bool) {
        self.store = store
        self.driver = driver
        let parts = store.parts()
        var saved: [UUID: ScannedRoom] = [:]
        for part in parts { saved[part.id] = store.room(part.id) }
        let unprocessed = parts.map(\.id).filter { saved[$0] == nil }
        rooms = saved
        flow = ScanFlow(now: .now, existing: parts.map(\.id), unprocessed: Set(unprocessed))
        flow.splitsAtDoorways = splitsAtDoorways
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

    /// Deletes every scanned part and starts again.
    public func startOver() {
        for part in flow.parts { store.discard(part.id) }
        rooms = [:]
        preview = Building()
        let splits = flow.splitsAtDoorways
        flow = ScanFlow(now: .now)
        flow.splitsAtDoorways = splits
        driver.beginTracking(worldMap: nil)
    }

    // MARK: Actions

    private func perform(_ action: ScanFlow.Action) {
        switch action {
        case .startCapture:
            doorways = []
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
            id: id, startedAt: part.startedAt, seconds: part.seconds, goodTracking: part.goodTracking)
        let store = store
        finish(id) { try await captured.process(info, store) }
    }

    private func processSaved(_ id: UUID) {
        let (driver, store) = (driver, store)
        finish(id) { try await driver.processSaved(id, in: store) }
    }

    private func finish(_ id: UUID, _ work: @escaping @MainActor () async throws -> ScannedRoom) {
        Task {
            do {
                let room = try await work()
                guard flow.parts.contains(where: { $0.id == id }) else {
                    return store.discard(id)  // Removed in the meantime.
                }
                rooms[id] = room
                Log.info(.capture, "Part processed: \(room.walls.count) walls")
            } catch {
                if (error as? CocoaError)?.code == .fileWriteOutOfSpace { saveFailed = true }
                Log.error(.capture, "Part could not be processed: \(error)")
            }
            send(.processed(id, usable: rooms[id] != nil))
            refreshPreview()
        }
    }

    private var readyParts: [UUID] { flow.parts.map(\.id).filter { rooms[$0] != nil } }

    private func refreshPreview() {
        let scans = readyParts.compactMap { rooms[$0] }
        Task { preview = await Self.assemble([scans]).building }
    }

    private func buildHome() {
        let ids = readyParts
        let scans = ids.compactMap { rooms[$0] }
        Task {
            let aligned = await driver.alignedRooms(ids, in: store)
            let home = await Self.assemble(aligned.isEmpty ? [scans] : [aligned, scans])
            Log.info(
                .capture,
                "Home built: \(home.building.roomCount) rooms, \(home.measuredWalls) measured walls, "
                    + "\(home.issues.count) issues")
            result = home
            send(.homeBuilt)
        }
    }

    @concurrent private static func assemble(_ versions: [[ScannedRoom]]) async -> HomeAssembler.Result {
        HomeAssembler().assembleBest(of: versions)
    }

    // MARK: Input

    private func receive(_ event: CaptureEvent) {
        switch event {
        case .roomChanged(let walls, let doorways):
            self.doorways = doorways
            send(.roomChanged(walls: walls))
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
