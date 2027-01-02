import Foundation
import SDCatalog
import SDCore

/// Turns the furniture a scan has seen into pieces in the plan: the kind that fits best, in the
/// size, at the height and at the angle it really has.
///
/// RoomPlan reports one box per piece. What is inside that box, like a stepped top or a sloped side,
/// it doesn't see.
public enum ScannedFurniture {
    /// - Parameter items: what is there already. A piece that stands in the same place is left out.
    public static func items(
        from scans: [ScannedRoom], in building: Building, besides items: [PlacedItem] = []
    ) -> [PlacedItem] {
        var result: [PlacedItem] = []
        for scan in scans {
            guard
                let floor = building.floors.first(where: { $0.rooms.contains { $0.id == scan.id } }),
                let frame = floor.scanFrame
            else { continue }
            let boxes = scan.objects.compactMap { Box($0, base: scan.base, frame) }
            // From the floor up, so that a television finds what it stands on.
            for box in boxes.sorted(by: { $0.bottom < $1.bottom }) {
                guard let room = room(at: box.center, on: floor) else { continue }
                for item in pieces(for: box, among: boxes, in: room, on: floor)
                where !(items + result).contains(where: { isSamePlace($0, item) }) {
                    result.append(item)
                }
            }
        }
        return result
    }

    // MARK: Boxes

    private struct Box {
        var category: String
        var kind: String
        var center: PlanPoint
        var along: PlanPoint
        /// Width, height and depth.
        var size: SIMD3<Double>
        var bottom: Double
        var top: Double { bottom + size.y }
        var footprint: [PlanPoint] { shape.footprint }

        private var shape: PlacedItem {
            PlacedItem(
                catalogID: "", floor: UUID(), position: center, angle: atan2(along.y, along.x), size: size)
        }

        init?(_ object: ScannedRoom.Object, base: Double, _ frame: PlanFrame) {
            guard (0..<3).allSatisfy({ object.size[$0].isFinite && object.size[$0] < 10 }),
                object.size.x > 0.05, object.size.y > 0.02, object.direction.length > 0.5
            else { return nil }
            category = object.category
            kind = object.kind?.lowercased() ?? ""
            center = frame.toPlan(object.center)
            along = PlanFrame.turn(object.direction, by: -frame.angle).normalized
            size = object.size
            size.z = max(size.z, 0.03)
            bottom = object.bottom - base
        }

        /// The same box, seen with its left side in front.
        var turned: Box {
            var box = self
            box.along = along.perpendicular
            box.size = [size.z, size.y, size.x]
            return box
        }
    }

    private static func room(at point: PlanPoint, on floor: Floor) -> Room? {
        if let room = floor.rooms.first(where: { PlanGeometry.contains(floor.outline(of: $0), point) }) {
            return room
        }
        // Flat things on a wall can end up just inside it.
        return floor.rooms.first { room in
            floor.sides(of: room).contains {
                PlanGeometry.distance(from: point, toSegment: $0.start, $0.end) < 0.3
            }
        }
    }

    private static func isSamePlace(_ a: PlacedItem, _ b: PlacedItem) -> Bool {
        guard a.floor == b.floor, a.catalogItem?.isRug != true, a.mount != .ceiling,
            (a.position - b.position).length < a.size.x + a.size.z + b.size.x + b.size.z
        else { return false }
        let shared = min(a.elevation + a.size.y, b.elevation + b.size.y) - max(a.elevation, b.elevation)
        // A bowl sits inside its cabinet.
        guard shared > 0.5 * min(a.size.y, b.size.y), a.catalogItem?.isBuiltIn == b.catalogItem?.isBuiltIn
        else { return false }
        let smaller = min(a.size.x * a.size.z, b.size.x * b.size.z)
        return PlanGeometry.sharedArea(a.footprint, b.footprint) > 0.45 * smaller
    }

    // MARK: What it is

    private struct Match {
        var id: String
        var joinery: Joinery?
        var size: SIMD3<Double>?
        var elevation: Double?

        init(
            _ id: String, _ joinery: Cabinet? = nil, size: SIMD3<Double>? = nil, elevation: Double? = nil
        ) {
            self.id = id
            self.joinery = joinery.map(Joinery.cabinet)
            self.size = size
            self.elevation = elevation
        }
    }

