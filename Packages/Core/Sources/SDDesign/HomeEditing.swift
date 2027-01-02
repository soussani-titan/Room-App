import Foundation
import SDCore

/// Changes to whole floors. Floors stay sorted from bottom to top.
extension Building {
    /// How far apart two floors are when nobody has measured it: ceiling height plus slab.
    private static let slab = 0.3

    /// Adds a floor on top, or below all others.
    /// - Parameter copiesWalls: starts with one room inside the outer walls of the floor next to it.
    public mutating func addFloor(above: Bool, copiesWalls: Bool, roomName: String) -> Floor.ID {
        let sorted = floors.sorted { $0.elevation < $1.elevation }
        func height(_ floor: Floor) -> Double {
            (floor.rooms.filter { !$0.type.isOutdoor }.map(\.ceilingHeight).max() ?? 2.7) + Self.slab
        }
        let neighbour = above ? sorted.last : sorted.first
        let elevation = neighbour.map { above ? $0.elevation + height($0) : $0.elevation - height($0) } ?? 0
        var floor = Floor(name: floorName(at: elevation), elevation: elevation)
        if copiesWalls, let neighbour, let outline = neighbour.outerWalls() {
            let ceiling = neighbour.rooms.map(\.ceilingHeight).max() ?? 2.7
            var builder = FloorBuilder()
            builder.height = ceiling
            builder.exteriorThickness = outline.thickness
            if let built = try? builder.build(
                name: floor.name, rooms: [.init(roomName, .other, outline.corners)])
            {
                floor.walls = built.walls
                floor.rooms = built.rooms
            }
        }
        // The same place in the world, so later scans still fit.
        floor.scanFrame = neighbour?.scanFrame
        floors.append(floor)
        sortFloors()
        return floor.id
    }

    public mutating func deleteFloor(_ id: Floor.ID) { floors.removeAll { $0.id == id } }

    /// Sets the distance from the floor below, surface to surface. Higher floors move along.
    @discardableResult
    public mutating func setHeight(of id: Floor.ID, aboveFloorBelow height: Double) -> Bool {
        guard let floor = floors.first(where: { $0.id == id }), let below = self.floor(below: id),
            (1...10).contains(height)
        else { return false }
        let change = below.elevation + height - floor.elevation
        for index in floors.indices where floors[index].elevation >= floor.elevation {
            floors[index].elevation += change
        }
        return true
    }

    /// The next floor down, to line `id` up with.
    public func floor(below id: Floor.ID) -> Floor? {
        guard let floor = floors.first(where: { $0.id == id }) else { return nil }
        return floors.filter { $0.elevation < floor.elevation }.max { $0.elevation < $1.elevation }
    }

    private mutating func sortFloors() {
        floors = floors.enumerated().sorted {
            ($0.element.elevation, $0.offset) < ($1.element.elevation, $1.offset)
        }
        .map(\.element)
    }
}

extension Floor {
    /// The shape of the building around all rooms, along the walls' lines.
    public func outerWalls() -> (corners: [PlanPoint], thickness: Double)? {
        // Walk along the facades with the home on the positive side.
        var steps: [(start: PlanPoint, end: PlanPoint, thickness: Double)] = []
        for (id, outside) in facades() {
            guard let wall = wall(id) else { continue }
            steps.append(
                outside == .negative
                    ? (wall.start, wall.end, wall.thickness) : (wall.end, wall.start, wall.thickness))
        }
        var loops: [[(start: PlanPoint, end: PlanPoint, thickness: Double)]] = []
        while let first = steps.popLast() {
            var loop = [first]
            while let next = steps.firstIndex(where: { ($0.start - loop[loop.count - 1].end).length < 1e-3 })
            {
                loop.append(steps.remove(at: next))
            }
            if (loop[loop.count - 1].end - first.start).length < 1e-3 { loops.append(loop) }
        }
        func area(_ loop: [(start: PlanPoint, end: PlanPoint, thickness: Double)]) -> Double {
            PlanGeometry.signedArea(loop.map(\.start))
        }
        guard let largest = loops.max(by: { area($0) < area($1) }), area(largest) > 1 else { return nil }
        let thicknesses = largest.map(\.thickness).filter { $0 > 0 }.sorted()
        return (
            PlanGeometry.removingStraightPoints(largest.map(\.start)),
            thicknesses.isEmpty ? 0.3 : thicknesses[thicknesses.count / 2]
        )
    }

    /// The whole floor turned around a point, then moved.
    public func moved(by offset: PlanPoint, turnedBy angle: Double = 0, around center: PlanPoint = .zero)
        -> Floor
    {
        func place(_ point: PlanPoint) -> PlanPoint {
            PlanFrame.turn(point - center, by: angle) + center + offset
        }
        var result = self
        for index in walls.indices {
            result.walls[index].start = place(walls[index].start)
            result.walls[index].end = place(walls[index].end)
        }
        result.unfittedWalls = unfittedWalls?.mapValues {
            var position = $0
            position.start = place($0.start)
            position.end = place($0.end)
            return position
        }
        if let frame = scanFrame {
            // The same point of the floor must still be at the same place in the scan.
            let turned = frame.angle - angle
            result.scanFrame = PlanFrame(
                origin: frame.toWorld(center) - PlanFrame.turn(center + offset, by: turned), angle: turned)
        }
        return result
    }
}
