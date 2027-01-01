import Foundation
import SDCore

/// Draws a floor as a dimensioned plan.
public struct FloorPlan: Sendable {
    public struct Options: Sendable, Equatable {
        /// Points per metre. Decides which labels have room.
        public var scale: Double
        public var units = UnitSystem.metric
        /// Shows sizes after plaster, tiles and screed are on.
        public var finished = false
        public var showsDimensions = true
        /// The floor below, drawn faintly to line this one up with.
        public var underlay: Floor?

        public init(
            scale: Double, units: UnitSystem = .metric, finished: Bool = false, showsDimensions: Bool = true
        ) {
            self.scale = scale
            self.units = units
            self.finished = finished
            self.showsDimensions = showsDimensions
        }
    }

    public static func drawing(of floor: Floor, _ options: Options) -> Drawing {
        var plan = FloorPlan(floor: floor, options: options)
        if let below = options.underlay { plan.drawUnderlay(below) }
        plan.drawRooms()
        plan.drawWalls()
        for room in floor.rooms { plan.label(room) }
        if options.showsDimensions { plan.drawDimensions() }
        return plan.drawing
    }

    private let floor: Floor
    private let options: Options
    private var drawing = Drawing()
    /// Where text already is, in metres.
    private var taken: [(min: PlanPoint, max: PlanPoint)] = []

    private init(floor: Floor, options: Options) {
        self.floor = floor
        self.options = options
    }

    private static let dimensionSize = 11.0
    private static let nameSize = 13.0
    /// Plans show a home cut through at about this height.
    private static let cutHeight = 1.3

    /// Rough width of a line of text, in points. The fonts differ per output, so leave some air.
    static func width(of text: String, size: Double) -> Double { Double(text.count) * size * 0.58 }

    private mutating func drawUnderlay(_ floor: Floor) {
        for (id, footprint) in WallFootprint.all(in: floor) {
            guard let wall = floor.wall(id) else { continue }
            for piece in Self.solidPieces(of: wall, footprint) {
                drawing.add(.rooms, .polygon(piece, fill: .underlay, stroke: nil))
            }
        }
    }

    private mutating func drawRooms() {
        for room in floor.rooms {
            drawing.add(
                .rooms,
                .polygon(floor.outline(of: room, .centerline), fill: .room(room.type), stroke: nil))
        }
        for wall in floor.walls where wall.kind == .open {
            drawing.add(.rooms, .line(wall.start, wall.end, .init(.faint, 1, dash: [5, 4])))
        }
    }

    private mutating func drawWalls() {
        let raw = WallFootprint.all(in: floor)
        let finished = WallFootprint.all(in: floor, finished: true)
        for wall in floor.walls where wall.buildUp.values.contains(where: { $0 > 0 }) {
            guard let outer = finished[wall.id] else { continue }
            for piece in Self.solidPieces(of: wall, outer) {
                drawing.add(.finishes, .polygon(piece, fill: .finish, stroke: nil))
            }
        }
        for wall in floor.walls {
            guard let footprint = raw[wall.id] else { continue }
            for piece in Self.solidPieces(of: wall, footprint) {
                // Railings and other low walls are outlines: the cut is above them.
                let isLow = wall.height < Self.cutHeight
                drawing.add(
                    .walls,
                    .polygon(
                        piece, fill: isLow ? .opening : .wall,
                        stroke: .init(isLow ? .line : .wall, isLow ? 1 : 0.5)))
            }
            for opening in wall.openings { draw(opening, in: wall) }
        }
    }

    /// A wall's outline without its openings.
    static func solidPieces(of wall: Wall, _ footprint: WallFootprint) -> [[PlanPoint]] {
        let free = footprint.freeRange(of: wall)
        func corner(_ distance: Double, _ side: Wall.Side) -> PlanPoint {
            // On the outline itself, so finished layers keep their thickness.
            let point = side == .positive ? footprint.start.positive : footprint.start.negative
            return point + wall.direction * (distance - wall.direction.dot(point - wall.start))
        }
        var pieces: [[PlanPoint]] = []
        var start = [footprint.start.negative, footprint.start.node, footprint.start.positive]
        for opening in wall.openings.sorted(by: { $0.center < $1.center }) {
            let from = max(opening.range.lowerBound, free.lowerBound)
            let to = min(opening.range.upperBound, free.upperBound)
            guard to - from > PlanGeometry.tolerance else { continue }
            pieces.append(start + [corner(from, .positive), corner(from, .negative)])
            start = [corner(to, .negative), corner(to, .positive)]
        }
        pieces.append(start + [footprint.end.positive, footprint.end.node, footprint.end.negative])
        return pieces
    }

