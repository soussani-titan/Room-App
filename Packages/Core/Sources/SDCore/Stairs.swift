import Foundation

/// Stairs from one floor to the next, built to measure.
///
/// Seen from the front, they start at the lower left and have the wall behind them and on their left.
/// A mirrored item has them the other way round.
public struct Stairs: Codable, Sendable, Hashable {
    public enum Form: String, Codable, Sendable, Hashable, CaseIterable {
        case straight
        /// Around one corner, with a landing in it.
        case quarter
        /// Back beside themselves, with a landing at the turn.
        case half
    }
    public enum Railing: String, Codable, Sendable, Hashable, CaseIterable {
        case none
        /// On the side that is away from the walls.
        case oneSide
        case bothSides
    }

    public var form: Form
    /// Of every flight, in metres.
    public var width: Double
    /// From one finished floor to the other.
    public var rise: Double
    /// How often one steps up. The last time onto the upper floor.
    public var risers: Int
    /// Depth of a step, without what sticks out over the one below.
    public var tread: Double
    /// Steps below the landing.
    public var lower: Int
    /// Boards with nothing below them, instead of steps that are closed down to the floor.
    public var isOpen: Bool
    public var railing: Railing

    public static let widths = 0.6...1.5
    public static let treads = 0.2...0.35
    /// Between the flights of stairs that turn back.
    public static let gap = 0.1
    public static let railHeight = 0.9
    /// Free height that people need above a step.
    public static let headroom = 2.0

    public init(
        _ form: Form = .straight, width: Double = 0.9, rise: Double, risers: Int? = nil,
        tread: Double? = nil, lower: Int? = nil, isOpen: Bool = false, railing: Railing = .oneSide
    ) {
        self.form = form
        self.width = width
        self.rise = rise
        let risers = max(risers ?? Self.usualRisers(rise), 3)
        self.risers = risers
        self.tread = tread ?? Self.usualTread(rise / Double(risers))
        self.lower = lower ?? (risers - 1) / 2
        self.isOpen = isOpen
        self.railing = railing
    }

    /// Steps of about 18 cm.
    public static func usualRisers(_ rise: Double) -> Int { max(Int((rise / 0.18).rounded()), 3) }
    /// Risers that somebody could still climb.
    public static func possibleRisers(_ rise: Double) -> ClosedRange<Int> {
        let least = max(Int((rise / 0.22).rounded(.up)), 3)
        return least...max(Int((rise / 0.15).rounded(.down)), least)
    }
    /// What suits a stride of 63 cm.
    public static func usualTread(_ step: Double) -> Double {
        min(max(((0.63 - 2 * step) * 100).rounded() / 100, 0.23), 0.32)
    }

    /// Height of one step.
    public var step: Double { rise / Double(max(risers, 1)) }
    /// Two steps up and one ahead, as far as people stride on level ground.
    public var stride: Double { 2 * step + tread }

    /// Steps of the lower flight, and of the one above the landing.
    private var counts: (lower: Int, upper: Int) {
        guard form != .straight else { return (max(risers - 1, 1), 0) }
        let low = min(max(lower, 1), max(risers - 3, 1))
        return (low, max(risers - 2 - low, 0))
    }

    /// Width, height and depth of the whole thing.
    public var size: SIMD3<Double> {
        let (lower, upper) = (Double(counts.lower) * tread, Double(counts.upper) * tread)
        return switch form {
        case .straight: [width, rise, lower]
        case .quarter: [width + upper, rise, width + lower]
        case .half: [2 * width + Self.gap, rise, width + max(lower, upper)]
        }
    }

    // MARK: Parts

    /// A rectangle in the item's own axes, from its middle: x to the right and z to the front.
    public struct Area: Sendable, Hashable {
        public var x: ClosedRange<Double>
        public var z: ClosedRange<Double>
    }

    public struct Step: Sendable, Hashable {
        public let area: Area
        /// Height to stand on, above the lower floor.
        public let top: Double
        public let isLanding: Bool
    }

    /// Steps in one direction.
    public struct Flight: Sendable, Hashable {
        /// The middle of the lowest step's front edge.
        public let start: PlanPoint
        public let direction: PlanPoint
        public let steps: Int
        /// Where the flight starts, above the lower floor.
        public let base: Double
    }

