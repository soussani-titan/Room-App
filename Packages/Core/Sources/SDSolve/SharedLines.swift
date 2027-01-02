import Foundation
import SDCore

/// Finds which wall faces belong to the same wall, and one reference line for each wall.
struct SharedLines {
    static let thickestWall = 0.5
    static let thinnestWall = 0.05
    /// Faces this close to one plane belong to one wall. Covers drift between rooms.
    static let planeTolerance = 0.08
    static let parallel = sin(6 * Double.pi / 180)
    /// Steps in a wall up to this deep don't split it in two.
    static let step = 0.2

    /// The line number of each face.
    let group: [Int]
    let lines: [Line]

    struct Face {
        let room: Int
        let edge: RoomOutliner.Edge
        /// Away from the room, into the wall.
        var outward: PlanPoint { -edge.direction.perpendicular }
    }

    struct Line {
        var point: PlanPoint
        var direction: PlanPoint
        /// From the line to the surface on each side, for stretches only one room has seen.
        var usual: [Wall.Side: Double]
    }

    /// True when two faces from different rooms belong to the same wall.
    private static func shareWall(_ a: Face, _ b: Face) -> Bool {
        let direction = a.edge.direction
        guard abs(direction.cross(b.edge.direction)) < parallel else { return false }
        let from = direction.dot(b.edge.start - a.edge.start)
        let to = direction.dot(b.edge.end - a.edge.start)
        let overlap = min(a.edge.length, max(from, to)) - max(0, min(from, to))
        // Compare the faces where they are closest to each other, not at far ends.
        let along = (max(0, min(from, to)) + min(a.edge.length, max(from, to))) / 2
        let here = a.edge.start + direction * along
        let there = b.edge.start + b.edge.direction * b.edge.direction.dot(here - b.edge.start)
        let gap = a.outward.dot(there - here)
        if direction.dot(b.edge.direction) < 0 {
            return overlap > min(0.2, a.edge.length / 2, b.edge.length / 2)
                && gap > -planeTolerance && gap < thickestWall
        }
        // Side by side along the same wall, for example two rooms behind one facade.
        return abs(gap) < planeTolerance && overlap > -0.7 && overlap < 0.1
    }

    init(faces: [Face], roomStarts: [Int], defaultThickness: Double) {
        var parent = Array(faces.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index { index = parent[index] }
            return index
        }
        for a in faces.indices where faces[a].edge.length > Self.step {
            for b in faces.indices where b > a && faces[a].room != faces[b].room {
                guard faces[b].edge.length > Self.step else { continue }
                if Self.shareWall(faces[a], faces[b]) { parent[root(b)] = root(a) }
            }
        }
        // One straight wall within a room, possibly with an open stretch or a small step.
        for index in faces.indices {
            let room = faces[index].room
            let start = roomStarts[room]
            let count = (room + 1 < roomStarts.count ? roomStarts[room + 1] : faces.count) - start
            func following(_ steps: Int) -> Int { start + (index - start + steps) % count }
            let next = following(1)
            let others = count > 4 && faces[next].edge.length <= Self.step ? [next, following(2)] : [next]
            for other in others where other != index {
                let (a, b) = (faces[index].edge, faces[other].edge)
                if abs(a.direction.cross(b.direction)) < 0.035, a.direction.dot(b.direction) > 0 {
                    parent[root(other)] = root(index)
                }
            }
        }

        var numbers: [Int: Int] = [:]
        let group = faces.indices.map { index -> Int in
            let root = root(index)
            if let number = numbers[root] { return number }
            numbers[root] = numbers.count
            return numbers.count - 1
        }
        self.group = group
        lines = (0..<numbers.count).map { number in
            Self.line(
                through: faces.indices.filter { group[$0] == number }.map { faces[$0].edge },
                defaultThickness: defaultThickness)
        }
    }

    private static func line(through edges: [RoomOutliner.Edge], defaultThickness: Double) -> Line {
        let longest = edges.max { $0.length < $1.length }!.direction
        let direction = edges.reduce(PlanPoint.zero) { sum, edge in
            sum + edge.direction * (edge.length * (edge.direction.dot(longest) < 0 ? -1 : 1))
        }.normalized
        let normal = direction.perpendicular
        // Rooms on the positive side walk along the line, the others against it.
        var positive: [Double] = []
        var negative: [Double] = []
        for edge in edges {
            let position = normal.dot(edge.middle)
            if edge.direction.dot(direction) > 0 {
                positive.append(position)
            } else {
                negative.append(position)
            }
        }
        // With no wall at all, the line is simply where the scan's floor ended.
        let half = edges.contains { $0.height != nil } ? defaultThickness / 2 : 0
        let position: Double
        switch (positive.min(), negative.max()) {
        case (let above?, let below?): position = (above + below) / 2
        case (let above?, nil): position = above - half
        case (nil, let below?): position = below + half
        case (nil, nil): position = 0
        }
        // Only real walls say anything about thickness; an open stretch has none.
        func seen(_ sign: Double) -> Double? {
            let distances = edges.filter { $0.height != nil && $0.direction.dot(direction) * sign > 0 }
                .map { (normal.dot($0.middle) - position) * sign }.sorted()
            return distances.isEmpty ? nil : max(distances[distances.count / 2], thinnestWall / 2)
        }
        // A side nobody saw: assume the whole wall has the default thickness.
        func unseen(opposite: Double?) -> Double {
            max(defaultThickness - (opposite ?? defaultThickness / 2), thinnestWall / 2)
        }
        let (above, below) = (seen(1), seen(-1))
        let center = edges.reduce(PlanPoint.zero) { $0 + $1.middle } / Double(edges.count)
        return Line(
            point: direction * direction.dot(center) + normal * position, direction: direction,
            usual: [
                .positive: above ?? unseen(opposite: below),
                .negative: below ?? unseen(opposite: above),
            ])
    }
}
