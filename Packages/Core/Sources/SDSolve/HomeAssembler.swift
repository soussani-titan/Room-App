import Foundation
import SDCore

/// Builds one home from separately scanned rooms.
///
/// A scan sees only wall surfaces. Where two rooms have facing surfaces, the gap between them
/// is the wall's real thickness. Elsewhere the thickness is a default.
public struct HomeAssembler: Sendable {
    public struct Result: Sendable, Equatable {
        public var building: Building
        public var issues: [Issue]
        /// Wall pieces whose thickness was measured from both sides and is believable.
        public var measuredWalls: Int
    }

    public enum Issue: Sendable, Equatable {
        /// Too few walls to form a room.
        case unusableRoom(ScannedRoom.ID)
        /// Two rooms cover the same floor, so they are out of line or were scanned twice.
        case overlappingRooms(ScannedRoom.ID, ScannedRoom.ID)
        /// A side with no wall and no scanned room behind it.
        case openSide(ScannedRoom.ID)
        /// Shown as straight.
        case curvedWall(ScannedRoom.ID)
        case openingDropped(ScannedRoom.ID)
    }

    public var defaultExteriorThickness = 0.3

    private static let storeyGap = 1.8

    public init() {}

    /// Assembles several versions of the same scan and keeps the one that fits together best.
    ///
    /// RoomPlan can align the rooms itself. Whether that beats the raw positions depends on the
    /// scan, so the rooms decide: a good alignment gives more walls a believable thickness.
    /// Earlier versions win a tie.
    public func assembleBest(of versions: [[ScannedRoom]]) -> Result {
        func score(_ result: Result) -> Int {
            let faults = result.issues.count {
                switch $0 {
                case .unusableRoom, .overlappingRooms: true
                case .openSide, .curvedWall, .openingDropped: false
                }
            }
            return result.measuredWalls - 3 * faults
        }
        let results = versions.map { assemble(Self.removingRepeats($0)) }
        return results.reversed().max { score($0) <= score($1) } ?? assemble([])
    }

    /// Drops rooms that were scanned twice, for example a hallway crossed again and again.
    /// The larger pass wins.
    static func removingRepeats(_ scans: [ScannedRoom]) -> [ScannedRoom] {
        var kept: [(id: ScannedRoom.ID, outline: [PlanPoint], base: Double)] = []
        let candidates = scans.map { ($0, RoomOutliner.outline(of: $0)?.map(\.start) ?? []) }
            .sorted { abs(PlanGeometry.signedArea($0.1)) > abs(PlanGeometry.signedArea($1.1)) }
        for (scan, outline) in candidates {
            let area = abs(PlanGeometry.signedArea(outline))
            let isRepeat = kept.contains {
                abs($0.base - scan.base) < storeyGap && area > 0
                    && sharedArea($0.outline, outline) > 0.5 * area
            }
            if !isRepeat { kept.append((scan.id, outline, scan.base)) }
        }
        return scans.filter { scan in kept.contains { $0.id == scan.id } }
    }

    public func assemble(_ scans: [ScannedRoom]) -> Result {
        var result = Result(building: Building(), issues: [], measuredWalls: 0)
        var outlined: [(scan: ScannedRoom, edges: [RoomOutliner.Edge])] = []
        for scan in scans {
            if let edges = RoomOutliner.outline(of: scan) {
                outlined.append((scan, edges))
                if scan.walls.contains(where: \.isCurved) { result.issues.append(.curvedWall(scan.id)) }
            } else {
                result.issues.append(.unusableRoom(scan.id))
            }
        }
        guard !outlined.isEmpty else { return result }

        let frame = Self.frame(for: outlined.flatMap(\.edges))
        var storeys: [[Pass]] = []
        for (scan, edges) in outlined.sorted(by: { $0.scan.base < $1.scan.base }) {
            let pass = Pass(scan: scan, edges: edges, frame: frame)
            if let last = storeys.last?.last, pass.base - last.base < Self.storeyGap {
                storeys[storeys.count - 1].append(pass)
            } else {
                storeys.append([pass])
            }
        }
        // Keep scan order within a storey: it decides room numbering.
        let order = Dictionary(uniqueKeysWithValues: scans.enumerated().map { ($1.id, $0) })
        let ground = storeys[0][0].base
        var names = RoomNames()
        for (index, storey) in storeys.enumerated() {
            let passes = storey.sorted { order[$0.id, default: 0] < order[$1.id, default: 0] }
            var floor = assembleFloor(passes, names: &names, result: &result)
            floor.name = index == 0 ? "Ground Floor" : "Floor \(index)"
            floor.elevation = index == 0 ? 0 : storey[0].base - ground
            floor.scanFrame = frame
            result.building.floors.append(floor)
        }
        return result
    }

    // MARK: Input in plan coordinates

    struct Pass {
        let id: ScannedRoom.ID
        let base: Double
        let type: RoomType
        let openings: [ScannedRoom.Opening]
        let edges: [RoomOutliner.Edge]
        var corners: [PlanPoint] { edges.map(\.start) }

