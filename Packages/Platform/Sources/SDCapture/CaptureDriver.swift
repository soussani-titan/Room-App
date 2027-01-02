import SDCore
import SDPersistence
import SDScan
import UIKit

/// What a scan needs from the hardware. RoomPlan implements it on the phone; the Simulator,
/// which has no camera, uses a simulated home.
@MainActor
public protocol CaptureDriver: AnyObject {
    var view: UIView { get }
    var onEvent: ((CaptureEvent) -> Void)? { get set }

    /// Starts tracking. With a map, positions match the session in which it was saved.
    func beginTracking(worldMap: URL?)
    func startCapture()
    func stopCapture()
    func endTracking()
    func reading() -> CaptureReading
    /// Saves what the phone knows about the surroundings, to find its position again later.
    func saveWorldMap(to store: ScanStore)
    /// Processes a part whose raw data was saved before the app closed.
    func processSaved(_ part: UUID, in store: ScanStore) async throws -> ScannedRoom
    /// The same rooms after RoomPlan lined them up. Empty when it can't.
    func alignedRooms(_ parts: [UUID], in store: ScanStore) async -> [ScannedRoom]
}

public enum CaptureEvent {
    case roomChanged(Seen, doorways: [DoorwayWatcher.Doorway])
    case plainWalls(Bool)
    case ended(CapturedPart, ScanFlow.Problem?)
}

/// What was recognized in the current room so far.
public struct Seen: Sendable, Equatable {
    public var walls = 0
    public var doors = 0
    public var windows = 0
    /// RoomPlan's categories, such as "sofa", and how many there are.
    public var furniture: [String: Int] = [:]

    public init(walls: Int = 0, doors: Int = 0, windows: Int = 0, furniture: [String: Int] = [:]) {
        self.walls = walls
        self.doors = doors
        self.windows = windows
        self.furniture = furniture
    }
}

/// Raw scan data that knows how to save and process itself.
public struct CapturedPart: Sendable {
    let process: @Sendable (ScanStore.PartInfo, ScanStore) async throws -> ScannedRoom
}

public struct CaptureReading {
    public var tracking: ScanFlow.Tracking
    public var position: PlanPoint?
    /// Where the compass says north is, as an angle in the scan.
    public var north: Double?

    public init(tracking: ScanFlow.Tracking, position: PlanPoint? = nil, north: Double? = nil) {
        self.tracking = tracking
        self.position = position
        self.north = north
    }
}