    private enum Back { case none, wall, headboard }

    private static func back(_ category: String, _ size: SIMD3<Double>) -> Back {
        switch category {
        case "chair", "table": .none
        case "piano" where min(size.x, size.z) > 1: .none  // A grand piano.
        case "bed": .headboard
        default: .wall
        }
    }

    private static func pieces(
        for scanned: Box, among boxes: [Box], in room: Room, on floor: Floor
    ) -> [PlacedItem] {
        var box = facingRoom(scanned, in: room, on: floor)
        // Nobody's sofa floats: the box just starts where the phone first saw it.
        let hangs = ["storage", "television", "sink", "oven", "stove"].contains(box.category)
        if !hangs || box.bottom < 0.12 {
            box.size.y = max(box.top, 0.05)
            box.bottom = 0
        }
        box.size.y = min(box.size.y, max(room.finishedHeight - box.bottom, 0.1))
        return matches(for: box, among: boxes, in: room).compactMap { match in
            guard let item = Catalog.item(match.id) else {
                assertionFailure(match.id)
                return nil
            }
            var placed = item.placed(on: floor.id, at: box.center)
            placed.angle = atan2(box.along.y, box.along.x)
            placed.joinery = match.joinery
            placed.size = match.size ?? sized(item, like: box.size)
            placed.elevation = max(
                min(match.elevation ?? box.bottom, room.finishedHeight - placed.size.y), 0)
            // With another depth, the back stays where it is.
            placed.position -= placed.front * ((box.size.z - placed.size.z) / 2)
            return placed
        }
    }

    /// Scans are a few centimetres off, which is fine for a cupboard. A dishwasher that is half as
    /// deep is a mistake.
    private static func sized(_ item: CatalogItem, like size: SIMD3<Double>) -> SIMD3<Double> {
        item.isResizable && item.smallest.x < item.size.x * 0.5
            ? pointwiseMax(size, [0.05, 0.02, 0.02])
            : pointwiseMin(pointwiseMax(size, item.size * 0.75), item.size * 1.35)
    }

    private static func matches(for box: Box, among boxes: [Box], in room: Room) -> [Match] {
        let (w, h, d) = (box.size.x, box.size.y, box.size.z)
        switch box.category {
        case "storage": return [storage(box, in: room)]
        case "refrigerator":
            if w > 0.8 { return [Match("fridge-side-by-side")] }
            return [Match(h < 1.2 ? "fridge-small" : h > 1.9 ? "fridge-60" : "fridge-tall")]
        case "stove", "oven":
            if h < 0.25 { return [Match("hob-60", elevation: box.top - 0.05)] }
            if box.bottom > 0.25 || h < 0.7 { return [Match("oven")] }
            // A cooker on the floor: an oven with a hob on top.
            let top = min(max(h, 0.8), 1)
            let base = Cabinet.grid(1, [.init(.drawer, 0.16), .init(.panel, 0.84)], handle: .none)
            return [
                Match("base-cabinet-60", base, size: [w, top - 0.05, d]),
                Match("oven", size: [max(w - 0.02, 0.4), 0.58, max(d, 0.4)], elevation: top - 0.7),
                Match("hob-60", size: [max(w - 0.02, 0.4), 0.05, max(d - 0.06, 0.4)], elevation: top - 0.05),
            ]
        case "dishwasher": return [Match("dishwasher-60")]
        case "washerDryer":
            guard h > 1.3 else { return [Match("washing-machine")] }
            return [
                Match("washing-machine", size: [w, h / 2, d]),
                Match("dryer", size: [w, h / 2, d], elevation: h / 2),
            ]
        case "sink":
            if [.bathroom, .toilet, .laundry].contains(room.type)
                || boxes.contains(where: { ["toilet", "bathtub"].contains($0.category) })
            {
                let rim = box.bottom + h
                if h > 0.5 { return [Match("vanity-60", elevation: max(rim - 0.6, 0))] }
                return [Match(w < 0.48 ? "washbasin-small" : "washbasin", elevation: max(rim - 0.19, 0.4))]
            }
            // The bowl goes into the worktop. Its tap stands 31 cm above that.
            return h > 0.6
                ? [Match("kitchen-sink")]
                : [Match("fitted-sink-bowl", elevation: max(box.top - 0.19, 0.5))]
        case "toilet": return [Match("toilet")]
        case "bathtub": return [Match("bathtub")]
        case "bed":
            if h > 1.35 { return [Match("bunk-bed")] }
            if d < 1.5 { return [Match("crib")] }
            let widths = [90, 120, 140, 160, 180, 200]
            let width = widths.min { abs(Double($0) / 100 - w) < abs(Double($1) / 100 - w) }!
            return [Match("bed-\(width)")]
        case "sofa":
            if box.kind.contains("single") || w < 1.15 { return [Match("armchair")] }
            if box.kind.contains("extension") { return [Match("sofa-module", size: box.size)] }
            if d > 1.3 { return [Match("sofa-chaise-right", size: box.size)] }
            return [Match(w < 1.9 ? "sofa-2" : "sofa-3", size: [w, min(max(h, 0.6), 1.1), d])]
        case "chair":
            if box.kind.contains("stool") { return [Match(h > 0.55 ? "bar-stool" : "stool")] }
            if box.kind.contains("swivel") || room.type == .office { return [Match("office-chair")] }
            return [Match(w > 0.68 && d > 0.68 ? "armchair-light" : "dining-chair-wood")]
        case "table": return [Match(table(box, in: room))]
        case "television": return [television(box, among: boxes)]
        case "fireplace": return [Match("fireplace")]
        case "piano":
            if min(w, d) > 1 { return [Match("piano-grand", size: box.size)] }
            return [Match(h < 0.98 ? "piano-digital" : "piano-upright")]
        // Stairs need a hole in the floor above, so they aren't furniture.
        default: return []
        }
    }

