import Foundation
import SDCore
import SDPlan2D

extension PlanEditor {
    /// What is selected, being dragged or measured, drawn on top of the plan.
    public func marks(in floor: Floor, units: UnitSystem) -> Drawing {
        var drawing = Drawing()
        let accent = Drawing.Stroke(.selection, 2.5)
        switch selection {
        case .room(let id):
            guard let room = floor.rooms.first(where: { $0.id == id }) else { break }
            drawing.add(.marks, .polygon(floor.outline(of: room), fill: nil, stroke: accent))
        case .wall(let id):
            guard let wall = floor.wall(id) else { break }
            if let footprint = WallFootprint.all(in: floor)[id] {
                drawing.add(
                    .marks,
                    .polygon(
                        [
                            footprint.start.negative, footprint.start.node, footprint.start.positive,
                            footprint.end.positive, footprint.end.node, footprint.end.negative,
                        ], fill: .selection, stroke: accent))
            } else {
                drawing.add(.marks, .line(wall.start, wall.end, accent))
            }
            for end in [wall.start, wall.end] {
                drawing.add(.marks, .dot(end, radius: 8, .opening))
                drawing.add(.marks, .dot(end, radius: 6, .selection))
            }
            if let distance = dragDistance {
                drawing.add(
                    .marks,
                    .text(
                        .init(
                            units.smallLength(abs(distance)), at: (wall.start + wall.end) / 2,
                            offset: [0, -34],
                            size: 15, ink: .selection, isBold: true, hasBackground: true)))
            }
        case .opening(let id):
            guard let wall = floor.wall(containing: id), let opening = floor.opening(id) else { break }
            let corners = [
                (opening.range.lowerBound, Wall.Side.positive), (opening.range.upperBound, .positive),
                (opening.range.upperBound, .negative), (opening.range.lowerBound, .negative),
            ].map { wall.start + wall.direction * $0 + wall.faceShift($1) }
            drawing.add(.marks, .polygon(corners, fill: .selection, stroke: accent))
            if preview != nil {
                addGaps(beside: opening, in: wall, floor, units, to: &drawing)
            }
        case nil: break
        }
        if let ruler { draw(ruler, units, in: &drawing) }
        draw(sketch, units, in: &drawing)
        return drawing
    }

    /// Distances from a dragged opening to both ends of its wall.
    private func addGaps(
        beside opening: Opening, in wall: Wall, _ floor: Floor, _ units: UnitSystem, to drawing: inout Drawing
    ) {
        let free = WallFootprint.all(in: floor)[wall.id]?.freeRange(of: wall) ?? 0...wall.length
        for (from, to) in [
            (free.lowerBound, opening.range.lowerBound), (opening.range.upperBound, free.upperBound),
        ] where to - from > 0.01 {
            let text = units.length(to - from)
            drawing.add(
                .marks,
                .text(
                    .init(
                        text, at: wall.start + wall.direction * ((from + to) / 2), size: 13, ink: .selection,
                        isBold: true, hasBackground: true)))
        }
    }

    private func draw(_ sketch: Sketch, _ units: UnitSystem, in drawing: inout Drawing) {
        let corners = sketch.corners
        let line = Drawing.Stroke(.selection, 2)
        let isShape = sketch.isClosed || preview == nil && corners.count == 4 && isDraggingRectangle
        if isShape {
            drawing.add(.marks, .polygon(corners, fill: .selection, stroke: line))
        } else {
            for (a, b) in zip(corners, corners.dropFirst()) { drawing.add(.marks, .line(a, b, line)) }
        }
        for index in corners.indices.dropLast(isShape ? 0 : 1) {
            let (a, b) = (corners[index], corners[(index + 1) % corners.count])
            guard (b - a).length > 0.01 else { continue }
            drawing.add(
                .marks,
                .text(
                    .init(
                        units.length((b - a).length), at: (a + b) / 2, size: 13, ink: .selection,
                        isBold: true, hasBackground: true)))
        }
        for (index, corner) in corners.enumerated() {
            // The first one is larger: tapping it closes the room.
            let isGoal = index == 0 && corners.count > 2 && !isShape
            if isGoal { drawing.add(.marks, .dot(corner, radius: 12, .selection)) }
            drawing.add(.marks, .dot(corner, radius: isGoal ? 9 : 6, isGoal ? .opening : .selection))
        }
    }

    private func draw(_ ruler: Ruler, _ units: UnitSystem, in drawing: inout Drawing) {
        if let end = ruler.end, let length = ruler.length {
            drawing.add(.marks, .line(ruler.start, end, .init(.selection, 2)))
            drawing.add(.marks, .dot(end, radius: 6, .selection))
            drawing.add(
                .marks,
                .text(
                    .init(
                        units.length(length), at: (ruler.start + end) / 2, size: 15, ink: .selection,
                        isBold: true, hasBackground: true)))
        }
        drawing.add(.marks, .dot(ruler.start, radius: 6, .selection))
    }
}

extension Floor {
    /// A name for one side of a room, as seen on the plan.
    public enum SidePosition: Sendable { case top, right, bottom, left }

    public static func position(of side: RoomSide) -> SidePosition {
        if abs(side.inward.y) >= abs(side.inward.x) { return side.inward.y > 0 ? .top : .bottom }
        return side.inward.x > 0 ? .left : .right
    }

    /// Distance from an opening to the nearer corner of its wall, and how to set it.
    public func cornerDistance(of id: Opening.ID) -> (distance: Double, isFromStart: Bool)? {
        guard let wall = wall(containing: id), let opening = opening(id) else { return nil }
        let free = WallFootprint.all(in: self)[wall.id]?.freeRange(of: wall) ?? 0...wall.length
        let before = opening.range.lowerBound - free.lowerBound
        let after = free.upperBound - opening.range.upperBound
        return before <= after ? (max(before, 0), true) : (max(after, 0), false)
    }

    @discardableResult
    public mutating func setCornerDistance(of id: Opening.ID, _ distance: Double, fromStart: Bool) -> Bool {
        guard let wall = wall(containing: id), let opening = opening(id) else { return false }
        let free = WallFootprint.all(in: self)[wall.id]?.freeRange(of: wall) ?? 0...wall.length
        let center =
            fromStart
            ? free.lowerBound + distance + opening.width / 2 : free.upperBound - distance - opening.width / 2
        var copy = self
        // The opening must end up exactly there, not at the nearest free place.
        guard copy.moveOpening(id, to: center), let now = copy.opening(id)?.center,
            abs(now - center) < 1e-6
        else { return false }
        self = copy
        return true
    }
}
