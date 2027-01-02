import Foundation
import SDCatalog
import SDCore

/// Finds places for stairs that work on both floors.
public struct StairPlanner: Sendable {
    private let building: Building
    private let room: Room
    private let lower: Surveyor
    private let upper: Surveyor
    private let outline: [PlanPoint]
    /// From floor to floor.
    public let rise: Double

    private static let step = 0.1

    /// - Parameter item: stairs that are there already and will be replaced.
    /// - Returns: nil when there is no floor above.
    public init?(
        _ building: Building, _ items: [PlacedItem], in room: Room.ID, replacing item: PlacedItem.ID? = nil
    ) {
        guard let floor = building.floors.first(where: { $0.rooms.contains { $0.id == room } }),
            let room = floor.rooms.first(where: { $0.id == room }),
            let above = building.floor(above: floor.id),
            let rise = building.rise(
                from: room, on: floor.id,
                at: PlanGeometry.labelPoint(in: floor.outline(of: room, .finished))), rise > 1
        else { return nil }
        let items = items.filter { $0.id != item }
        let wells = StairWell.all(in: building, items)
        self.building = building
        self.room = room
        self.rise = rise
        lower = Surveyor(floor, items, wells: wells)
        upper = Surveyor(above, items, wells: wells)
        outline = floor.outline(of: room, .finished)
    }

    /// The most comfortable stairs that have a place here, or the smallest ones without one.
    public func best() -> PlacedItem? {
        let risers = Stairs.usualRisers(rise)
        for width in [0.9, 0.8] {
            for count in [risers, risers - 1] where Stairs.possibleRisers(rise).contains(count) {
                for form in Stairs.Form.allCases {
                    for lower in Self.turns(form, count) {
                        let stairs = Stairs(form, width: width, rise: rise, risers: count, lower: lower)
                        if let place = place(for: stairs) { return place }
                    }
                }
            }
        }
        return nil
    }

    /// Where the landing may be, the middle first.
    private static func turns(_ form: Stairs.Form, _ risers: Int) -> [Int?] {
        guard form == .quarter else { return [nil] }
        let middle = (risers - 1) / 2
        let possible: ClosedRange<Int> = 2...max(risers - 4, 2)
        return possible.sorted { (a: Int, b: Int) -> Bool in
            let (aOff, bOff) = (abs(a - middle), abs(b - middle))
            return aOff == bOff ? a < b : aOff < bOff
        }
    }

    /// In the middle of the room, for whoever wants to move them by hand.
    public func anywhere(_ stairs: Stairs) -> PlacedItem {
        item(
            stairs, at: PlanGeometry.labelPoint(in: outline),
            angle: lower.around.faces(of: room.id).first?.angle ?? 0, isMirrored: false)
    }

    /// Other stairs that start in the same place, facing the same way.
    public func change(_ item: PlacedItem, to stairs: Stairs) -> PlacedItem {
        var changed = item
        changed.joinery = .stairs(stairs)
        changed.size = stairs.size
        if let old = item.stairs {
            changed.position += item.place(old.flights[0].start) - changed.place(stairs.flights[0].start)
        }
        return changed
    }

    /// Whether they work where they are, on both floors.
    public func fits(_ item: PlacedItem) -> Bool {
        item.stairs.map { trouble(item, $0) != nil } ?? false
    }

    private func item(_ stairs: Stairs, at position: PlanPoint, angle: Double, isMirrored: Bool) -> PlacedItem
    {
        PlacedItem(
            catalogID: Catalog.stairs, floor: lower.floor.id, position: position, angle: angle,
            size: stairs.size, isMirrored: isMirrored, joinery: .stairs(stairs))
    }

    /// The best place for these stairs. Nil when they fit nowhere.
    public func place(for stairs: Stairs) -> PlacedItem? {
        let size = stairs.size
        var found: [(item: PlacedItem, cost: Double)] = []
        for face in lower.around.faces(of: room.id) {
            let length = face.range.upperBound - face.range.lowerBound
            // With their left side against the wall, or with their back.
            for (isSideways, isMirrored) in [(true, false), (true, true), (false, false), (false, true)] {
                if !isSideways, stairs.form == .straight { continue }
                let (wide, deep) = isSideways ? (size.z, size.x) : (size.x, size.z)
                guard length > wide - 1e-6 else { continue }
                let angle = face.angle + (isSideways ? (isMirrored ? -.pi / 2 : .pi / 2) : 0)
                let last = length - wide
                for start in Array(stride(from: 0, through: last, by: Self.step)) + [last] {
                    let place = face.range.lowerBound + start + wide / 2
                    let item = item(
                        stairs, at: face.point(at: place) + face.normal * (deep / 2), angle: angle,
                        isMirrored: isMirrored)
                    guard let trouble = trouble(item, stairs) else { continue }
                    // In a corner they are least in the way.
                    found.append((item, trouble + 0.3 * min(start, last - start)))
                }
            }
        }
        return found.min { $0.cost < $1.cost }?.item
    }

    /// Nil where they can't be.
    private func trouble(_ item: PlacedItem, _ stairs: Stairs) -> Double? {
        let body = Surveyor.Body(item: item, solids: item.solids, room: room.id)
        let corners = body.solids.flatMap { solid in
            solid.polygon.map { $0 + (item.position - $0) * 0.01 }
        }
        guard corners.allSatisfy({ PlanGeometry.contains(outline, $0) }),
            let well = StairWell(item, in: building), isFree(body, on: lower)
        else { return nil }
        let opening = Surveyor.opening(of: well, upper.around)
        guard opening.room != nil, DesignChecker.depthInWalls(opening, upper) == nil,
            isFree(opening, on: upper)
        else { return nil }
        // Room to get on and off.
        let start = item.place(stairs.flights[0].start)
        let side = item.along * (stairs.width * 0.4)
        let entry =
            [start - side, start, start + side].map { point in
                // From just inside, because a wall may touch them.
                lower.reach(from: point - item.front * 0.03, along: item.front) { $0.isLight }.distance
            }.min() ?? 0
        let exit = StairCheck.space(above: well, upper)?.distance ?? 0
        guard entry > 0.8, exit > 0.8 else { return nil }
        return max(1.2 - entry, 0) + max(1.2 - exit, 0) + windows(behind: item)
    }

    /// Nothing else is there, and no door leads into it.
    private func isFree(_ body: Surveyor.Body, on survey: Surveyor) -> Bool {
        let passages = survey.around.passages
        return !survey.bodies.contains { DesignChecker.overlap(body, $0) > DesignChecker.tolerance }
            && !passages.contains { passage in
                body.solids.contains {
                    Solid.overlap($0.polygon, passage.footprint) > DesignChecker.tolerance
                }
            }
    }

    /// Windows they stand in front of.
    private func windows(behind item: PlacedItem) -> Double {
        lower.around.faces(of: room.id).flatMap { face in
            face.holes.filter { $0.opening.kind == .window }.map {
                face.point(at: $0.center) + face.normal * 0.1
            }
        }.reduce(0) { $0 + (item.contains($1) ? 1 : 0) }
    }
}