    private static func storage(_ box: Box, in room: Room) -> Match {
        typealias Row = Cabinet.Row
        let (w, h, d) = (box.size.x, box.size.y, box.size.z)
        /// As many doors as a cabinet of this width has.
        func doors(_ width: Double, _ rows: [Row], base: Cabinet.Base = .plinth, hasTop: Bool = false)
            -> Cabinet?
        {
            let count = Int((w / width).rounded())
            return count > 1 ? Cabinet.grid(count, rows, base: base, hasTop: hasTop) : nil
        }
        if box.kind.contains("shelf") {
            if box.bottom > 0.5 { return Match(h < 0.15 ? "wall-shelf" : "wall-cubes") }
            if h > 1.1 { return Match(w > 1.2 ? "bookcase-wide" : "bookcase") }
            return Match("cube-shelf-4")
        }
        if box.bottom > 0.9 {
            return Match("wall-cabinet-60", doors(0.6, [Row(.door)], base: .none))
        }
        switch room.type {
        case .kitchen where h > 1.4:
            return Match("pantry-cabinet", doors(0.6, [Row(.door, 1), Row(.door, 1.7)]))
        case .kitchen where h > 0.7 && h < 1.1 && d > 0.45:
            return Match("base-cabinet-60", doors(0.6, [Row(.door)], hasTop: true))
        case .bathroom, .toilet: if h > 0.9, w < 0.8 { return Match("bathroom-cabinet") }
        default: break
        }
        if box.bottom > 0.12, h < 0.7 { return Match("tv-unit-hanging") }
        if h > 1.5 {
            if d < 0.4 { return Match(w > 1.4 ? "bookcase-wide" : "bookcase-doors") }
            if w < 1.2 { return Match("wardrobe-2", w < 0.7 ? nil : Cabinet.grid(2, [Row(.door)])) }
            return Match(w < 1.8 ? "wardrobe-3" : "wardrobe-4", doors(0.5, [Row(.door)]))
        }
        if h > 1 { return Match(w < 0.9 ? "chest-tall" : "bookcase-doors") }
        if room.type == .bedroom, w < 0.7, h < 0.75 { return Match("nightstand", size: box.size) }
        if h < 0.62, w > 1 { return Match(w > 2 ? "tv-unit-long" : "tv-unit") }
        if w > 1.1 { return Match(room.type == .bedroom ? "chest-6" : "sideboard") }
        return Match("chest-3")
    }

