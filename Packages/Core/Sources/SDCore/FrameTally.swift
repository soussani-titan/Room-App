/// Counts the pictures of a whole visit to a 3D view, without keeping a number for each.
public struct FrameTally: Sendable, Equatable {
    public private(set) var frames = 0
    public private(set) var seconds = 0.0
    /// The longest wait for a picture.
    public private(set) var worst = 0.0
    /// Waits that one sees: longer than two pictures at 60 a second.
    public private(set) var stutters = 0
    /// Pictures by how many whole milliseconds they took. The last place holds all slower ones.
    private var counts = [Int](repeating: 0, count: 251)

    public init() {}

    /// - Parameter seconds: since the last picture.
    public mutating func add(_ seconds: Double) {
        // Coming back from another app isn't a slow picture.
        guard seconds > 0, seconds < 1 else { return }
        frames += 1
        self.seconds += seconds
        worst = max(worst, seconds)
        if seconds > 2.0 / 60 + 0.001 { stutters += 1 }
        counts[min(Int(seconds * 1000), counts.count - 1)] += 1
    }

    /// Pictures a second.
    public var average: Double { seconds > 0 ? Double(frames) / seconds : 0 }

    /// The same for the slowest hundredth, which an average hides.
    public var low: Double {
        guard frames > 0 else { return 0 }
        var left = Int((Double(frames) * 0.99).rounded(.down))
        for (milliseconds, count) in counts.enumerated() {
            left -= count
            if left < 0 { return 1 / max((Double(milliseconds) + 0.5) / 1000, 1 / average * 0.5) }
        }
        return 1 / worst
    }

    public var summary: String {
        """
        \(Int(average.rounded())) pictures a second, slowest hundredth \(Int(low.rounded())), \
        longest wait \(Int((worst * 1000).rounded())) ms, \(stutters) stutters in \(Int(seconds.rounded())) s
        """
    }
}
