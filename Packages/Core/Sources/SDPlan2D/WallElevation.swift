import Foundation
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
                    let swing = opening.swing ?? FloorPlan.guessedSwing(of: opening, in: wall, floor)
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

        for opening in openings { draw(opening) }
        drawDimensions(openings)
    }

    private mutating func draw(_ placed: Placed) {
        let opening = placed.opening
        let low = max(opening.sill, bottom)
        let high = min(opening.sill + opening.height, room.ceilingHeight)
        guard high > low else { return }
        let box = Self.box(placed.x, low...high)
        drawing.add(.openings, .polygon(box, fill: .opening, stroke: .init(.line, 1.5)))
        let width = placed.x.upperBound - placed.x.lowerBound
        switch opening.kind {
        case .window:
            let frame = 0.06
            if width > 3 * frame, high - low > 3 * frame {
                let x = (placed.x.lowerBound + frame)...(placed.x.upperBound - frame)
                drawing.add(
                    .openings,
                    .polygon(
                        Self.box(x, (low + frame)...(high - frame)), fill: nil, stroke: .init(.faint, 1)))
            }
        case .door:
            if let handleOnRight = placed.handleOnRight, high > 1.1 {
                let x = handleOnRight ? placed.x.upperBound - 0.08 : placed.x.lowerBound + 0.08
                drawing.add(.openings, .dot([x, -1.05], radius: 2.5, .line))
            }
        case .passage: break
        }
        // Its own height, and for windows how far it is above the floor.
        let middle = (placed.x.lowerBound + placed.x.upperBound) / 2
        label(high - low, at: [middle, -(low + high) / 2], space: high - low, isVertical: true)
        if opening.sill > bottom {
            drawing.add(.dimensions, .line([middle, -bottom], [middle, -low], .init(.faint, 1)))
            label(low - bottom, at: [middle, -(low + bottom) / 2], space: low - bottom, isVertical: true)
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
            rows = 20 + max(chain(stops, row: row), 10) + 14
        }
        let isMeasured = floor.measurement(ofSide: side) != nil && !options.finished
        let row = -bottom + points(rows)
        line([0, row], [length, row], tick: [0, 4], isMeasured ? .measured : .estimate)
        label(length, at: [length / 2, row], space: length, isMeasured: isMeasured, isBold: true)

        let x = -points(24)
        let isHeightMeasured = room.ceilingProvenance == .measured
        line([x, -bottom], [x, -top], tick: [4, 0], isHeightMeasured ? .measured : .estimate)
        label(
            top - bottom, at: [x, -(top + bottom) / 2], space: top - bottom, isVertical: true,
            isMeasured: isHeightMeasured, isBold: true)
    }

    /// Returns how far its text reaches below it, in points.
    private mutating func chain(_ stops: [Double], row: Double) -> Double {
        var (depth, lastTurned) = (0.0, -Double.infinity)
        line([stops[0], row], [stops[stops.count - 1], row], tick: [0, 4], .estimate)
        for stop in stops.dropFirst().dropLast() { tick(at: [stop, row], [0, 4], .estimate) }
        for (from, to) in zip(stops, stops.dropFirst()) {
            let text = options.units.length(to - from)
            let at: PlanPoint = [(from + to) / 2, row]
            let space = (to - from) * options.scale
            if FloorPlan.width(of: text, size: 11) + 6 <= space {
                label(to - from, at: at, space: to - from)
            } else if (at.x - lastTurned) * options.scale >= 12 {
                // Too narrow: turned, and below the line.
                lastTurned = at.x
                depth = max(depth, FloorPlan.width(of: text, size: 10) + 6)
                drawing.add(
                    .dimensions,
                    .text(
                        .init(
                            text, at: at,
                            offset: [0, FloorPlan.width(of: text, size: 10) / 2 + 6], size: 10,
                            angle: -.pi / 2, ink: .estimate)))
            }
        }
        return depth
    }

    private mutating func line(_ a: PlanPoint, _ b: PlanPoint, tick length: PlanPoint, _ ink: Drawing.Ink) {
        drawing.add(.dimensions, .line(a, b, .init(ink, 1)))
        tick(at: a, length, ink)
        tick(at: b, length, ink)
    }

    private mutating func tick(at point: PlanPoint, _ length: PlanPoint, _ ink: Drawing.Ink) {
        let half = length / options.scale
        drawing.add(.dimensions, .line(point - half, point + half, .init(ink, 1)))
    }

    /// - Parameter space: metres the text can use. It is left out when it needs more.
    private mutating func label(
        _ value: Double, at point: PlanPoint, space: Double, isVertical: Bool = false,
        isMeasured: Bool = false, isBold: Bool = false
    ) {
        let text = options.units.length(value)
        guard FloorPlan.width(of: text, size: 11) + 6 <= space * options.scale else { return }
        drawing.add(
            .dimensions,
            .text(
                .init(
                    text, at: point, size: 11, angle: isVertical ? -.pi / 2 : 0,
                    ink: isMeasured ? .measured : .estimate, isBold: isBold, hasBackground: true)))
    }
}