    private static func table(_ box: Box, in room: Room) -> String {
        let (w, h, d) = (box.size.x, box.size.y, box.size.z)
        let isRound =
            ["round", "circ", "ellip", "oval"].contains { box.kind.contains($0) } && abs(w - d) < 0.3 * w
        if h > 0.9 { return "bar-table" }
        if w < 0.6, d < 0.6 { return "side-table" }
        if box.kind.contains("coffee") || h < 0.56 { return isRound ? "coffee-table-round" : "coffee-table" }
        if isRound { return "dining-table-round" }
        if box.kind.contains("desk") || [.office, .bedroom, .kids].contains(room.type) {
            return w > 1.4 ? "desk-160" : "desk-120"
        }
        if w < 0.95 { return "dining-table-small" }
        return w < 1.5
            ? "dining-table-4" : w < 2 ? "dining-table-6" : w < 2.5 ? "dining-table-8" : "dining-table-10"
    }

    private static func television(_ box: Box, among boxes: [Box]) -> Match {
        let under = boxes.first { other in
            (other.category == "storage" || other.category == "table")
                && abs(other.top - box.bottom) < 0.15 && PlanGeometry.contains(other.footprint, box.center)
        }
        if let under { return Match(box.size.x < 1.35 ? "tv-stand-55" : "tv-stand-65", elevation: under.top) }
        let sizes = [(32, 0.72), (43, 0.96), (50, 1.12), (55, 1.23), (65, 1.45), (75, 1.67), (85, 1.89)]
        let nearest = sizes.min { abs($0.1 - box.size.x) < abs($1.1 - box.size.x) }!
        // The box of a flat screen is much deeper than the screen.
        return Match("tv-\(nearest.0)", size: [box.size.x, box.size.y, 0.05])
    }

    // MARK: Which way it faces

    /// Turns a box so that its back is at the wall it stands against. RoomPlan doesn't say where the
    /// front is, and a wardrobe with its doors to the wall would be worse than useless.
    private static func facingRoom(_ scanned: Box, in room: Room, on floor: Floor) -> Box {
        let sides = floor.rooms.filter { $0.id == room.id }.flatMap { floor.sides(of: $0, .finished) }.filter
        {
            side in side.edges.contains { floor.wall($0.wall)?.kind == .solid }
        }
        let back = back(scanned.category, scanned.size)
        guard back != .none else {
            return scanned.size.x < scanned.size.z * 0.95 && scanned.category == "table"
                || scanned.size.x > scanned.size.z * 1.05 && scanned.category == "piano"
                ? scanned.turned : scanned
        }
        /// How far the back is from a wall that runs along it, and that wall.
        func gap(_ box: Box) -> (distance: Double, side: RoomSide?) {
            let front = box.along.perpendicular
            let middle = box.center - front * (box.size.z / 2)
            var best: (distance: Double, side: RoomSide?) = (0.6, nil)
            for side in sides where side.inward.dot(front) > 0.9 {
                let along = side.direction.dot(middle - side.start)
                let distance = abs(side.inward.dot(middle - side.start))
                if along > -0.2, along < side.length + 0.2, distance < best.distance {
                    best = (distance, side)
                }
            }
            return best
        }
        var options: [(box: Box, cost: Double, gap: Double, side: RoomSide?)] = []
        var box = scanned
        for turn in 0..<4 {
            let (distance, side) = gap(box)
            var cost = distance + [0, 0.25, 0.1, 0.25][turn]
            switch back {
            case .headboard: if box.size.z < box.size.x * 0.95 { cost += 2 }
            case .wall: if box.size.x < box.size.z * 0.8 { cost += 0.2 }
            case .none: break
            }
            options.append((box, cost, distance, side))
            box = box.turned
        }
        let best = options.min { $0.cost < $1.cost }!
        box = best.box
        // Things that stand against a wall do so exactly.
        if let side = best.side, best.gap < 0.12, side.inward.dot(box.along.perpendicular) > 0.995 {
            let depth = side.inward.dot(box.center - side.start)
            box.along = -side.inward.perpendicular
            box.center += side.inward * (box.size.z / 2 - depth)
        }
        return box
    }
}
