import Foundation
import SDCatalog
import SDCore

/// One side of a room, seen from inside it, with sizes.
///
/// x runs from the left corner to the right one and y down the page, with the floor at zero.
/// So a point 2 m up has y = -2.
public struct WallElevation: Sendable {
    public struct Options: Sendable, Equatable {
        /// Points per metre.
        public var scale: Double
        public var units: UnitSystem
        /// Measures from the surfaces as they will be, with plaster, tiles and screed on.
        public var finished: Bool
        /// What hangs below the ceiling of the room.
        public var lowered: LoweredShape?
        /// Sockets, switches and pipes. Those on this wall are drawn.
        public var connections: [PlacedItem] = []
        /// Written above them.
        public var numbers: [PlacedItem.ID: Int] = [:]

        public init(scale: Double, units: UnitSystem = .metric, finished: Bool = false) {
            self.scale = scale
            self.units = units
            self.finished = finished
        }
    }

    /// Points around the wall that sizes need: top-left and bottom-right.
    public static let margins: (PlanPoint, PlanPoint) = ([44, 16], [16, 92])

    private let room: Room
    private let side: RoomSide
    private let floor: Floor
    private let options: Options
    private var drawing = Drawing()
    /// Heights of the surfaces that count: of the floor and of the ceiling.
    private let bottom: Double
    private let top: Double

    /// Nil when the wall isn't part of a room.
    public static func drawing(of edge: Room.Edge, in floor: Floor, _ options: Options) -> Drawing? {
        guard var elevation = WallElevation(edge, floor, options) else { return nil }
        elevation.draw()
        return elevation.drawing
    }

    /// Width and height in metres, without the margins.
    public static func size(of edge: Room.Edge, in floor: Floor) -> PlanPoint? {
        WallElevation(edge, floor, .init(scale: 1)).map { [$0.side.length, $0.room.ceilingHeight] }
    }

    private init?(_ edge: Room.Edge, _ floor: Floor, _ options: Options) {
        guard let side = floor.side(edge.wall, edge.side, options.finished ? .finished : .raw),
            let room = floor.rooms.first(where: { $0.id == side.room })
        else { return nil }
        self.side = side
        self.room = room
        self.floor = floor
        self.options = options
        bottom = options.finished ? room.floorBuildUp : 0
        top = room.ceilingHeight - (options.finished ? room.ceilingBuildUp : 0)
    }

    private var sizing: Drawing.Sizing { .init(scale: options.scale, units: options.units) }

    private func points(_ value: Double) -> Double { value / options.scale }

    private static func box(_ x: ClosedRange<Double>, _ heights: ClosedRange<Double>) -> [PlanPoint] {
        [
            [x.lowerBound, -heights.upperBound], [x.upperBound, -heights.upperBound],
            [x.upperBound, -heights.lowerBound], [x.lowerBound, -heights.lowerBound],
        ]
    }

    private struct Placed {
        let opening: Opening
        let x: ClosedRange<Double>
        /// The handle is on the right, seen from this room. Nil for anything but doors.
        var handleOnRight: Bool?
    }

    private mutating func draw() {
        let length = side.length
        var openings: [Placed] = []
        var faces: [(x: ClosedRange<Double>, height: Double, isOpen: Bool)] = []
        for edge in side.edges {
            guard let wall = floor.wall(edge.wall) else { continue }
            func place(_ distance: Double) -> Double {
                let point = wall.start + wall.direction * distance
                return min(max(side.direction.dot(point - side.start), 0), length)
            }
            // The outermost walls reach into the corners, whatever their own lines do.
            var (from, to) = (place(0), place(wall.length))
            if from > to { swap(&from, &to) }
            if edge == side.edges.first { from = 0 }
            if edge == side.edges.last { to = length }
            guard to > from else { continue }
            let face = (
                x: from...to, height: min(wall.height, room.ceilingHeight), isOpen: wall.kind == .open
            )
            if let last = faces.last, last.isOpen == face.isOpen, abs(last.height - face.height) < 1e-6,
                last.x.upperBound >= from - 1e-6
            {
                faces[faces.count - 1].x = last.x.lowerBound...max(to, last.x.upperBound)
            } else {
                faces.append(face)
            }
            for opening in wall.openings {
                let (a, b) = (place(opening.range.lowerBound), place(opening.range.upperBound))
                guard abs(b - a) > PlanGeometry.tolerance else { continue }
                var placed = Placed(opening: opening, x: min(a, b)...max(a, b))
                if opening.kind == .door {
                    let swing = floor.swing(of: opening, in: wall)
                    placed.handleOnRight = swing.hingeAtStart == (a < b)
                }
                openings.append(placed)
            }
        }
        openings.sort { $0.x.lowerBound < $1.x.lowerBound }
        for face in faces {
            drawing.add(
                .rooms,
                .polygon(
                    Self.box(face.x, 0...face.height), fill: face.isOpen ? .opening : .room(room.type),
                    stroke: face.isOpen ? .init(.faint, 1, dash: [5, 4]) : nil))
        }

        if options.finished {
            for band in [0...bottom, top...room.ceilingHeight] where band.upperBound > band.lowerBound {
                drawing.add(.finishes, .polygon(Self.box(0...length, band), fill: .finish, stroke: nil))
            }
        }
        drawing.add(
            .walls,
            .polygon(Self.box(0...length, 0...room.ceilingHeight), fill: nil, stroke: .init(.wall, 2)))
        drawing.add(
            .walls, .line([-points(10), -bottom], [length + points(10), -bottom], .init(.wall, 3)))

        drawLowered()
        for opening in openings { draw(opening) }
        drawConnections()
        drawDimensions(openings)
    }