    private mutating func draw(_ opening: Opening, in wall: Wall) {
        let from = wall.start + wall.direction * opening.range.lowerBound
        let to = wall.start + wall.direction * opening.range.upperBound
        let (positive, negative) = (wall.faceShift(.positive), wall.faceShift(.negative))
        drawing.add(
            .openings,
            .polygon(
                [from + positive, to + positive, to + negative, from + negative], fill: .opening, stroke: nil)
        )
        let line = Drawing.Stroke(.line, 1)
        for end in [from, to] { drawing.add(.openings, .line(end + positive, end + negative, line)) }
        switch opening.kind {
        case .window:
            for shift in [positive, (positive + negative) / 2, negative] {
                drawing.add(.openings, .line(from + shift, to + shift, line))
            }
        case .passage:
            for shift in [positive, negative] {
                drawing.add(.openings, .line(from + shift, to + shift, .init(.faint, 1, dash: [4, 3])))
            }
        case .door:
            let swing = opening.swing ?? Self.guessedSwing(of: opening, in: wall, floor)
            let face = swing.opensTo == .positive ? positive : negative
            let hinge = (swing.hingeAtStart ? from : to) + face
            let latch = (swing.hingeAtStart ? to : from) + face
            let open = hinge + wall.normal(swing.opensTo) * opening.width
            drawing.add(.openings, .line(hinge, open, .init(.line, 2)))
            func angle(_ point: PlanPoint) -> Double { atan2(point.y - hinge.y, point.x - hinge.x) }
            let start = angle(latch)
            let turn = (angle(open) - start).remainder(dividingBy: 2 * .pi)
            drawing.add(
                .openings,
                .arc(center: hinge, radius: opening.width, from: start, to: start + turn, .init(.faint, 1)))
        }
    }

    /// Doors usually open into the room, away from the hallway, against the nearer side wall.
    public static func guessedSwing(of opening: Opening, in wall: Wall, _ floor: Floor) -> Opening.Swing {
        func room(_ side: Wall.Side) -> Room? {
            floor.rooms.first { $0.boundary.contains(.init(wall: wall.id, side: side)) }
        }
        let side: Wall.Side =
            switch (room(.positive), room(.negative)) {
            case (let a?, let b?):
                (a.type == .hallway) != (b.type == .hallway) && a.type == .hallway ? .negative : .positive
            case (nil, _?): .negative
            default: .positive
            }
        return .init(hingeAtStart: opening.center <= wall.length / 2, opensTo: side)
    }

    // MARK: Labels

    private mutating func label(_ room: Room) {
        let surface: SurfaceState = options.finished ? .finished : .raw
        let outline = floor.outline(of: room, surface)
        guard outline.count > 2 else { return }
        let center = PlanGeometry.labelPoint(in: outline)
        let space = PlanGeometry.width(of: outline, through: center) * options.scale
        let area = options.units.area(abs(PlanGeometry.signedArea(outline)))
        let nameFits = Self.width(of: room.name, size: Self.nameSize) < space
        let areaFits = Self.width(of: area, size: Self.dimensionSize) < space
        if nameFits {
            drawing.add(
                .labels,
                .text(
                    .init(
                        room.name, at: center, offset: [0, areaFits ? -8 : 0],
                        size: Self.nameSize,
                        ink: .label, isBold: true)))
            take(center, [0, areaFits ? -8 : 0], room.name, Self.nameSize)
        }
        if areaFits {
            drawing.add(
                .labels,
                .text(
                    .init(
                        area, at: center, offset: [0, nameFits ? 8 : 0],
                        size: Self.dimensionSize, ink: .secondary)))
            take(center, [0, nameFits ? 8 : 0], area, Self.dimensionSize)
        }
    }

    private mutating func take(_ point: PlanPoint, _ offset: PlanPoint, _ text: String, _ size: Double) {
        let half = PlanPoint(x: Self.width(of: text, size: size) / 2, y: size / 2) / options.scale
        let middle = point + offset / options.scale
        taken.append((middle - half, middle + half))
    }

    // MARK: Dimensions

    private mutating func drawDimensions() {
        let surface: SurfaceState = options.finished ? .finished : .raw
        let sides = floor.rooms.flatMap { dimensionedSides(of: $0, surface) }
        // What someone measured always shows. The rest takes the space that is left.
        for side in sides.filter(isMeasured) + sides.filter({ !isMeasured($0) }) { dimension(side) }
    }

    /// True when a strip along `a`-`b` would cover text. `half` is half its width, in points.
    private func hitsText(_ a: PlanPoint, _ b: PlanPoint, half: Double) -> Bool {
        let margin = PlanPoint(repeating: half / options.scale)
        let (low, high) = (pointwiseMin(a, b) - margin, pointwiseMax(a, b) + margin)
        return taken.contains {
            $0.min.x < high.x && $0.max.x > low.x && $0.min.y < high.y && $0.max.y > low.y
        }
    }

