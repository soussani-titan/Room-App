import Foundation

/// What the camera recognized in the boxes RoomPlan found.
///
/// RoomPlan knows 16 kinds of furniture. A piano isn't one of them and becomes a cabinet or a table.
/// So while someone scans, the phone also looks at each box with its own image recognition. One look
/// can be wrong, so several are averaged.
public struct Sightings: Codable, Sendable, Equatable {
    private struct Sighting: Codable, Sendable, Equatable {
        /// Middle of the box, in world coordinates.
        var center: SIMD3<Double>
        var looks = 0
        /// Sums over all looks.
        var scores: [String: Double] = [:]
    }

    private var all: [Sighting] = []

    /// Boxes move a little while RoomPlan learns more.
    private static let reach = 0.5
    static let enoughLooks = 2
    public static let mostLooks = 6
    /// On average over all looks. The neighbours are in the picture too.
    private static let least = 0.3

    public init() {}

    public var isEmpty: Bool { all.isEmpty }

    /// What the image recognition calls things, and what they are here.
    public static let names = [
        "piano": "piano", "organ_instrument": "piano", "bookshelf": "shelf", "desk": "desk",
        "refrigerator": "refrigerator", "laundry_machine": "washerDryer", "dishwasher": "dishwasher",
        "fireplace": "fireplace",
    ]

    /// Kinds that RoomPlan uses for what it doesn't know.
    public static func isUnclear(_ category: String) -> Bool { category == "storage" || category == "table" }

    public func looks(at center: SIMD3<Double>) -> Int { index(at: center).map { all[$0].looks } ?? 0 }

    private func index(at center: SIMD3<Double>) -> Int? {
        func distance(_ index: Int) -> Double {
            let way = all[index].center - center
            return (way * way).sum().squareRoot()
        }
        return all.indices.filter { distance($0) < Self.reach }.min { distance($0) < distance($1) }
    }

    /// - Parameter labels: what the image recognition said, from 0 to 1.
    public mutating func add(_ labels: [String: Double], at center: SIMD3<Double>) {
        let index = index(at: center) ?? all.endIndex
        if index == all.endIndex { all.append(Sighting(center: center)) }
        all[index].center = center
        all[index].looks += 1
        // Two words for the same thing count once.
        let scores = Dictionary(
            labels.compactMap { label, score in Self.names[label].map { ($0, score) } }, uniquingKeysWith: max
        )
        all[index].scores.merge(scores, uniquingKeysWith: +)
    }

    /// Changes what the camera knows better, where the size allows it.
    public func naming(_ room: ScannedRoom) -> ScannedRoom {
        var room = room
        for index in room.objects.indices {
            let object = room.objects[index]
            guard Self.isUnclear(object.category), let found = self.index(at: object.middle),
                all[found].looks >= Self.enoughLooks
            else { continue }
            let looks = Double(all[found].looks)
            let best = all[found].scores.filter { $0.value / looks >= Self.least }
                .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
                .first { object.canBe($0.key) }
            switch best?.key {
            case nil: break
            case "shelf", "desk":
                room.objects[index].kind = [object.kind, best?.key].compactMap(\.self).joined(separator: " ")
            case let name?: room.objects[index].category = name
            }
        }
        return room
    }

    // MARK: Pictures

    /// A part of a picture, in pixels from the top left.
    public struct Crop: Sendable, Equatable {
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
    }

    /// The part of a picture that shows a box, with some of what is around it. Nil when too little of
    /// the box is visible to tell what it is.
    /// - Parameter corners: of the box, in pixels.
    public static func crop(_ corners: [PlanPoint], in picture: PlanPoint) -> Crop? {
        guard let first = corners.first else { return nil }
        let (low, high) = (corners.reduce(first, pointwiseMin), corners.reduce(first, pointwiseMax))
        let size = high - low
        guard size.x > 0, size.y > 0 else { return nil }
        let (start, end) = (pointwiseMax(low, .zero), pointwiseMin(high, picture))
        let seen = end - start
        guard seen.x > 0.12 * picture.x, seen.y > 0.12 * picture.y,
            seen.x * seen.y > 0.55 * size.x * size.y
        else { return nil }
        let margin = seen * 0.08
        let (from, to) = (pointwiseMax(start - margin, .zero), pointwiseMin(end + margin, picture))
        return Crop(x: from.x, y: from.y, width: to.x - from.x, height: to.y - from.y)
    }
}

extension ScannedRoom.Object {
    /// Middle of the box, in world coordinates.
    public var middle: SIMD3<Double> { [center.x, bottom + size.y / 2, center.y] }

    /// Whether something of this size can be that.
    fileprivate func canBe(_ name: String) -> Bool {
        let (wide, narrow, h) = (max(size.x, size.z), min(size.x, size.z), size.y)
        return switch name {
        case "piano": (1.05...2.9).contains(wide) && (0.2...1.7).contains(narrow) && (0.6...1.6).contains(h)
        case "refrigerator": (0.45...1.2).contains(wide) && narrow > 0.4 && h > 0.7
        case "washerDryer": (0.5...0.8).contains(wide) && narrow > 0.35 && h > 0.7
        case "dishwasher": (0.4...0.75).contains(wide) && narrow > 0.35 && (0.65...1).contains(h)
        case "fireplace": wide > 0.5 && h > 0.5 && category == "storage"
        case "shelf": category == "storage"
        case "desk": category == "table"
        default: false
        }
    }
}