    /// The lowered part of the ceiling, as far as it is in front of this wall.
    private mutating func drawLowered() {
        guard let shape = options.lowered, shape.room == room.id else { return }
        let (low, high) = (room.floorBuildUp + shape.low, room.floorBuildUp + shape.high)
        // Just in front of the wall it is cut through. What is further into the room is only an outline.
        let (near, far) = (spans(of: shape, away: 0.02), spans(of: shape, away: nil))
        for span in far {
            drawing.add(
                .ceilings,
                .polygon(Self.box(span, low...high), fill: nil, stroke: .init(.line, 1, dash: [6, 4])))
        }
        for span in near {
            drawing.add(
                .ceilings, .polygon(Self.box(span, low...high), fill: .finish, stroke: .init(.line, 1)))
        }
    }

    /// Which parts of the wall have something lower in front of them.
    /// - Parameter away: at this distance from the wall. Nil takes the middle part of a room as a whole.
    private func spans(of shape: LoweredShape, away: Double?) -> [ClosedRange<Double>] {
        guard let away else {
            guard shape.form == .panel else { return [] }
            let places = shape.inner.map { side.direction.dot($0 - side.start) }
            let (from, to) = (max(places.min() ?? 0, 0), min(places.max() ?? 0, side.length))
            return from < to ? [from...to] : []
        }
        let step = 0.01
        var spans: [ClosedRange<Double>] = []
        for index in 0..<max(Int(side.length / step), 0) {
            let x = (Double(index) + 0.5) * step
            guard shape.isLow(at: side.start + side.direction * x + side.inward * away) else { continue }
            let (from, to) = (x - step / 2, min(x + step / 2, side.length))
            if let last = spans.last, last.upperBound > from - step / 2 {
                spans[spans.count - 1] = last.lowerBound...to
            } else {
                spans.append(from...to)
            }
        }
        return spans
    }

    private mutating func draw(_ placed: Placed) {
        let opening = placed.opening
        let low = max(opening.sill, bottom)
        let high = min(opening.sill + opening.height, room.ceilingHeight)
        guard high > low else { return }
        let box = Self.box(placed.x, low...high)
        drawing.add(.openings, .polygon(box, fill: .opening, stroke: .init(.line, 1.5)))
        let details = OpeningSymbol.front(
            opening, placed.x, low...high, handleOnRight: placed.handleOnRight ?? true)
        for shape in details { drawing.add(.openings, shape) }
        // Its own height, and for windows how far it is above the floor.
        let middle = (placed.x.lowerBound + placed.x.upperBound) / 2
        let style = opening.shownStyle
        let hasPost =
            opening.kind == .window && style.sashes == 2 || opening.kind == .door && style.motion == .double
        // Next to the line in the middle, and the handles on both sides of it.
        let quarter = hasPost ? (placed.x.upperBound - placed.x.lowerBound) / 4 : 0
        drawing.addLength(
            high - low, at: [middle - quarter, -(low + high) / 2], space: high - low, isVertical: true, sizing
        )
        if opening.sill > bottom {
            drawing.add(.dimensions, .line([middle, -bottom], [middle, -low], .init(.faint, 1)))
            drawing.addLength(
                low - bottom, at: [middle, -(low + bottom) / 2], space: low - bottom, isVertical: true, sizing
            )
        }
    }