        init(scan: ScannedRoom, edges: [RoomOutliner.Edge], frame: PlanFrame) {
            id = scan.id
            base = scan.base
            type = scan.suggestedType ?? .other
            openings = scan.openings.map { opening in
                var opening = opening
                opening.center = frame.toPlan(opening.center)
                opening.direction = PlanFrame.turn(opening.direction, by: -frame.angle)
                return opening
            }
            self.edges = edges.map {
                RoomOutliner.Edge(
                    start: frame.toPlan($0.start), end: frame.toPlan($0.end), height: $0.height)
            }
        }
    }

    /// Turns the plan so most walls run along x or y, with the home's corner at zero.
    private static func frame(for edges: [RoomOutliner.Edge]) -> PlanFrame {
        // Four times the angle makes all four wall directions of a square room count as one.
        let sum = edges.filter { $0.height != nil }.reduce(PlanPoint.zero) { sum, edge in
            let angle = 4 * atan2(edge.direction.y, edge.direction.x)
            return sum + [cos(angle), sin(angle)] * edge.length
        }
        let angle = sum.length > 1e-6 ? atan2(sum.y, sum.x) / 4 : 0
        let turned = edges.map { PlanFrame.turn($0.start, by: -angle) }
        let corner = PlanGeometry.bounds(turned)?.min ?? .zero
        return PlanFrame(origin: PlanFrame.turn(corner, by: angle), angle: angle)
    }

    // MARK: Floor

    private func assembleFloor(_ passes: [Pass], names: inout RoomNames, result: inout Result) -> Floor {
        for a in passes.indices {
            for b in passes.indices where b > a && Self.overlap(passes[a].corners, passes[b].corners) {
                result.issues.append(.overlappingRooms(passes[a].id, passes[b].id))
            }
        }

        var faces: [SharedLines.Face] = []
        var roomStarts: [Int] = []
        for (room, pass) in passes.enumerated() {
            roomStarts.append(faces.count)
            faces += pass.edges.map { SharedLines.Face(room: room, edge: $0) }
        }
        let shared = SharedLines(
            faces: faces, roomStarts: roomStarts, defaultThickness: defaultExteriorThickness)
        let (pieces, boundaries) = WallPieces(faces: faces, roomStarts: roomStarts, shared: shared).build()

        var floor = Floor(name: "")
        for piece in pieces {
            let positive = max(
                piece.faces[.positive] ?? piece.usual[.positive]!, SharedLines.thinnestWall / 2)
            let negative = max(
                piece.faces[.negative] ?? piece.usual[.negative]!, SharedLines.thinnestWall / 2)
            if let a = piece.faces[.positive], let b = piece.faces[.negative],
                a + b >= SharedLines.thinnestWall
            {
                result.measuredWalls += 1
            }
            floor.walls.append(
                Wall(
                    id: piece.id, kind: piece.isOpen ? .open : .solid, start: piece.start,
                    end: piece.end, thickness: piece.isOpen ? 0 : positive + negative,
                    shift: piece.isOpen ? 0 : (positive - negative) / 2,
                    height: piece.heights.max() ?? 2.7, provenance: .scanned))
        }
        for (pass, boundary) in zip(passes, boundaries) {
            guard boundary.count > 2 else {
                result.issues.append(.unusableRoom(pass.id))
                continue
            }
            let heights = pass.edges.compactMap(\.height).sorted()
            floor.rooms.append(
                Room(
                    id: pass.id, name: names.next(for: pass.type), type: pass.type, boundary: boundary,
                    ceilingHeight: heights.isEmpty ? 2.7 : heights[heights.count / 2],
                    ceilingProvenance: .scanned))
        }
        let used = Set(floor.rooms.flatMap(\.boundary).map(\.wall))
        floor.walls.removeAll { !used.contains($0.id) }
        let exterior = floor.exteriorSides()
        for room in floor.rooms
        where room.boundary.contains(where: {
            exterior[$0.wall] != nil && floor.wall($0.wall)?.kind == .open
        }) {
            result.issues.append(.openSide(room.id))
        }
        addOpenings(from: passes, to: &floor, result: &result)
        return floor
    }

    /// True when the rooms share clearly more floor than drift explains.
    private static func overlap(_ a: [PlanPoint], _ b: [PlanPoint]) -> Bool {
        let smaller = min(abs(PlanGeometry.signedArea(a)), abs(PlanGeometry.signedArea(b)))
        return sharedArea(a, b) > max(0.3, smaller * 0.1)
    }

    /// Floor covered by both, counted in 10 cm squares.
    private static func sharedArea(_ a: [PlanPoint], _ b: [PlanPoint]) -> Double {
        guard let first = PlanGeometry.bounds(a), let second = PlanGeometry.bounds(b) else { return 0 }
        let low = pointwiseMax(first.min, second.min)
        let high = pointwiseMin(first.max, second.max)
        guard low.x < high.x, low.y < high.y else { return 0 }
        let step = 0.1
        var shared = 0
        for x in stride(from: low.x + step / 2, to: high.x, by: step) {
            for y in stride(from: low.y + step / 2, to: high.y, by: step)
            where PlanGeometry.contains(a, [x, y]) && PlanGeometry.contains(b, [x, y]) {
                shared += 1
            }
        }
        return Double(shared) * step * step
    }
}
