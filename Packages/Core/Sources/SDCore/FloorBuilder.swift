import Foundation

/// Turns room shapes into shared walls.
///
/// Shapes are drawn along wall centre lines. Edges that two rooms share become one wall,
/// and long edges are split where another room's corner touches them.
public struct FloorBuilder {
    public enum BuildError: Error, Equatable {
        case degenerateRoom(String)
        case noWallAt(PlanPoint)
        case openingDoesNotFit(PlanPoint)
    }

    public struct RoomShape: Sendable {
        public var name: String
        public var type: RoomType
        public var corners: [PlanPoint]
        public init(_ name: String, _ type: RoomType, _ corners: [PlanPoint]) {
            self.name = name
            self.type = type
            self.corners = corners
        }

        public init(_ name: String, _ type: RoomType, x: ClosedRange<Double>, y: ClosedRange<Double>) {
            self.init(
                name, type,
                [
                    [x.lowerBound, y.lowerBound], [x.upperBound, y.lowerBound],
                    [x.upperBound, y.upperBound], [x.lowerBound, y.upperBound],
                ])
        }
    }

    public var height = 2.7
    public var exteriorThickness = 0.3
    public var interiorThickness = 0.12
    public var provenance = Provenance.manual

    public init() {}

    public func build(name: String, elevation: Double = 0, rooms shapes: [RoomShape]) throws -> Floor {
        let vertices = shapes.flatMap(\.corners)
        var walls: [Wall] = []
        var rooms: [Room] = []
        for shape in shapes {
            guard abs(PlanGeometry.signedArea(shape.corners)) > 0.01 else {
                throw BuildError.degenerateRoom(shape.name)
            }
            // Same winding for all, so the inside is always on the walking direction's positive side.
            let corners =
                PlanGeometry.signedArea(shape.corners) > 0 ? shape.corners : shape.corners.reversed()
            var boundary: [Room.Edge] = []
            for index in corners.indices {
                let points = Self.split(corners[index], corners[(index + 1) % corners.count], at: vertices)
                for (start, end) in zip(points, points.dropFirst()) {
                    if let existing = walls.first(where: {
                        Self.same($0.start, start) && Self.same($0.end, end)
                    }) {
                        boundary.append(.init(wall: existing.id, side: .positive))
                    } else if let existing = walls.first(where: {
                        Self.same($0.start, end) && Self.same($0.end, start)
                    }) {
                        boundary.append(.init(wall: existing.id, side: .negative))
                    } else {
                        let wall = Wall(
                            start: start, end: end, thickness: exteriorThickness, height: height,
                            provenance: provenance)
                        walls.append(wall)
                        boundary.append(.init(wall: wall.id, side: .positive))
                    }
                }
            }
            rooms.append(
                Room(name: shape.name, type: shape.type, boundary: boundary, ceilingHeight: height))
        }
        var floor = Floor(name: name, elevation: elevation, walls: walls, rooms: rooms)
        let exterior = floor.exteriorSides()
        for index in floor.walls.indices where exterior[floor.walls[index].id] == nil {
            floor.walls[index].thickness = interiorThickness
        }
        return floor
    }

    private static func same(_ a: PlanPoint, _ b: PlanPoint) -> Bool {
        (a - b).length < PlanGeometry.tolerance
    }

    private static func split(_ start: PlanPoint, _ end: PlanPoint, at vertices: [PlanPoint]) -> [PlanPoint] {
        let direction = (end - start).normalized
        let length = (end - start).length
        let inner =
            vertices
            .filter { abs(direction.cross($0 - start)) < PlanGeometry.tolerance }
            .map { direction.dot($0 - start) }
            .filter { $0 > PlanGeometry.tolerance && $0 < length - PlanGeometry.tolerance }
            .sorted()
        var points = [start]
        for distance in inner {
            let point = start + direction * distance
            if !same(points[points.count - 1], point) { points.append(point) }
        }
        return points + [end]
    }
}

extension Floor {
    /// Cuts an opening into the wall whose centre line passes through `point`.
    public mutating func addOpening(
        _ kind: Opening.Kind, at point: PlanPoint, width: Double, height: Double, sill: Double = 0
    ) throws {
        let match = walls.indices.first { index in
            let wall = walls[index]
            let distance = wall.direction.dot(point - wall.start)
            return abs(wall.direction.cross(point - wall.start)) < 0.01 && distance >= 0
                && distance <= wall.length
        }
        guard let match else { throw FloorBuilder.BuildError.noWallAt(point) }
        let wall = walls[match]
        let center = wall.direction.dot(point - wall.start)
        guard center - width / 2 >= 0, center + width / 2 <= wall.length, sill + height <= wall.height,
            !wall.openings.contains(where: { abs($0.center - center) < ($0.width + width) / 2 })
        else { throw FloorBuilder.BuildError.openingDoesNotFit(point) }
        walls[match].openings.append(
            Opening(kind: kind, center: center, width: width, height: height, sill: sill))
    }

    /// Replaces the wall through `point` with an open boundary, for open-plan spaces.
    public mutating func openWall(at point: PlanPoint) throws {
        let match = walls.indices.first { index in
            let wall = walls[index]
            let distance = wall.direction.dot(point - wall.start)
            return abs(wall.direction.cross(point - wall.start)) < 0.01 && distance > 0
                && distance < wall.length
        }
        guard let match else { throw FloorBuilder.BuildError.noWallAt(point) }
        walls[match].kind = .open
        walls[match].thickness = 0
        walls[match].shift = 0
        walls[match].openings = []
    }
}
