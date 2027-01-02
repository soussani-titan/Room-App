/// Notices when a moving picture can't keep up, and says how much to leave out.
///
/// It only ever goes down. Going up again would bring the stutter back every few seconds.
public struct FrameWatch: Sendable {
    /// How much is left out. Zero shows everything.
    public private(set) var level = 0
    /// Pictures a second, over the last stretch.
    public private(set) var rate = 0.0

    private let levels: Int
    private var time = 0.0
    private var frames = 0
    private var slow = 0

    /// Seconds that count together.
    private static let stretch = 2.0
    /// Below this it is seen, with a camera that gives 60 a second.
    private static let wanted = 48.0

    public init(levels: Int) { self.levels = levels }

    /// - Parameter seconds: since the last picture.
    /// - Returns: true when a stretch has ended, so there is a new rate and maybe a new level.
    public mutating func add(_ seconds: Double) -> Bool {
        // Coming back from another app isn't a slow picture.
        guard seconds > 0, seconds < 1 else { return false }
        time += seconds
        frames += 1
        guard time >= Self.stretch else { return false }
        rate = Double(frames) / time
        (time, frames) = (0, 0)
        slow = rate < Self.wanted ? slow + 1 : 0
        // Once can be something that was just loaded.
        if slow >= 2, level < levels {
            level += 1
            slow = 0
        }
        return true
    }

    /// Leaves out one thing more right away, for example when the phone gets hot.
    public mutating func lower() { level = min(level + 1, levels) }
}
