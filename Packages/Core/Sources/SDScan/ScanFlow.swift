import Foundation
import SDCore

/// Decides what happens during a whole-home scan. It touches no camera and no files: events
/// go in, actions come out, so every path can be tested without a phone.
///
/// The home is scanned as a series of parts, normally one per room. Each part is processed
/// while the next one is being scanned.
public struct ScanFlow: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// Waiting until the phone knows where it is.
        case locating(resuming: Bool)
        case scanning
        /// The last part is being closed. What follows depends on `next`.
        case closing(next: Next)
        case paused(Pause)
        /// Waiting for parts that are still being processed, then building the home.
        case finishing
        case finished
    }

    public enum Next: Sendable, Equatable {
        case scan
        case pause(Pause)
        case finish
    }

    public enum Pause: Sendable, Equatable {
        case user
        /// The phone must cool down.
        case heat
        /// A call, the lock screen or another app.
        case interruption
        /// RoomPlan gave up on the part.
        case problem(Problem)
        /// The phone can't find out where the earlier rooms are, so new ones would not line up.
        case positionLost
    }

    public enum Problem: String, Sendable, Equatable, Codable {
        case tracking, tooHot, tooLarge, unsupported, other
    }

    public enum Tracking: Sendable, Equatable { case normal, limited, unavailable }

    public enum Heat: Int, Sendable, Comparable {
        case normal, warm, serious, critical
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Event: Sendable {
        case tracking(Tracking)
        case heat(Heat)
        /// RoomPlan's running result for the current part.
        case roomChanged(walls: Int)
        case leftThroughDoorway
        case clock(Date)
        case captureEnded(Problem?)
        case processed(UUID)
        case lost(UUID, Loss)
        case interrupted
        case nextRoomTapped
        case pauseTapped
        case resumeTapped
        case finishTapped
        /// Forget a part, for example one that came out badly.
        case removeTapped(UUID)
        case homeBuilt
        /// There is no saved map to find the earlier rooms with.
        case positionLost
    }

    /// Why a part didn't become a room. Always shown: nobody should walk on and find nothing later.
    public enum Loss: Sendable, Equatable {
        case tooShort
        case noWalls
        /// What RoomPlan said about it.
        case unreadable(String)
    }

    public enum Action: Sendable, Equatable {
        case startCapture(UUID)
        case stopCapture
        /// Restart tracking and find the earlier rooms. Coordinates may have moved unnoticed
        /// while the app was away, which would put new rooms in the wrong place.
        case relocate
        /// Save and process what the capture returned.
        case process(UUID)
        /// Too little was seen to be worth keeping.
        case discard(UUID)
        case buildHome
    }

    public struct Part: Sendable, Equatable, Identifiable {
        public enum Status: Sendable, Equatable { case scanning, processing, ready, failed }
        public let id: UUID
        public var status: Status
        public var startedAt: Date
        public var seconds = 0.0
        public var walls = 0
        /// Share of the time in which tracking was good, from 0 to 1.
        public var goodTracking: Double { seconds > 0 ? 1 - min(poorSeconds / seconds, 1) : 1 }
        var poorSeconds = 0.0
        /// Only the finished scan knows what was found. The walls counted on the way may be missing,
        /// so they can save a short part but never cost a long one.
        var isWorthKeeping: Bool { walls >= 3 || seconds >= ScanFlow.shortestPart }
    }

    /// Apple advises against scans longer than five minutes.
    static let longPart = 240.0
    static let longestPart = 480.0
    static let shortestPart = 5.0

    public private(set) var phase: Phase
    public private(set) var parts: [Part] = []
    public private(set) var tracking = Tracking.unavailable
    public private(set) var heat = Heat.normal
    /// Of the last part, until the next one works out.
    public private(set) var loss: Loss?
    /// Start a new part when a doorway is crossed.
    public var splitsAtDoorways = true

    private var now: Date
    private var poorSince: Date?
    private var endsAtDoorway = false

    /// - Parameters:
    ///   - existing: parts kept from an earlier session.
    ///   - unprocessed: those of them that still have to be processed.
    public init(now: Date, existing: [UUID] = [], unprocessed: Set<UUID> = []) {
        self.now = now
        phase = .locating(resuming: !existing.isEmpty)
        parts = existing.map {
            Part(id: $0, status: unprocessed.contains($0) ? .processing : .ready, startedAt: now)
        }
    }

    public var current: Part? { parts.last.flatMap { $0.status == .scanning ? $0 : nil } }
    public var readyCount: Int { parts.count { $0.status == .ready } }
    public var isProcessing: Bool { parts.contains { $0.status == .processing } }
    /// How long tracking has been poor.
    public var poorTrackingSeconds: Double { poorSince.map { now.timeIntervalSince($0) } ?? 0 }
    public var isPartLong: Bool { (current?.seconds ?? 0) > Self.longPart }

    public mutating func handle(_ event: Event) -> [Action] {
        switch event {
        case .clock(let date):
            return advance(to: date)
        case .tracking(let value):
            tracking = value
            poorSince = value == .normal ? nil : poorSince ?? now
            if case .locating = phase, value == .normal { return start() }
        case .heat(let value):
            heat = value
            if value == .critical { return pause(.heat) }
        case .roomChanged(let walls):
            if phase == .scanning { parts[parts.count - 1].walls = walls }
        case .leftThroughDoorway:
            if phase == .scanning, splitsAtDoorways {
                endsAtDoorway = true
                return close(.scan)
            }
        case .nextRoomTapped:
            if phase == .scanning { return close(.scan) }
        case .pauseTapped:
            return pause(.user)
        case .interrupted:
            return pause(.interruption)
        case .resumeTapped:
            return resume()
        case .finishTapped:
            return finish()
        case .captureEnded(let problem):
            return captureEnded(problem)
        case .processed(let id):
            if let index = parts.firstIndex(where: { $0.id == id }) {
                parts[index].status = .ready
                loss = nil
            }
            return buildIfReady()
        case .lost(let id, let reason):
            if let index = parts.firstIndex(where: { $0.id == id }) {
                parts[index].status = .failed
                loss = reason
            }
            return buildIfReady()
        case .removeTapped(let id):
            if let index = parts.firstIndex(where: { $0.id == id }), parts[index].status != .scanning {
                parts.remove(at: index)
                return [.discard(id)]
            }
        case .positionLost:
            if case .locating = phase { phase = .paused(.positionLost) }
        case .homeBuilt:
            if phase == .finishing { phase = .finished }
        }
        return []
    }

    private mutating func advance(to date: Date) -> [Action] {
        let step = min(max(date.timeIntervalSince(now), 0), 2)  // Time in the background doesn't count.
        now = date
        guard phase == .scanning else { return [] }
        parts[parts.count - 1].seconds += step
        if tracking != .normal { parts[parts.count - 1].poorSeconds += step }
        return parts[parts.count - 1].seconds > Self.longestPart ? close(.scan) : []
    }

    private mutating func start() -> [Action] {
        let part = Part(id: UUID(), status: .scanning, startedAt: now)
        parts.append(part)
        phase = .scanning
        endsAtDoorway = false
        return [.startCapture(part.id)]
    }

    private mutating func close(_ next: Next) -> [Action] {
        phase = .closing(next: next)
        return [.stopCapture]
    }

    private mutating func pause(_ reason: Pause) -> [Action] {
        switch phase {
        case .scanning: return close(.pause(reason))
        case .closing(next: .scan): phase = .closing(next: .pause(reason))
        case .locating: phase = .paused(reason)
        case .closing, .paused, .finishing, .finished: break
        }
        return []
    }

    private mutating func resume() -> [Action] {
        guard case .paused(let reason) = phase, heat < .critical else { return [] }
        switch reason {
        case .positionLost: return []
        case .user,
            .heat where tracking == .normal:
            return start()
        default: break
        }
        phase = .locating(resuming: !parts.isEmpty)
        tracking = .unavailable
        return [.relocate]
    }

    private mutating func finish() -> [Action] {
        switch phase {
        case .scanning:
            return close(.finish)
        case .closing:
            phase = .closing(next: .finish)
            return []
        case .paused, .locating:
            phase = .finishing
            return buildIfReady()
        case .finishing, .finished:
            return []
        }
    }

    private mutating func captureEnded(_ problem: Problem?) -> [Action] {
        guard let part = current else { return [] }
        let index = parts.count - 1
        var actions: [Action]
        if part.isWorthKeeping {
            parts[index].status = .processing
            actions = [.process(part.id)]
        } else {
            parts.remove(at: index)
            actions = [.discard(part.id)]
            // Nobody misses a hallway they only crossed.
            if phase != .closing(next: .scan) || !endsAtDoorway { loss = .tooShort }
        }
        let next: Next =
            if case .closing(let next) = phase { next } else { .pause(.problem(problem ?? .other)) }
        // RoomPlan stops by itself when it is too hot, so don't start again right away.
        switch problem == .tooHot && next == .scan ? .pause(.heat) : next {
        case .scan: actions += start()
        case .pause(let reason): phase = .paused(reason)
        case .finish:
            phase = .finishing
            actions += buildIfReady()
        }
        return actions
    }

    private func buildIfReady() -> [Action] { phase == .finishing && !isProcessing ? [.buildHome] : [] }
}