    /// In their real size, with how high their middle is above the finished floor.
    private mutating func drawConnections() {
        let finished = floor.side(side.edges[0].wall, side.edges[0].side, .finished) ?? side
        // The ceiling of the finished room is where the schedule counts from, and so is its floor.
        let own = options.connections.on(finished)
        var taken = own.map { item in
            let middle = side.direction.dot(item.position - side.start)
            let center: PlanPoint = [middle, -room.floorBuildUp - item.middleHeight]
            let half = PlanPoint(x: item.size.x, y: item.size.y) / 2
            return (min: center - half, max: center + half)
        }
        /// Writes beside a point, where there is space.
        func write(
            _ text: String, _ size: Double, _ ink: Drawing.Ink, isBold: Bool, _ center: PlanPoint,
            _ half: PlanPoint, _ ways: [PlanPoint]
        ) {
            let box = PlanPoint(x: FloorPlan.width(of: text, size: size), y: size) / 2 / options.scale
            let gap = points(2)
            for way in ways {
                let place = center + way * (half + box + [gap, gap])
                let (low, high) = (place - box, place + box)
                guard
                    !taken.contains(where: {
                        low.x < $0.max.x && high.x > $0.min.x && low.y < $0.max.y && high.y > $0.min.y
                    })
                else { continue }
                taken.append((low, high))
                drawing.add(.connections, .text(.init(text, at: place, size: size, ink: ink, isBold: isBold)))
                return
            }
        }
        var last: (place: Double, height: Double)?
        for item in own {
            guard let kind = item.connection else { continue }
            let ink = Drawing.Ink.connection(kind.trade)
            let middle = side.direction.dot(item.position - side.start)
            let height = room.floorBuildUp + item.middleHeight
            let (x, y) = (
                middle - item.size.x / 2...middle + item.size.x / 2,
                height - item.size.y / 2...height + item.size.y / 2
            )
            drawing.add(.connections, .polygon(Self.box(x, y), fill: .opening, stroke: .init(ink, 1.2)))
            let gangs = item.catalogItem?.gangs ?? 1
            for gang in 0..<gangs {
                let center = x.lowerBound + (Double(gang) + 0.5) * item.size.x / Double(gangs)
                drawing.add(.connections, .dot([center, -height], radius: 1.4, ink))
            }
            let center: PlanPoint = [middle, -height]
            let half = PlanPoint(x: item.size.x, y: item.size.y) / 2
            if let number = options.numbers[item.id] {
                write(
                    "\(number)", 9, ink, isBold: true, center, half, [[0, -1], [-1, 0], [1, 0], [0, 1]])
            }
            // Once for those next to each other.
            defer { last = (middle, item.middleHeight) }
            if let last, abs(last.height - item.middleHeight) < 0.005, middle - last.place < points(34) {
                continue
            }
            write(
                options.units.smallLength(item.middleHeight), 8, ink, isBold: false, center, half,
                [[0, 1], [1, 0], [-1, 0]])
        }
    }

    private mutating func drawDimensions(_ openings: [Placed]) {
        let length = side.length
        var rows = 24.0
        // From corner to corner past every opening.
        if !openings.isEmpty {
            let row = -bottom + points(20)
            var stops = [0.0]
            for opening in openings {
                for stop in [opening.x.lowerBound, opening.x.upperBound] where stop - stops.last! > 0.005 {
                    stops.append(stop)
                }
            }
            if length - stops.last! > 0.005 { stops.append(length) } else { stops[stops.count - 1] = length }
            rows = 20 + max(drawing.addChain(stops, row: row, sizing), 10) + 14
        }
        let isMeasured = floor.measurement(ofSide: side) != nil && !options.finished
        let row = -bottom + points(rows)
        drawing.addLine([0, row], [length, row], tick: [0, 4], isMeasured ? .measured : .estimate, sizing)
        drawing.addLength(
            length, at: [length / 2, row], space: length, isMeasured: isMeasured, isBold: true, sizing)

        let x = -points(24)
        let isHeightMeasured = room.ceilingProvenance == .measured
        drawing.addLine(
            [x, -bottom], [x, -top], tick: [4, 0], isHeightMeasured ? .measured : .estimate, sizing)
        drawing.addLength(
            top - bottom, at: [x, -(top + bottom) / 2], space: top - bottom, isVertical: true,
            isMeasured: isHeightMeasured, isBold: true, sizing)
    }
}

extension [PlacedItem] {
    /// The sockets, switches and pipes on one side of a room, from left to right.
    /// - Parameter side: of the finished room.
    public func on(_ side: RoomSide) -> [PlacedItem] {
        filter { item in
            guard item.isConnection, item.mount == .wall, !item.isHidden,
                item.front.dot(side.inward) > 0.99
            else { return false }
            let back = item.position - item.front * (item.size.z / 2) - side.start
            return abs(side.inward.dot(back)) < 0.05 && side.direction.dot(back) > 0
                && side.direction.dot(back) < side.length
        }.sorted {
            (side.direction.dot($0.position), $0.elevation) < (side.direction.dot($1.position), $1.elevation)
        }
    }
}