    public var flights: [Flight] {
        let (w, d) = (size.x, size.z)
        let (lower, upper) = counts
        let left = -w / 2 + width / 2
        switch form {
        case .straight: return [Flight(start: [0, d / 2], direction: [0, -1], steps: lower, base: 0)]
        case .quarter:
            return [
                Flight(start: [left, d / 2], direction: [0, -1], steps: lower, base: 0),
                Flight(
                    start: [-w / 2 + width, -d / 2 + width / 2], direction: [1, 0], steps: upper,
                    base: Double(lower + 1) * step),
            ]
        case .half:
            let edge = -d / 2 + width
            return [
                Flight(
                    start: [left, edge + Double(lower) * tread], direction: [0, -1], steps: lower, base: 0),
                Flight(
                    start: [-left, edge], direction: [0, 1], steps: upper, base: Double(lower + 1) * step),
            ]
        }
    }

    public var landing: Step? {
        let (w, d) = (size.x, size.z)
        let depth = -d / 2...(-d / 2 + width)
        let top = Double(counts.lower + 1) * step
        return switch form {
        case .straight: nil
        case .quarter: Step(area: .init(x: -w / 2...(-w / 2 + width), z: depth), top: top, isLanding: true)
        case .half: Step(area: .init(x: -w / 2...w / 2, z: depth), top: top, isLanding: true)
        }
    }

    private func area(of flight: Flight, _ from: Int, _ to: Int) -> Area {
        let side = flight.direction.perpendicular * (width / 2)
        let a = flight.start + flight.direction * (Double(from) * tread) - side
        let b = flight.start + flight.direction * (Double(to) * tread) + side
        return Area(x: min(a.x, b.x)...max(a.x, b.x), z: min(a.y, b.y)...max(a.y, b.y))
    }

    /// Everything to step on, from the bottom to the top.
    public var steps: [Step] {
        let flights = flights.map { flight in
            (0..<flight.steps).map { index in
                Step(
                    area: area(of: flight, index, index + 1), top: flight.base + Double(index + 1) * step,
                    isLanding: false)
            }
        }
        return flights[0] + [landing].compactMap { $0 } + flights.dropFirst().joined()
    }

    /// Where the last step up is: the middle of the edge, and the way one leaves.
    public var exit: (middle: PlanPoint, direction: PlanPoint) {
        let last = flights[flights.count - 1]
        return (last.start + last.direction * (Double(last.steps) * tread), last.direction)
    }

    /// Where the floor above has to be open, so that nobody hits their head.
    /// - Parameter ceiling: height of the lower room.
    public func openings(below ceiling: Double) -> [Area] {
        func isLow(_ top: Double) -> Bool { ceiling - top < Self.headroom - 1e-6 }
        var areas: [Area] = []
        for (index, flight) in flights.enumerated() {
            guard let first = (0..<flight.steps).first(where: { isLow(flight.base + Double($0 + 1) * step) })
            else { continue }
            var area = area(of: flight, first, flight.steps)
            // No tongue of floor between two flights.
            if form == .half, index == 1 { area.x = area.x.lowerBound - Self.gap...area.x.upperBound }
            areas.append(area)
        }
        if let landing, isLow(landing.top) { areas.append(landing.area) }
        return areas
    }
}

extension PlacedItem {
    public var stairs: Stairs? {
        guard case .stairs(let stairs) = joinery else { return nil }
        return stairs
    }

    /// A point given in the item's own axes, from its middle.
    public func place(_ point: PlanPoint) -> PlanPoint {
        position + along * (isMirrored ? -point.x : point.x) + front * point.y
    }

    /// The same for a direction.
    public func turn(_ direction: PlanPoint) -> PlanPoint {
        along * (isMirrored ? -direction.x : direction.x) + front * direction.y
    }

    func corners(_ area: Stairs.Area) -> [PlanPoint] {
        [
            place([area.x.lowerBound, area.z.lowerBound]), place([area.x.upperBound, area.z.lowerBound]),
            place([area.x.upperBound, area.z.upperBound]), place([area.x.lowerBound, area.z.upperBound]),
        ]
    }
}
