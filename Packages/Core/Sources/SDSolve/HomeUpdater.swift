import Foundation
import SDCore

/// Brings newly scanned rooms into a home that may have been edited since.
///
/// A new room joins the walls around it. A room scanned again replaces its older self. Every
/// other wall, door, name and tape measure stays as it is.
public struct HomeUpdater: Sendable {
    /// How far a room's floor may be above or below a storey and still belong to it.
    private static let sameStorey = 0.9
    /// How far a wall may have moved between two scans of a room and still be the same one.
    private static let sameWall = 0.5

    public init() {}

    /// True when nobody has changed the home since it was built, apart from names and room types.
    /// - Parameter built: the home as it came out of the scan, if that is known.
    public static func isUntouched(_ home: Building, since built: Building?) -> Bool {
        home.isEmpty || built?.adoptingRoomDetails(from: home) == home
    }

    /// Builds the home again after more scanning.
    ///
    /// An untouched home is built from all scans together, which lines walls up best. An edited
    /// one only gets the new rooms.
    /// - Parameters:
    ///   - old: the scans the home was built from.
    ///   - aligned: all scans after RoomPlan lined them up, if it did. Used for untouched homes.
    public func update(
        _ home: Building, isUntouched: Bool, old: [ScannedRoom], new: [ScannedRoom],
        aligned: [ScannedRoom] = []
    ) -> HomeAssembler.Result {
        guard isUntouched else { return add(new, to: home, known: old) }
        let replaced = Set(new.map(\.id))
        let all = old.filter { !replaced.contains($0.id) } + Self.newestOfEach(new)
        var result = HomeAssembler().assembleBest(of: aligned.isEmpty ? [all] : [aligned, all])
        result.building = result.building.adoptingRoomDetails(from: home)
        return result
    }

    /// - Parameters:
    ///   - scans: the new ones. A scan with the ID of an existing room replaces it.
    ///   - known: the scans the home was built from, which say how high each floor is.
    public func add(_ scans: [ScannedRoom], to home: Building, known: [ScannedRoom]) -> HomeAssembler.Result {
        var result = HomeAssembler.Result(building: home, issues: [], measuredWalls: 0, scans: scans)
        guard let frame = home.floors.lazy.compactMap(\.scanFrame).first else {
            return result
        }
        // The home as scanned, so old and new positions agree. Measurements are applied again after.
        result.building.floors = home.floors.map(Calibrator.beforeFitting)
        var names = RoomNames(used: home.floors.flatMap(\.rooms).map(\.name))
        var changed: Set<Floor.ID> = []
        var heights = Self.worldHeights(of: home, known)

        for scan in Self.newestOfEach(scans) {
            guard let edges = RoomOutliner.outline(of: scan) else {
                result.issues.append(.unusableRoom(scan.id))
                continue
            }
            let index = Self.storey(for: scan, in: &result.building, &heights, frame)
            let floor = result.building.floors[index]
            let pass = HomeAssembler.Pass(scan: scan, edges: edges, frame: floor.scanFrame ?? frame)
            do throws(RoomInserter.Failure) {
                result.building.floors[index] = try place(
                    pass, curved: scan.walls.contains(where: \.isCurved), on: floor, names: &names,
                    result: &result)
                changed.insert(floor.id)
            } catch {
                switch error {
                case .overlaps(let other): result.issues.append(.roomInTheWay(scan.id, other))
                case .doesNotFit: result.issues.append(.roomDoesNotFit(scan.id))
                case .tooSmall: result.issues.append(.unusableRoom(scan.id))
                }
            }
        }
        // A floor that was made for a room which then didn't fit.
        result.building.floors.removeAll { $0.rooms.isEmpty && !home.floors.map(\.id).contains($0.id) }
        for index in result.building.floors.indices {
            let floor = result.building.floors[index]
            result.building.floors[index] =
                changed.contains(floor.id)
                ? Calibrator().fit(floor).floor : home.floors.first { $0.id == floor.id } ?? floor
        }
        return result
    }

    /// Of several scans of one room, for example after a pause, the one that saw most of it.
    private static func newestOfEach(_ scans: [ScannedRoom]) -> [ScannedRoom] {
        func area(_ scan: ScannedRoom) -> Double {
            abs(PlanGeometry.signedArea(RoomOutliner.outline(of: scan)?.map(\.start) ?? []))
        }
        var best: [ScannedRoom] = []
        for scan in scans {
            if let index = best.firstIndex(where: { $0.id == scan.id }) {
                if area(scan) > area(best[index]) { best[index] = scan }
            } else {
                best.append(scan)
            }
        }
        return best
    }

    // MARK: Storeys

    /// Each floor's height in the scan's coordinates.
    private static func worldHeights(of home: Building, _ known: [ScannedRoom]) -> [Floor.ID: Double] {
        let bases = Dictionary(known.map { ($0.id, $0.base) }, uniquingKeysWith: { first, _ in first })
        var result: [Floor.ID: Double] = [:]
        for floor in home.floors {
            let heights = floor.rooms.compactMap { bases[$0.id] }.sorted()
            if !heights.isEmpty { result[floor.id] = heights[heights.count / 2] }
        }
        // Floors without a scan of their own, for example drawn ones.
        if let seen = home.floors.first(where: { result[$0.id] != nil }), let height = result[seen.id] {
            for floor in home.floors where result[floor.id] == nil {
                result[floor.id] = height + floor.elevation - seen.elevation
            }
        }
        return result
    }

