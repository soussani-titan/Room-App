import Foundation
import SDCore

/// Gets a floor of the home into the camera picture and keeps it there.
///
/// Tries the map saved with the scan first, then the walls around the camera. When neither is
/// sure, the user confirms a suggestion or points at corners. No timers and no ARKit: the app
/// reports what it sees about twice a second.
public struct PlacementGuide: Sendable {
    /// What the camera knows at one moment.
    public struct Sight: Sendable {
        public var time: Double
        public var isTracking: Bool
        /// The phone found its position on the saved map.
        public var isOnMap: Bool
        public var camera: SIMD3<Double>
        public var walls: [SeenWall]
        /// World height of the bare floor.
        public var ground: Double?

        public init(
            time: Double, isTracking: Bool, isOnMap: Bool, camera: SIMD3<Double>, walls: [SeenWall],
            ground: Double?
        ) {
            self.time = time
            self.isTracking = isTracking
            self.isOnMap = isOnMap
            self.camera = camera
            self.walls = walls
            self.ground = ground
        }
    }

    public enum Phase: Sendable, Equatable {
        case looking
        /// There is a suggestion on screen, for the user to confirm.
        case asking
        /// The user points at corners.
        case pointing
        case placed
    }

    public struct Mark: Sendable, Equatable {
        public let plan: PlanPoint
        public let world: SIMD3<Double>
    }

    public private(set) var phase = Phase.looking
    /// Nil while there is nothing to show.
    public private(set) var placement: HomePlacement?
    public private(set) var marks: [Mark] = []
    /// How far the home's walls are from the real ones around the camera. Nil when none are in sight.
    public private(set) var misfit: Double?
    /// Seconds spent looking so far.
    public private(set) var lookedFor = 0.0

    /// True when someone who reads its state would notice no difference.
    public func looksLike(_ other: PlacementGuide) -> Bool {
        /// Half centimetres, as it is shown.
        func steps(_ misfit: Double?) -> Int? { misfit.map { Int(($0 * 200).rounded()) } }
        return phase == other.phase && marks == other.marks && steps(misfit) == steps(other.misfit)
            && hasOtherSuggestions == other.hasOtherSuggestions
            && (placement == nil) == (other.placement == nil)
    }

    private let floor: Floor
    private let aligner: HomeAligner
    /// The position on the saved map.
    private let saved: HomePlacement?
    private var guesses: [HomeAligner.Guess] = []
    private var guess = 0
    private var lastClear: PlanFrame?
    private var ground: Double?
    private var started: Double?
    private var guessedAt = -Double.infinity
    private var usedMap = false
    private var strangeSince: Double?
    /// Where the home belongs by what was seen so far. What is shown follows once that is off enough
    /// to be seen: a home that creeps all the time looks like trembling furniture.
    private var drift: HomePlacement?

    private static let secondsBetweenGuesses = 1.5
    /// How long to look before asking.
    private static let patience = 12.0
    /// Worse than this, the user should point again.
    public static let goodMarks = 0.08

    /// - Parameter saved: where the floor is on the map the camera session starts with.
    public init(_ floor: Floor, saved: HomePlacement?) {
        self.floor = floor
        self.saved = saved
        aligner = HomeAligner(floor)
    }

    /// - Parameter isBusy: holds the home still, for example while furniture is being moved.
    public mutating func update(_ sight: Sight, isBusy: Bool = false) {
        guard sight.isTracking else { return }
        if let seen = sight.ground {
            ground = ground.map { abs($0 - seen) < 0.05 ? $0 + (seen - $0) * 0.2 : seen } ?? seen
        }
        switch phase {
        case .looking:
            let start = started ?? sight.time
            started = start
            lookedFor = sight.time - start
            look(sight)
        case .placed: if !isBusy { follow(sight) }
        case .asking, .pointing: break
        }
    }

    // MARK: Looking

    private mutating func look(_ sight: Sight) {
        if sight.isOnMap, !usedMap, let saved {
            usedMap = true
            place(saved)
            return
        }
        guard sight.time - guessedAt >= Self.secondsBetweenGuesses else { return }
        guessedAt = sight.time
        guesses = aligner.find(sight.walls, camera: [sight.camera.x, sight.camera.z])
        guess = 0
        guard let best = guesses.first else {
            lastClear = nil
            return
        }
        let here = PlanPoint(x: sight.camera.x, y: sight.camera.z)
        if best.isClear {
            // Twice the same, so one odd moment can't decide.
            if let lastClear, (lastClear.toPlan(here) - best.frame.toPlan(here)).length < 0.2 {
                place(HomePlacement(frame: best.frame, ground: groundLevel(sight)))
            }
            lastClear = best.frame
        } else {
            lastClear = nil
            if lookedFor > Self.patience, best.share > 0.8 {
                phase = .asking
                suggest(sight.camera)
            }
        }
    }

    /// The plan's zero in world height. Phones are held about 1.4 m above the floor.
    private func groundLevel(_ sight: Sight) -> Double {
        (ground ?? sight.camera.y - 1.4) - floor.elevation
    }

    private mutating func place(_ placement: HomePlacement) {
        self.placement = placement
        drift = placement
        phase = .placed
        strangeSince = nil
        marks = []
    }

    private mutating func suggest(_ camera: SIMD3<Double>) {
        placement = HomePlacement(
            frame: guesses[guess].frame, ground: (ground ?? camera.y - 1.4) - floor.elevation)
    }

    // MARK: Asking

    public mutating func confirm() {
        guard phase == .asking, let placement else { return }
        place(placement)
    }

    /// Shows another way the home could lie. Starts over after the last one.
    public mutating func tryAnother() {
        guard phase == .asking, !guesses.isEmpty, let ground = placement?.ground else { return }
        guess = (guess + 1) % guesses.count
        placement = HomePlacement(frame: guesses[guess].frame, ground: ground)
    }

