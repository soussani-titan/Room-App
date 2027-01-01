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
    case roomChanged(walls: Int, doorways: [DoorwayWatcher.Doorway])
    case plainWalls(Bool)
    case ended(CapturedPart, ScanFlow.Problem?)
}

/// Raw scan data that knows how to save and process itself.
public struct CapturedPart: Sendable {
    let process: @Sendable (ScanStore.PartInfo, ScanStore) async throws -> ScannedRoom
}

public struct CaptureReading {
    public var tracking: ScanFlow.Tracking
    public var position: PlanPoint?

    public init(tracking: ScanFlow.Tracking, position: PlanPoint? = nil) {
        self.tracking = tracking
        self.position = position
    }
}