    private static func storey(
        for scan: ScannedRoom, in home: inout Building, _ heights: inout [Floor.ID: Double],
        _ frame: PlanFrame
    ) -> Int {
        // A room scanned again stays where it is, even if the height has drifted.
        if let index = home.floors.firstIndex(where: { $0.rooms.contains { $0.id == scan.id } }) {
            return index
        }
        let nearest = home.floors.indices.min {
            abs(heights[home.floors[$0].id, default: 0] - scan.base)
                < abs(heights[home.floors[$1].id, default: 0] - scan.base)
        }
        guard let nearest else {
            home.floors.append(Floor(name: "Ground Floor"))
            return 0
        }
        let known = home.floors[nearest]
        let above = scan.base - heights[known.id, default: 0]
        if abs(above) < sameStorey { return nearest }
        let elevation = known.elevation + above
        var floor = Floor(name: "", elevation: elevation)
        floor.name = home.floorName(at: elevation)
        floor.scanFrame = known.scanFrame ?? frame
        heights[floor.id] = scan.base
        let index = home.floors.firstIndex { $0.elevation > elevation } ?? home.floors.count
        home.floors.insert(floor, at: index)
        return index
    }

    // MARK: One room

    private func place(
        _ pass: HomeAssembler.Pass, curved: Bool, on floor: Floor, names: inout RoomNames,
        result: inout HomeAssembler.Result
    ) throws(RoomInserter.Failure) -> Floor {
        let old = floor.rooms.firstIndex { $0.id == pass.id }
        let heights = pass.edges.compactMap(\.height).sorted()
        let height = heights.isEmpty ? 2.7 : heights[heights.count / 2]
        var room: Room
        var cleared = floor
        if let old {
            room = floor.rooms[old]
            // A height someone measured is better than another scan.
            if room.ceilingProvenance != .measured {
                room.ceilingHeight = height
                room.ceilingProvenance = .scanned
            }
            cleared.removeRoom(room.id)
        } else {
            room = Room(
                id: pass.id, name: "", type: pass.type, boundary: [], ceilingHeight: height,
                ceilingProvenance: .scanned)
        }
        var inserter = RoomInserter()
        inserter.measuresSharedWalls = true
        inserter.provenance = .scanned
        var new = try inserter.insert(
            room, sides: pass.edges.map { .init(start: $0.start, end: $0.end, height: $0.height) },
            into: cleared, at: old)
        if old == nil, let index = new.rooms.firstIndex(where: { $0.id == room.id }) {
            new.rooms[index].name = names.next(for: room.type)
        }
        // Nothing can fail from here on, so issues are only reported for rooms that came in.
        if curved { result.issues.append(.curvedWall(pass.id)) }
        HomeAssembler().addOpenings(from: [pass], to: &new, result: &result)
        if old != nil { carryOver(room.id, from: floor, to: &new, result: &result) }
        return new
    }

    /// Moves what the user said about a room's old walls to its new ones.
    private func carryOver(
        _ id: Room.ID, from old: Floor, to new: inout Floor, result: inout HomeAssembler.Result
    ) {
        guard let was = old.rooms.first(where: { $0.id == id }),
            let now = new.rooms.first(where: { $0.id == id })
        else { return }
        let oldSides = old.sides(of: was)
        let newSides = new.sides(of: now)
        /// The side that faces the same way and is closest.
        func match(_ side: RoomSide, in sides: [RoomSide]) -> RoomSide? {
            func distance(_ other: RoomSide) -> Double {
                PlanGeometry.distance(
                    from: (side.start + side.end) / 2, toSegment: other.start, other.end)
            }
            return sides.filter { $0.direction.dot(side.direction) > 0.98 && distance($0) < Self.sameWall }
                .min { distance($0) < distance($1) }
        }

        for side in newSides {
            guard let before = match(side, in: oldSides), let edge = before.edges.first,
                let layer = old.wall(edge.wall)?.buildUp[edge.side]
            else { continue }
            for edge in side.edges {
                guard let index = new.walls.firstIndex(where: { $0.id == edge.wall }),
                    new.walls[index].kind == .solid
                else { continue }
                new.walls[index].buildUp[edge.side] = layer
            }
        }

        // The way a door opens can't be seen in a scan.
        let doors = was.boundary.compactMap { old.wall($0.wall) }.flatMap { wall in
            wall.openings.filter { $0.swing != nil }.map {
                (wall.start + wall.direction * $0.center, $0, wall)
            }
        }
        for edge in now.boundary {
            guard let index = new.walls.firstIndex(where: { $0.id == edge.wall }) else { continue }
            let wall = new.walls[index]
            for opening in wall.openings.indices where wall.openings[opening].swing == nil {
                let place = wall.start + wall.direction * wall.openings[opening].center
                guard let (_, door, oldWall) = doors.first(where: { ($0.0 - place).length < Self.sameWall }),
                    door.kind == wall.openings[opening].kind, var swing = door.swing
                else { continue }
                if oldWall.direction.dot(wall.direction) < 0 {
                    swing.hingeAtStart.toggle()
                    swing.opensTo = swing.opensTo == .positive ? .negative : .positive
                }
                new.walls[index].openings[opening].swing = swing
            }
        }

        new.measurements = old.measurements.compactMap { measurement in
            var measurement = measurement
            switch measurement.target {
            case .side(let wall, let face):
                guard let side = old.side(wall, face), side.room == id else { return measurement }
                guard let edge = match(side, in: newSides)?.edges.first else { return nil }
                measurement.target = .side(edge.wall, edge.side)
            case .thickness(let wall):
                if new.wall(wall) != nil { return measurement }
                guard let side = oldSides.first(where: { $0.edges.contains { $0.wall == wall } }),
                    let edge = match(side, in: newSides)?.edges.first
                else { return nil }
                measurement.target = .thickness(edge.wall)
            }
            return measurement
        }
        for _ in new.measurements.count..<old.measurements.count {
            result.issues.append(.measurementDropped(id))
        }
    }
}
