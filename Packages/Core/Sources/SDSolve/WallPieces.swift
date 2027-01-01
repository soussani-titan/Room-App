import Foundation
import SDCore

/// Cuts shared lines into wall pieces that meet at common points.
struct WallPieces {
    struct Piece {
        var start: PlanPoint
        var end: PlanPoint
        var heights: [Double] = []
        var faces: [Wall.Side: Double] = [:]
        var usual: [Wall.Side: Double]
        var isOpen = true
        let id = UUID()
    }

    /// One side of a room: a face, and the corner it starts at.
    private struct Step {
        var face: Int
        var vertex: Int
    }

    /// Corners closer than this are the same corner.
    private static let snap = 0.03

    private let faces: [SharedLines.Face]
    private let roomStarts: [Int]
    private let group: [Int]
    private let lines: [SharedLines.Line]
    private var vertices: [PlanPoint] = []

    init(faces: [SharedLines.Face], roomStarts: [Int], shared: SharedLines) {
        self.faces = faces
        self.roomStarts = roomStarts
        group = shared.group
        lines = shared.lines
    }

    /// The pieces, and for each room its pieces in order.
    func build() -> (pieces: [Piece], boundaries: [[Room.Edge]]) {
        var this = self
        let paths = this.layOutRooms()
        return this.cut(paths)
    }

    /// Each room's corners, moved onto the shared lines.
    private mutating func layOutRooms() -> [[Step]] {
        var paths: [[Step]] = []
        var soft: [(path: Int, step: Int, point: PlanPoint)] = []
        for room in roomStarts.indices {
            let end = room + 1 < roomStarts.count ? roomStarts[room + 1] : faces.count
            var path = Array(roomStarts[room]..<end)
            // A short step between two parts of the same wall lives in the wall's shape instead.
            path = path.indices.filter { position in
                let previous = group[path[(position + path.count - 1) % path.count]]
                let next = group[path[(position + 1) % path.count]]
                return path.count <= 4 || previous != next || previous == group[path[position]]
                    || faces[path[position]].edge.length > SharedLines.thickestWall
            }.map { path[$0] }
            var steps: [Step] = []
            for position in path.indices {
                let current = path[position]
                let before = path[(position + path.count - 1) % path.count]
                let near = (faces[before].edge.end + faces[current].edge.start) / 2
                let (a, b) = (lines[group[before]], lines[group[current]])
                if let corner = Self.corner(from: a, to: b, near: near) {
                    steps.append(Step(face: current, vertex: vertex(corner, within: Self.snap)))
                    continue
                }
                // Straight on, for example from a wall into an open stretch.
                let point = b.point + b.direction * b.direction.dot(near - b.point)
                soft.append((paths.count, position, point))
                steps.append(Step(face: current, vertex: 0))
            }
            paths.append(steps)
        }
        // These points are vague, so they give way to a real corner nearby.
        for (path, step, point) in soft { paths[path][step].vertex = vertex(point, within: SharedLines.step) }
        return paths
    }

    private func cut(_ paths: [[Step]]) -> (pieces: [Piece], boundaries: [[Room.Edge]]) {
        var pieces: [Piece] = []
        var index: [[Int]: Int] = [:]
        var boundaries: [[Room.Edge]] = []
        for path in paths {
            var boundary: [Room.Edge] = []
            for position in path.indices {
                let start = path[position].vertex
                let end = path[(position + 1) % path.count].vertex
                guard start != end else { continue }
                let face = faces[path[position].face].edge
                let line = lines[group[path[position].face]]
                let stops = stops(from: start, to: end)
                for (from, to) in zip(stops, stops.dropFirst()) {
                    let number: Int
                    if let known = index[[min(from, to), max(from, to)]] {
                        number = known
                    } else {
                        number = pieces.count
                        index[[min(from, to), max(from, to)]] = number
                        let isAlongLine = (vertices[to] - vertices[from]).dot(line.direction) > 0
                        let usual =
                            isAlongLine
                            ? line.usual
                            : [.positive: line.usual[.negative]!, .negative: line.usual[.positive]!]
                        pieces.append(Piece(start: vertices[from], end: vertices[to], usual: usual))
                    }
                    let side: Wall.Side = pieces[number].start == vertices[from] ? .positive : .negative
                    boundary.append(.init(wall: pieces[number].id, side: side))
                    guard let height = face.height else { continue }
                    let middle = (vertices[from] + vertices[to]) / 2
                    let onFace = face.start + face.direction * face.direction.dot(middle - face.start)
                    let inward = (vertices[to] - vertices[from]).normalized.perpendicular
                    pieces[number].isOpen = false
                    pieces[number].heights.append(height)
                    pieces[number].faces[side] = inward.dot(onFace - middle)
                }
            }
            boundaries.append(boundary)
        }
        return (pieces, boundaries)
    }

    private mutating func vertex(_ point: PlanPoint, within reach: Double) -> Int {
        let nearest = vertices.indices.min {
            (vertices[$0] - point).length < (vertices[$1] - point).length
        }
        if let nearest, (vertices[nearest] - point).length < reach { return nearest }
        vertices.append(point)
        return vertices.count - 1
    }

    /// Nil when the lines run on in the same direction.
    private static func corner(from a: SharedLines.Line, to b: SharedLines.Line, near point: PlanPoint)
        -> PlanPoint?
    {
        guard abs(a.direction.cross(b.direction)) > 0.035,
            let crossing = PlanGeometry.intersection(a.point, a.direction, b.point, b.direction),
            (crossing - point).length < 1
        else { return nil }
        return crossing
    }

    /// Every vertex on the way, so a long wall is cut where another room's wall meets it.
    private func stops(from start: Int, to end: Int) -> [Int] {
        let origin = vertices[start]
        let direction = (vertices[end] - origin).normalized
        let length = (vertices[end] - origin).length
        let between = vertices.indices.filter { index in
            guard index != start, index != end else { return false }
            let along = direction.dot(vertices[index] - origin)
            return along > 0 && along < length && abs(direction.cross(vertices[index] - origin)) < Self.snap
        }
        return [start]
            + between.sorted { direction.dot(vertices[$0] - origin) < direction.dot(vertices[$1] - origin) }
            + [end]
    }
}
