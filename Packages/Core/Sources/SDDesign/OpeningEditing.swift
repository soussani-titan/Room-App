import Foundation
import SDCore

extension Opening {
    /// Common sizes for a new opening.
    public static func standard(_ kind: Kind) -> Opening {
        switch kind {
        case .door: Opening(kind: .door, center: 0, width: 0.9, height: 2.1)
        case .window: Opening(kind: .window, center: 0, width: 1.2, height: 1.3, sill: 0.9)
        case .passage: Opening(kind: .passage, center: 0, width: 1, height: 2.1)
        }
    }

    public static let narrowest = 0.2
    public static let lowest = 0.2
}

extension Floor {
    public func wall(containing opening: Opening.ID) -> Wall? {
        walls.first { $0.openings.contains { $0.id == opening } }
    }

    public func opening(_ id: Opening.ID) -> Opening? {
        wall(containing: id)?.openings.first { $0.id == id }
    }

    /// Puts an opening into a wall as close to `center` as there is room.
    /// It gets narrower if it has to. Returns its id, or nil when the wall is full.
    public mutating func add(_ kind: Opening.Kind, to id: Wall.ID, at center: Double) -> Opening.ID? {
        guard let index = walls.firstIndex(where: { $0.id == id }), walls[index].kind == .solid else {
            return nil
        }
        var opening = Opening.standard(kind)
        opening.height = min(opening.height, walls[index].height)
        opening.sill = min(opening.sill, walls[index].height - opening.height)
        let gaps = gaps(in: walls[index], without: opening.id)
        guard let widest = gaps.map({ $0.upperBound - $0.lowerBound }).max(), widest >= 0.4 else {
            return nil
        }
        opening.width = min(opening.width, widest)
        guard let place = Self.place(opening.width, at: center, in: gaps) else { return nil }
        opening.center = place
        walls[index].openings.append(opening)
        return opening.id
    }

    /// Slides an opening along its wall, past others if there is room behind them.
    @discardableResult
    public mutating func moveOpening(_ id: Opening.ID, to center: Double) -> Bool {
        updateOpening(id) { $0.center = center }
    }

    /// Changes an opening, then fits it into its wall. Returns false when it doesn't fit.
    @discardableResult
    public mutating func updateOpening(_ id: Opening.ID, _ body: (inout Opening) -> Void) -> Bool {
        guard let index = walls.firstIndex(where: { $0.openings.contains { $0.id == id } }),
            let position = walls[index].openings.firstIndex(where: { $0.id == id })
        else { return false }
        let wall = walls[index]
        var opening = wall.openings[position]
        body(&opening)
        opening.height = min(opening.height, wall.height - opening.sill)
        guard opening.center.isFinite, opening.width >= Opening.narrowest, opening.height >= Opening.lowest,
            opening.sill >= 0,
            let place = Self.place(opening.width, at: opening.center, in: gaps(in: wall, without: id))
        else { return false }
        opening.center = place
        if opening.kind != .door { opening.swing = nil }
        if opening.kind != wall.openings[position].kind { opening.style = nil }
        walls[index].openings[position] = opening
        return true
    }

    /// Openings that usually look the same: all windows, all doors inside the home, or all that lead outside.
    public func openings(like id: Opening.ID) -> [Opening.ID] {
        func isInside(_ wall: Wall) -> Bool {
            Wall.Side.allCases.allSatisfy { side in
                rooms.contains { $0.boundary.contains(.init(wall: wall.id, side: side)) }
            }
        }
        guard let wall = wall(containing: id), let kind = opening(id)?.kind else { return [] }
        return walls.filter { kind == .window || isInside($0) == isInside(wall) }.flatMap(\.openings)
            .filter { $0.kind == kind }.map(\.id)
    }

    /// Changes what an opening looks like, and on request all others like it. Those keep what depends
    /// on their place and size: the way a door opens and the parts of a window.
    public mutating func setStyle(_ style: Opening.Style, of id: Opening.ID, andOthers: Bool = false) {
        let chosen = andOthers ? Set(openings(like: id)) : [id]
        for wall in walls.indices {
            for index in walls[wall].openings.indices where chosen.contains(walls[wall].openings[index].id) {
                let opening = walls[wall].openings[index]
                var new = style
                if opening.id != id {
                    new.motion = opening.shownStyle.motion
                    new.sashes = opening.shownStyle.sashes
                }
                walls[wall].openings[index].style = new == opening.standardStyle ? nil : new
            }
        }
    }

    public mutating func removeOpening(_ id: Opening.ID) {
        for index in walls.indices { walls[index].openings.removeAll { $0.id == id } }
    }

    /// Free stretches of a wall.
    private func gaps(in wall: Wall, without id: Opening.ID) -> [ClosedRange<Double>] {
        let free = WallFootprint.all(in: self)[wall.id]?.freeRange(of: wall) ?? 0...wall.length
        var gaps: [ClosedRange<Double>] = []
        var from = free.lowerBound
        for opening in wall.openings.filter({ $0.id != id }).sorted(by: { $0.center < $1.center }) {
            if opening.range.lowerBound > from { gaps.append(from...opening.range.lowerBound) }
            from = max(from, opening.range.upperBound)
        }
        if free.upperBound > from { gaps.append(from...free.upperBound) }
        return gaps
    }

    /// The possible centre nearest to the wanted one.
    private static func place(_ width: Double, at center: Double, in gaps: [ClosedRange<Double>]) -> Double? {
        gaps.filter { $0.upperBound - $0.lowerBound >= width - 1e-6 }.map { gap in
            min(
                max(center, gap.lowerBound + width / 2),
                max(gap.upperBound - width / 2, gap.lowerBound + width / 2))
        }.min { abs($0 - center) < abs($1 - center) }
    }
}