    public var hasOtherSuggestions: Bool { guesses.count > 1 }

    public mutating func lookAgain() {
        phase = .looking
        placement = nil
        marks = []
        guesses = []
        lastClear = nil
        started = nil
        lookedFor = 0
        misfit = nil
    }

    // MARK: Pointing

    public mutating func startPointing() {
        phase = .pointing
        placement = nil
        marks = []
        misfit = nil
    }

    /// Takes a corner the user pointed at, at any height. The home appears with the second one.
    public mutating func mark(_ corner: PlanPoint, at world: SIMD3<Double>) {
        guard phase == .pointing else { return }
        marks.removeAll { ($0.plan - corner).length < 0.01 }
        marks.append(Mark(plan: corner, world: world))
        refit()
    }

    public mutating func removeLastMark() {
        guard phase == .pointing, !marks.isEmpty else { return }
        marks.removeLast()
        refit()
    }

    private mutating func refit() {
        let fit = HomeAligner.fit(marks.map { ($0.plan, [$0.world.x, $0.world.z]) })
        misfit = fit?.worst
        let low = marks.map(\.world.y).min() ?? 0
        placement = fit.map { HomePlacement(frame: $0.frame, ground: (ground ?? low) - floor.elevation) }
    }

    public mutating func finishPointing() {
        guard phase == .pointing, let placement else { return }
        place(placement)
    }

    /// Corners to point at, best first: far apart, and in the room where the user is.
    public func corners(in room: Room.ID?) -> [PlanPoint] {
        guard let room = floor.rooms.first(where: { $0.id == room }) ?? floor.rooms.first else { return [] }
        let outline = PlanGeometry.removingStraightPoints(floor.outline(of: room, .raw))
        guard outline.count > 2 else { return [] }
        /// Corners that stick into the room are easy to see, but easy to confuse as well.
        let inner = outline.indices.filter { index in
            let previous = outline[(index + outline.count - 1) % outline.count]
            let next = outline[(index + 1) % outline.count]
            return (outline[index] - previous).cross(next - outline[index]) > 0
        }.map { outline[$0] }
        var left = inner.count > 1 ? inner : outline
        var result: [PlanPoint] = []
        let middle = PlanGeometry.labelPoint(in: outline)
        while !left.isEmpty {
            func apart(_ corner: PlanPoint) -> Double {
                result.isEmpty
                    ? (corner - middle).length : result.map { ($0 - corner).length }.min() ?? 0
            }
            let index = left.indices.max { apart(left[$0]) < apart(left[$1]) } ?? 0
            result.append(left.remove(at: index))
        }
        return result
    }

    // MARK: Staying in place

    /// Corrects drift a little at a time, so nothing jumps.
    private mutating func follow(_ sight: Sight) {
        guard var placement = drift ?? placement else { return }
        if let ground {
            let target = ground - floor.elevation
            let way = target - placement.ground
            placement.ground += abs(way) > 0.1 ? way : way * 0.3
        }
        let seen = sight.walls.reduce(0) { $0 + $1.length }
        if let correction = aligner.correct(placement.frame, sight.walls, reach: 0.35) {
            misfit = correction.after
            if correction.matched > 2, correction.after < 0.08 {
                placement.frame = Self.between(placement.frame, correction.frame, at: sight.camera, 0.3)
            }
            watch(correction.matched, of: seen, at: sight.time)
        } else {
            misfit = nil
            watch(0, of: seen, at: sight.time)
        }
        guard phase == .placed else { return }
        drift = placement
        if let shown = self.placement, shown.isClose(to: placement, around: sight.camera) { return }
        self.placement = placement
    }

    /// Starts looking again when the saved map put the home in the wrong place.
    private mutating func watch(_ matched: Double, of seen: Double, at time: Double) {
        guard usedMap, seen > 6, matched < 0.25 * seen else {
            strangeSince = nil
            return
        }
        let since = strangeSince ?? time
        strangeSince = since
        guard time - since > 4 else { return }
        lookAgain()
    }

    /// Part of the way from one position to another, as seen from the camera.
    static func between(
        _ a: PlanFrame, _ b: PlanFrame, at camera: SIMD3<Double>, _ share: Double
    ) -> PlanFrame {
        let here = PlanPoint(x: camera.x, y: camera.z)
        let angle = a.angle + (b.angle - a.angle).remainder(dividingBy: 2 * .pi) * share
        let (from, to) = (a.toPlan(here), b.toPlan(here))
        let plan = from + (to - from) * share
        return PlanFrame(origin: here - PlanFrame.turn(plan, by: angle), angle: angle)
    }
}

extension HomePlacement {
    /// Whether nobody would notice the difference in the room around the camera.
    func isClose(to other: HomePlacement, around camera: SIMD3<Double>) -> Bool {
        let here = PlanPoint(x: camera.x, y: camera.z)
        let places = [here, here + [3, 0], here + [0, 3], here - [3, 0], here - [0, 3]]
        return abs(ground - other.ground) < 0.008
            && places.allSatisfy { (frame.toPlan($0) - other.frame.toPlan($0)).length < 0.015 }
    }
}

extension Floor {
    /// Where this floor is on the map that was saved with the scan.
    /// - Parameter scans: the rooms as scanned, which say how high the floor was.
    public func placement(onScanMap scans: [ScannedRoom]) -> HomePlacement? {
        guard let scanFrame else { return nil }
        let own = Set(rooms.map(\.id))
        let heights = scans.filter { own.contains($0.id) }.map(\.base).sorted()
        guard !heights.isEmpty else { return nil }
        return HomePlacement(frame: scanFrame, ground: heights[heights.count / 2] - elevation)
    }
}
