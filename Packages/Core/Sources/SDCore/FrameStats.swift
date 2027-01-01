/// Summary of a run of frame durations, used by the device lab and the debug HUD.
public struct FrameStats: Codable, Sendable, Equatable {
    public let frameCount: Int
    public let averageFPS: Double
    /// FPS at the 99th-percentile frame time. Shows stutter that an average hides.
    public let onePercentLowFPS: Double
    public let worstFrameMilliseconds: Double

    /// - Parameter durations: seconds per frame. Non-positive and non-finite values are ignored.
    public init?(durations: [Double]) {
        let valid = durations.filter { $0.isFinite && $0 > 0 }.sorted()
        guard let worst = valid.last else { return nil }
        let index = min(valid.count - 1, Int((Double(valid.count) * 0.99).rounded(.down)))
        frameCount = valid.count
        averageFPS = Double(valid.count) / valid.reduce(0, +)
        onePercentLowFPS = 1 / valid[index]
        worstFrameMilliseconds = worst * 1000
    }
}
