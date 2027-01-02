import Foundation

/// A photo of the home with the place it was taken from, for example of pipes before the plaster
/// goes on. Everything is in the home's own coordinates.
public struct SitePhoto: Codable, Sendable, Equatable, Identifiable {
    /// How far the picture reaches from the line of sight, at one metre in front of the camera.
    public struct Edges: Codable, Sendable, Equatable {
        public var left: Double
        public var right: Double
        public var top: Double
        public var bottom: Double

        public init(left: Double, right: Double, top: Double, bottom: Double) {
            (self.left, self.right, self.top, self.bottom) = (left, right, top, bottom)
        }

        /// - Parameters:
        ///   - size: of the picture in pixels.
        ///   - focal: focal lengths in pixels.
        ///   - middle: where the line of sight goes through the picture, from its top left.
        public init(size: PlanPoint, focal: PlanPoint, middle: PlanPoint) {
            left = middle.x / focal.x
            right = (size.x - middle.x) / focal.x
            top = middle.y / focal.y
            bottom = (size.y - middle.y) / focal.y
        }

        /// The picture turned clockwise by a quarter.
        fileprivate var turned: Edges { Edges(left: bottom, right: top, top: left, bottom: right) }
    }

    public let id: UUID
    public var date: Date
    public var floor: Floor.ID
    public var room: Room.ID?
    public var note: String
    public var eye: SIMD3<Double>
    /// Directions of the picture's right and upper side, each one long.
    public var right: SIMD3<Double>
    public var up: SIMD3<Double>
    public var edges: Edges

    public init(
        id: UUID = UUID(), date: Date = Date(), floor: Floor.ID, room: Room.ID?, note: String = "",
        eye: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>, edges: Edges
    ) {
        self.id = id
        self.date = date
        self.floor = floor
        self.room = room
        self.note = note
        self.eye = eye
        self.right = right
        self.up = up
        self.edges = edges
    }

    /// Turns the picture until its upper side is up, however the phone was held.
    /// - Returns: by how many quarters clockwise the pixels have to be turned.
    public mutating func makeUpright() -> Int {
        var best = (turns: 0, right: right, up: up, edges: edges)
        var (right, up, edges) = (right, up, edges)
        for turns in 1..<4 {
            (right, up) = (up, -right)
            edges = edges.turned
            // Looking straight down, no side is up. Then it stays as it is.
            if up.y > best.up.y + 0.1 { best = (turns, right, up, edges) }
        }
        (self.right, self.up, self.edges) = (best.right, best.up, best.edges)
        return best.turns
    }

    /// Where the camera looks.
    public var ahead: SIMD3<Double> {
        [
            up.y * right.z - up.z * right.y, up.z * right.x - up.x * right.z,
            up.x * right.y - up.y * right.x,
        ]
    }

    /// Metres to the right, up and ahead of the camera.
    public func seen(_ point: SIMD3<Double>) -> SIMD3<Double> {
        let way = point - eye
        return [(way * right).sum(), (way * up).sum(), (way * ahead).sum()]
    }

    /// Where a point is in the picture: from 0 on the left to 1 on the right, and from 0 at the bottom
    /// to 1 at the top. Nil for what is behind the camera.
    public func spot(of point: SIMD3<Double>) -> SIMD2<Double>? {
        let seen = seen(point)
        guard seen.z > 0.01 else { return nil }
        let across = (seen.x / seen.z + edges.left) / (edges.left + edges.right)
        let upwards = (seen.y / seen.z + edges.bottom) / (edges.bottom + edges.top)
        return [across, upwards]
    }
}
