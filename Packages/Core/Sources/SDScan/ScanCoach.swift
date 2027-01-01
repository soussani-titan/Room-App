import Foundation

/// Picks the one thing worth telling the user right now.
///
/// RoomPlan's view already says "slow down", "more light" and the like. These tips add what it
/// doesn't know or doesn't say.
public struct ScanCoach: Sendable {
    public enum Tip: Sendable, Equatable {
        case findPosition, findPositionAgain
        case cooling, gettingHot
        case trackingLost, plainWalls
        case showCorners, longRoom, keepGoing
    }

    /// Tips change only after this long, except for urgent ones.
    private static let shortestDisplay = 2.0

    public private(set) var tip = Tip.findPosition
    private var shownAt = Date.distantPast

    public init() {}

    public mutating func update(_ flow: ScanFlow, seesPlainWalls: Bool, now: Date) {
        let best = Self.best(flow, seesPlainWalls)
        guard best != tip else { return }
        let isUrgent = [.trackingLost, .cooling].contains(best)
        guard isUrgent || now.timeIntervalSince(shownAt) >= Self.shortestDisplay else { return }
        tip = best
        shownAt = now
    }

    private static func best(_ flow: ScanFlow, _ seesPlainWalls: Bool) -> Tip {
        if case .locating(let resuming) = flow.phase { return resuming ? .findPositionAgain : .findPosition }
        if flow.heat == .critical { return .cooling }
        // Short dips are normal and fix themselves.
        if flow.poorTrackingSeconds > 1.5 { return .trackingLost }
        if seesPlainWalls { return .plainWalls }
        if flow.heat == .serious { return .gettingHot }
        if flow.isPartLong { return .longRoom }
        if let part = flow.current, part.seconds < 12 || part.walls < 3 { return .showCorners }
        return .keepGoing
    }
}
