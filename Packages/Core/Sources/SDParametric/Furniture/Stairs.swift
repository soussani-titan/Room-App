import Foundation
import SDCore

extension Shaper {
    private static let post = 0.022
    private static let baluster = 0.008
    /// How far a board sticks out over the step below.
    private static let nosing = 0.02

    mutating func stairs(_ stairs: Stairs) {
        for flight in stairs.flights where flight.steps > 0 {
            // Inside a flight, z goes back down the stairs and x to the right of whoever climbs.
            at(
                [flight.start.x, 0, flight.start.y],
                turned: atan2(-flight.direction.x, -flight.direction.y)
            ) { shaper in
                shaper.steps(of: flight, stairs)
                for side in [1.0, -1] where stairs.hasRail(side) {
                    shaper.rail(of: flight, stairs, side)
                }
            }
        }
        if let landing = stairs.landing { self.landing(landing, stairs) }
    }

    private mutating func steps(of flight: Stairs.Flight, _ stairs: Stairs) {
        let (w, t, h) = (stairs.width, stairs.tread, stairs.step)
        let board = stairs.isOpen ? Stairs.boardThickness : 0.03
        for index in 0..<flight.steps {
            let top = flight.base + Double(index + 1) * h
            let front = -Double(index) * t
            box(.top, -w / 2...w / 2, top - board...top, front - t...front + Self.nosing, round: 0.004)
            guard !stairs.isOpen else { continue }
            box(.body, -w / 2...w / 2, 0...top - board, front - t...front, round: 0)
        }
        guard stairs.isOpen else { return }
        // A beam under each side carries the boards. It ends where they do.
        let low: SIMD2<Double> = [0, flight.base + h - board]
        let high: SIMD2<Double> = [
            Double(flight.steps) * t, flight.base + Double(flight.steps + 1) * h - board,
        ]
        let length = ((high - low) * (high - low)).sum().squareRoot()
        for x in [-w / 2 + 0.1, w / 2 - 0.1] {
            at(
                [x, (low.y + high.y) / 2 - 0.13, -(low.x + high.x) / 2],
                tilted: -atan2(high.y - low.y, high.x - low.x)
            ) {
                $0.box(.body, -0.025...0.025, -0.07...0.07, -length / 2...length / 2)
            }
        }
    }

    private mutating func landing(_ landing: Stairs.Step, _ stairs: Stairs) {
        let (x, z) = (landing.area.x, landing.area.z)
        let board = stairs.isOpen ? Stairs.boardThickness : 0.03
        box(
            .top, x, landing.top - board...landing.top, z.lowerBound...z.upperBound + Self.nosing,
            round: 0.004)
        if stairs.isOpen {
            box(
                .body, x.lowerBound + 0.06...x.upperBound - 0.06,
                landing.top - board - 0.12...landing.top - board,
                z.lowerBound + 0.06...z.upperBound - 0.06)
            // On posts, in case no wall holds it.
            for corner in [(x.lowerBound, z.lowerBound), (x.upperBound, z.lowerBound)] {
                let (a, b) = (corner.0 < 0 ? corner.0 + 0.06 : corner.0 - 0.06, corner.1 + 0.06)
                box(.body, a - 0.03...a + 0.03, 0...landing.top - board - 0.12, b - 0.03...b + 0.03)
            }
        } else {
            box(.body, x, 0...landing.top - board, z, round: 0)
        }
        guard stairs.railing == .bothSides else { return }
        let inset = Self.post + 0.01
        let corners: [PlanPoint] = [
            [x.lowerBound + inset, z.upperBound], [x.lowerBound + inset, z.lowerBound + inset],
            [x.upperBound - (stairs.form == .half ? inset : 0), z.lowerBound + inset],
        ]
        let end = stairs.form == .half ? [PlanPoint(x: x.upperBound - inset, y: z.upperBound)] : []
        fence(corners + end, height: landing.top)
    }

    /// A railing on level ground.
    mutating func fence(_ corners: [PlanPoint], height: Double) {
        let top = height + Stairs.railHeight
        for (index, corner) in corners.enumerated() {
            rod(.metal, [corner.x, height, corner.y], [corner.x, top, corner.y], radius: Self.post)
            guard index > 0 else { continue }
            let from = corners[index - 1]
            rod(.metal, [from.x, top, from.y], [corner.x, top, corner.y], radius: Self.post)
            let length = (corner - from).length
            let count = max(Int((length / 0.13).rounded(.up)), 1)
            for step in 1..<max(count, 2) where count > 1 {
                let place = from + (corner - from) * (Double(step) / Double(count))
                rod(
                    .metal, [place.x, height, place.y], [place.x, top, place.y], radius: Self.baluster,
                    segments: 6)
            }
        }
    }

    /// Along one side of a flight, from the first step to the height of the next level.
    private mutating func rail(of flight: Stairs.Flight, _ stairs: Stairs, _ side: Double) {
        let (t, h) = (stairs.tread, stairs.step)
        let x = side * (stairs.width / 2 - Self.post - 0.01)
        let length = Double(flight.steps) * t
        /// Where the front edges of the steps are.
        func line(_ way: Double) -> Double { flight.base + h + way / t * h }
        func top(_ way: Double) -> Double { line(way) + Stairs.railHeight }
        rod(.metal, [x, top(0), 0], [x, top(length), -length], radius: Self.post)
        for (way, foot) in [(0.02, line(0)), (length, line(length))] {
            rod(.metal, [x, foot, -way], [x, top(way), -way], radius: Self.post)
        }
        for index in 0..<flight.steps {
            for share in [0.25, 0.75] {
                let way = (Double(index) + share) * t
                rod(
                    .metal, [x, flight.base + Double(index + 1) * h, -way], [x, top(way), -way],
                    radius: Self.baluster, segments: 6)
            }
        }
    }
}

extension Stairs {
    /// - Parameter side: 1 for the right of whoever climbs, which is where the stairs turn to.
    fileprivate func hasRail(_ side: Double) -> Bool {
        switch railing {
        case .none: false
        case .oneSide: side > 0
        case .bothSides: true
        }
    }
}