    /// The sides worth a label. Of two opposite sides that read the same, one is enough.
    private func dimensionedSides(of room: Room, _ surface: SurfaceState) -> [RoomSide] {
        // An open boundary has no surface to measure.
        let sides = floor.sides(of: room, surface).filter { side in
            side.edges.contains { floor.wall($0.wall)?.kind == .solid }
        }
        var chosen: [RoomSide] = []
        // Measured sides first, so their labels are the ones that stay.
        for side in sides.filter(isMeasured) + sides.filter({ !isMeasured($0) }) {
            let isRepeat = chosen.contains {
                $0.direction.dot(side.direction) < -0.999
                    && options.units.shortLength($0.length) == options.units.shortLength(side.length)
                    && abs($0.direction.dot($0.end - side.start)) < 0.05
            }
            if !isRepeat || isMeasured(side) { chosen.append(side) }
        }
        return chosen
    }

    private func isMeasured(_ side: RoomSide) -> Bool {
        !options.finished && floor.measurement(ofSide: side) != nil
    }

    private mutating func dimension(_ side: RoomSide) {
        let isMeasured = isMeasured(side)
        let text = (isMeasured ? "✓ " : "") + options.units.shortLength(side.length)
        let length = side.length * options.scale
        guard Self.width(of: text, size: Self.dimensionSize) + 6 < length else { return }
        let ink: Drawing.Ink = isMeasured ? .measured : .estimate
        let gap = 13 / options.scale
        let corner = side.start
        let start = corner + side.inward * gap
        let end = corner + side.direction * side.length + side.inward * gap
        let half = (Self.width(of: text, size: Self.dimensionSize) / 2 + 3) / options.scale
        // The middle is best. Next to a room's name, another place on the line may be free.
        let places = [0.5, 0.3, 0.7, 0.2, 0.8].map { start + (end - start) * $0 }.filter {
            let room = min(($0 - start).length, (end - $0).length)
            return room >= half && !hitsText($0 - side.direction * half, $0 + side.direction * half, half: 6)
        }
        guard let middle = places.first ?? (isMeasured ? (start + end) / 2 : nil) else { return }
        let lineIsClear = !hitsText(start, end, half: 1)
        taken.append(
            (
                pointwiseMin(middle - side.direction * half, middle + side.direction * half)
                    - PlanPoint(repeating: 6 / options.scale),
                pointwiseMax(middle - side.direction * half, middle + side.direction * half)
                    + PlanPoint(repeating: 6 / options.scale)
            ))
        if length > 2 * half * options.scale + 16, isMeasured || lineIsClear {
            let stroke = Drawing.Stroke(ink, 0.75)
            drawing.add(.dimensions, .line(start, middle - side.direction * half, stroke))
            drawing.add(.dimensions, .line(middle + side.direction * half, end, stroke))
            for point in [start, end] {
                let tick = side.inward * (4 / options.scale)
                drawing.add(.dimensions, .line(point - tick, point + tick, stroke))
            }
        }
        // Readable from below or from the right.
        var angle = atan2(side.direction.y, side.direction.x)
        if angle > .pi / 2 - 1e-6 { angle -= .pi } else if angle <= -.pi / 2 - 1e-6 { angle += .pi }
        drawing.add(
            .dimensions,
            .text(
                .init(
                    text, at: middle, size: Self.dimensionSize, angle: angle, ink: ink,
                    isBold: isMeasured)))
    }
}

extension PlanGeometry {
    /// A point well inside a polygon, as far from the edges as possible.
    public static func labelPoint(in polygon: [PlanPoint]) -> PlanPoint {
        guard let bounds = bounds(polygon) else { return .zero }
        func clearance(_ point: PlanPoint) -> Double {
            guard contains(polygon, point) else { return -1 }
            return polygon.indices.map {
                distance(from: point, toSegment: polygon[$0], polygon[($0 + 1) % polygon.count])
            }.min() ?? 0
        }
        var best = (bounds.min + bounds.max) / 2
        var clear = clearance(best)
        var step = (bounds.max - bounds.min) / 2
        // A grid first, then closer and closer around the best point.
        for round in 0..<5 {
            let center = best
            for x in -4...4 {
                for y in -4...4 {
                    let point = center + step * [Double(x) / 4, Double(y) / 4]
                    let distance = clearance(point)
                    if distance > clear + 1e-6 { (best, clear) = (point, distance) }
                }
            }
            step *= round == 0 ? 0.3 : 0.4
        }
        return best
    }

    /// How wide a polygon is along x at a point inside it.
    static func width(of polygon: [PlanPoint], through point: PlanPoint) -> Double {
        var (left, right) = (-Double.infinity, Double.infinity)
        for index in polygon.indices {
            let (a, b) = (polygon[index], polygon[(index + 1) % polygon.count])
            guard (a.y > point.y) != (b.y > point.y) else { continue }
            let x = a.x + (point.y - a.y) / (b.y - a.y) * (b.x - a.x) - point.x
            if x < 0 { left = max(left, x) } else { right = min(right, x) }
        }
        return left.isFinite && right.isFinite ? right - left : 0
    }
}
