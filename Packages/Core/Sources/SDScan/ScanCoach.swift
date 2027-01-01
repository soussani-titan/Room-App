import Foundation

/// Picks the one thing worth telling the user right now.
public struct ScanCoach: Sendable {
    public enum Tip: Sendable, Equatable {
        case findPosition, findPositionAgain
        case cooling, gettingHot
        case trackingLost, slowDown, moreLight, moveCloser, moveBack, plainWalls
        case showCorners, longRoom, keepGoing
    }

    /// RoomPlan's own instructions.
    public enum Instruction: String, Sendable {
        case normal, moveCloseToWall, moveAwayFromWall, turnOnLight, slowDown, lowTexture
    }

    /// Tips change only after this long, except for urgent ones.
    private static let shortestDisplay = 2.0

    public private(set) var tip = Tip.findPosition
    private var shownAt = Date.distantPast

    public init() {}

    public mutating func update(_ flow: ScanFlow, instruction: Instruction, now: Date) {
        let best = Self.best(flow, instruction)
        guard best != tip else { return }
        let isUrgent = [.trackingLost, .cooling].contains(best)
        guard isUrgent || now.timeIntervalSince(shownAt) >= Self.shortestDisplay else { return }
        tip = best
        shownAt = now
    }

    private static func best(_ flow: ScanFlow, _ instruction: Instruction) -> Tip {
        if case .locating(let resuming) = flow.phase { return resuming ? .findPositionAgain : .findPosition }
        if flow.heat == .critical { return .cooling }
        // Short dips are normal and fix themselves.
        if flow.poorTrackingSeconds > 1.5 { return .trackingLost }
        switch instruction {
        case .slowDown: return .slowDown
        case .turnOnLight: return .moreLight
        case .moveCloseToWall: return .moveCloser
        case .moveAwayFromWall: return .moveBack
        case .lowTexture: return .plainWalls
        case .normal: break
        }
        if flow.heat == .serious { return .gettingHot }
        if flow.isPartLong { return .longRoom }
        if let part = flow.current, part.seconds < 12 || part.walls < 3 { return .showCorners }
        return .keepGoing
    }
}
