import Foundation
import SDCore

/// Builds doors, windows and the frames around passages.
public enum OpeningMesher {
    public struct Part: Sendable, Equatable {
        public let finish: Finish
        public let mesh: MeshData
        /// Belongs to a door leaf, which is out of the way while someone walks through.
        public let isLeaf: Bool
    }

    static let glass = ScenePart.Role.glass.finish

    /// The opening as it is in its wall. The first part is what it is known by: the leaf or the glass.
    static func parts(
        _ opening: Opening, in wall: Wall, of floor: Floor, outside: Wall.Side?
    ) -> [Part] {
        let swing = floor.swing(of: opening, in: wall)
        // Towards whoever opens it: the side a door opens to, and the inside of a window.
        let front = opening.kind == .window ? (outside ?? .negative).opposite : swing.opensTo
        func buildUp(_ side: Wall.Side) -> Double {
            floor.rooms.first { $0.boundary.contains(.init(wall: wall.id, side: side)) }?.floorBuildUp ?? 0
        }
        let shape = OpeningShape(
            opening: opening, back: -wall.faceOffset(front.opposite, finished: true),
            front: wall.faceOffset(front, finished: true),
            ground: max(max(buildUp(.positive), buildUp(.negative)) - opening.sill, 0),
            hingeOnLeft: swing.hingeAtStart == (front == .positive), isOutside: outside != nil)
        let middle = wall.start + wall.direction * opening.center
        let along = wall.direction * front.sign
        return shape.parts(
            at: [middle.x, floor.elevation + opening.sill, middle.y], turned: atan2(-along.y, along.x))
    }

    /// The opening on its own, around the middle of its lower edge, for a picture.
    public static func sample(_ opening: Opening, hingeOnLeft: Bool) -> [Part] {
        OpeningShape(
            opening: opening, back: -0.06, front: 0.06, ground: 0, hingeOnLeft: hingeOnLeft, isOutside: false
        ).parts(at: .zero, turned: 0)
    }
}

/// Works in metres around the middle of the opening's lower edge: x to the right for someone in front,
/// y up, z towards the front.
private struct OpeningShape {
    let opening: Opening
    /// The faces of the wall.
    let back: Double
    let front: Double
    /// The finished floor, above the lower edge.
    let ground: Double
    let hingeOnLeft: Bool
    let isOutside: Bool

    private var fixed = Shaper()
    private var leaf = Shaper()

    private var style: Opening.Style { opening.shownStyle }
    private var half: Double { opening.width / 2 }
    private var top: Double { opening.height }
    /// Thickness of the boards along the sides of a doorway.
    private var lining: Double { style.casing == nil ? 0.004 : 0.03 }

    init(
        opening: Opening, back: Double, front: Double, ground: Double, hingeOnLeft: Bool, isOutside: Bool
    ) {
        self.opening = opening
        self.back = back
        self.front = front
        self.ground = ground
        self.hingeOnLeft = hingeOnLeft
        self.isOutside = isOutside
    }

    func parts(at origin: SIMD3<Double>, turned: Double) -> [OpeningMesher.Part] {
        var shape = self
        shape.fixed.at(origin, turned: turned) { fixed in
            shape.leaf.at(origin, turned: turned) { leaf in
                switch opening.kind {
                case .door:
                    casing(&fixed)
                    door(&leaf, &fixed)
                case .window: window(&fixed)
                case .passage: casing(&fixed)
                }
            }
        }
        func finish(_ slot: Slot) -> Finish {
            switch slot {
            case .glass: OpeningMesher.glass
            case .handles: style.handles
            case .frame: style.casing ?? style.color
            case .top: style.sill ?? style.color
            case .accent: Self.darker(style.color)
            default: style.color
            }
        }
        func parts(_ shaper: Shaper, isLeaf: Bool) -> [OpeningMesher.Part] {
            shaper.meshes.map { .init(finish: finish($0.slot), mesh: $0.mesh, isLeaf: isLeaf) }
        }
        let all = parts(shape.leaf, isLeaf: true) + parts(shape.fixed, isLeaf: false)
        guard opening.kind == .window, let pane = all.firstIndex(where: { $0.finish.material == .glass })
        else { return all }
        return [all[pane]] + all[..<pane] + all[(pane + 1)...]
    }

    private static func darker(_ finish: Finish) -> Finish {
        var finish = finish
        finish.tint.red *= 0.45
        finish.tint.green *= 0.45
        finish.tint.blue *= 0.45
        return finish
    }

    // MARK: Frames

    private func casing(_ shaper: inout Shaper) {
        guard style.casing != nil, top - ground > 0.3, opening.width > 0.3 else { return }
        let deep = back - 0.001...front + 0.001
        for side in [-1.0, 1] {
            let (a, b) = (side * half, side * (half - lining))
            shaper.box(.frame, min(a, b)...max(a, b), ground...top, deep)
        }
        shaper.box(.frame, -half...half, top - lining...top, deep)
        let hasRail = opening.kind == .door && style.motion == .sliding
        for face in [back - 0.014...back + 0.002, front - 0.002...front + 0.014] {
            // A sliding door covers the frame on its side.
            if hasRail, face.upperBound > front { continue }
            let (inner, outer) = (half - 0.008, half + 0.062)
            for side in [-1.0, 1] {
                let (a, b) = (side * inner, side * outer)
                shaper.box(.frame, min(a, b)...max(a, b), ground...top + 0.062, face)
            }
            shaper.box(.frame, -inner...inner, top - 0.008...top + 0.062, face)
        }
    }

    // MARK: Doors

    private func door(_ shaper: inout Shaper, _ fixed: inout Shaper) {
        let low = ground + 0.006
        let inner = half - lining - 0.003
        let high = top - lining - 0.003
        guard inner > 0.1, high - low > 0.3 else { return }
        switch style.motion {
        case .hinged:
            let z = front - 0.042...front - 0.002
            panel(&shaper, -inner...inner, low...high, z)
            handle(&shaper, x: hingeOnLeft ? inner - 0.055 : -inner + 0.055, towards: hingeOnLeft ? -1 : 1, z)
        case .double:
            let z = front - 0.042...front - 0.002
            panel(&shaper, -inner ... -0.0015, low...high, z)
            panel(&shaper, 0.0015...inner, low...high, z)
            handle(&shaper, x: 0.055, towards: 1, z)
            handle(&shaper, x: -0.055, towards: -1, z)
        case .sliding:
            let z = front + 0.02...front + 0.058
            panel(&shaper, -half - 0.04...half + 0.04, low...top + 0.02, z)
            let grip = hingeOnLeft ? half - 0.03 : -half + 0.03
            shaper.rod(
                .handles, [grip, ground + 0.85, z.upperBound + 0.03],
                [grip, ground + 1.2, z.upperBound + 0.03], radius: 0.01)
            for y in [0.88, 1.17] {
                shaper.rod(
                    .handles, [grip, ground + y, z.upperBound - 0.002],
                    [grip, ground + y, z.upperBound + 0.03], radius: 0.006)
            }
            // It slides to the side a hinged one would open to.
            let (from, to) = hingeOnLeft ? (-half * 3 - 0.06, half + 0.06) : (-half - 0.06, half * 3 + 0.06)
            fixed.box(.handles, from...to, top + 0.045...top + 0.08, front...front + 0.05)
        }
    }

    /// A leaf, in one of the usual designs.
    private func panel(_ shaper: inout Shaper, _ x: Span, _ y: Span, _ z: Span) {
        let (width, height) = (x.upperBound - x.lowerBound, y.upperBound - y.lowerBound)
        let (mid, edge) = ((z.lowerBound + z.upperBound) / 2, min(0.11, width * 0.2))
        switch style.leaf {
        case .flat: shaper.box(.body, x, y, z)
        case .grooved:
            shaper.box(.accent, x, y, z.lowerBound + 0.003...z.upperBound - 0.003)
            let boards = max(Int((height / 0.42).rounded()), 1)
            let pitch = height / Double(boards)
            for board in 0..<boards {
                let low = y.lowerBound + Double(board) * pitch
                shaper.box(.body, x, low + (board == 0 ? 0 : 0.005)...low + pitch, z, round: 0.001)
            }
        case .panels, .glassAbove:
            let rail = min(y.lowerBound + 0.95, y.lowerBound + height * 0.5)
            border(&shaper, .body, x, y, z, side: edge, bottom: edge * 1.7, top: edge)
            let inside = x.lowerBound + edge...x.upperBound - edge
            shaper.box(.body, inside, rail - edge / 2...rail + edge / 2, z)
            let fields = [y.lowerBound + edge * 1.7...rail - edge / 2, rail + edge / 2...y.upperBound - edge]
            for (index, field) in fields.enumerated() {
                if index == 1, style.leaf == .glassAbove {
                    shaper.box(.glass, inside, field, mid - 0.003...mid + 0.003, round: 0)
                    continue
                }
                shaper.box(.body, inside, field, mid - 0.008...mid + 0.008, round: 0)
                let inset = 0.035
                guard width - 2 * edge > 3 * inset, field.upperBound - field.lowerBound > 3 * inset else {
                    continue
                }
                shaper.box(
                    .body, inside.lowerBound + inset...inside.upperBound - inset,
                    field.lowerBound + inset...field.upperBound - inset, mid - 0.014...mid + 0.014)
            }
        case .glass:
            border(&shaper, .body, x, y, z, side: edge * 0.8, bottom: edge, top: edge * 0.8)
            shaper.box(
                .glass, x.lowerBound + edge * 0.8...x.upperBound - edge * 0.8,
                y.lowerBound + edge...y.upperBound - edge * 0.8, mid - 0.003...mid + 0.003, round: 0)
        case .grid:
            let bar = 0.032
            border(&shaper, .body, x, y, z, side: bar, bottom: bar, top: bar)
            let (inX, inY) = (
                x.lowerBound + bar...x.upperBound - bar, y.lowerBound + bar...y.upperBound - bar
            )
            shaper.box(.glass, inX, inY, mid - 0.003...mid + 0.003, round: 0)
            bars(&shaper, inX, inY, mid - 0.012...mid + 0.012, columns: width > 0.55 ? 2 : 1, rows: 4)
        }
    }

    private typealias Span = ClosedRange<Double>

    private func border(
        _ shaper: inout Shaper, _ slot: Slot, _ x: Span, _ y: Span, _ z: Span, side: Double, bottom: Double,
        top: Double
    ) {
        shaper.box(slot, x.lowerBound...x.lowerBound + side, y, z)
        shaper.box(slot, x.upperBound - side...x.upperBound, y, z)
        let inside = x.lowerBound + side...x.upperBound - side
        shaper.box(slot, inside, y.lowerBound...y.lowerBound + bottom, z)
        shaper.box(slot, inside, y.upperBound - top...y.upperBound, z)
    }

    /// Thin bars that divide a pane.
    private func bars(_ shaper: inout Shaper, _ x: Span, _ y: Span, _ z: Span, columns: Int, rows: Int) {
        let (width, height) = (x.upperBound - x.lowerBound, y.upperBound - y.lowerBound)
        for column in 1..<max(columns, 1) {
            let middle = x.lowerBound + width * Double(column) / Double(columns)
            shaper.box(.body, middle - 0.011...middle + 0.011, y, z, round: 0.001)
        }
        for row in 1..<max(rows, 1) {
            let middle = y.lowerBound + height * Double(row) / Double(rows)
            shaper.box(.body, x, middle - 0.011...middle + 0.011, z, round: 0.001)
        }
    }

    /// A lever on both sides of a leaf.
    private func handle(_ shaper: inout Shaper, x: Double, towards way: Double, _ z: Span) {
        let y = ground + 1.05
        guard y < top - 0.1 else { return }
        for (face, out) in [(z.lowerBound, -1.0), (z.upperBound, 1.0)] {
            let plate = [face - out * 0.001, face + out * 0.008]
            shaper.box(
                .handles, x - 0.025...x + 0.025, y - 0.025...y + 0.025, plate.min()!...plate.max()!)
            shaper.rod(.handles, [x, y, face], [x, y, face + out * 0.05], radius: 0.009)
            shaper.rod(
                .handles, [x - way * 0.008, y, face + out * 0.048], [x + way * 0.12, y, face + out * 0.048],
                radius: 0.009)
        }
    }

    // MARK: Windows

    private func window(_ shaper: inout Shaper) {
        let (deep, rim) = (0.07, 0.045)
        guard opening.width > 0.25, top > 0.25 else {
            shaper.box(.glass, -half...half, 0...top, -0.01...0.01, round: 0)
            return
        }
        // Near the outside, which leaves a deep board inside.
        let outer = isOutside && front - back > 0.16 ? back + 0.05 : (front + back - deep) / 2
        let z = outer...outer + deep
        border(&shaper, .body, -half...half, 0...top, z, side: rim, bottom: rim, top: rim)
        let sashes = max(style.sashes, 1)
        let wide = (opening.width - 2 * rim) / Double(sashes)
        for index in 0..<sashes {
            let left = -half + rim + Double(index) * wide
            sash(&shaper, left...left + wide, rim...top - rim, z, hingeOnLeft: index * 2 < sashes)
        }
        guard isOutside else { return }
        if opening.sill > 0.1, style.sill != nil, front - z.upperBound > 0.02 {
            shaper.box(.top, -half...half, 0...0.022, z.upperBound...front)
            shaper.box(.top, -half - 0.03...half + 0.03, 0...0.022, front...front + 0.03)
        }
        shaper.box(.handles, -half...half, 0...0.004, back - 0.03...z.lowerBound, round: 0.001)
    }

    private func sash(_ shaper: inout Shaper, _ x: Span, _ y: Span, _ z: Span, hingeOnLeft: Bool) {
        let own = x.lowerBound + 0.002...x.upperBound - 0.002
        let side = min(0.055, (own.upperBound - own.lowerBound) * 0.2)
        let deep = z.lowerBound + 0.012...z.upperBound + 0.01
        border(&shaper, .body, own, y, deep, side: side, bottom: side, top: side)
        let pane = own.lowerBound + side...own.upperBound - side
        let glass = y.lowerBound + side...y.upperBound - side
        let mid = (z.lowerBound + z.upperBound) / 2
        shaper.box(.glass, pane, glass, mid - 0.008...mid + 0.008, round: 0)
        let count = style.bars.count(
            width: pane.upperBound - pane.lowerBound, height: glass.upperBound - glass.lowerBound)
        bars(&shaper, pane, glass, mid - 0.015...mid + 0.015, columns: count.columns, rows: count.rows)
        let x = hingeOnLeft ? own.upperBound - side / 2 : own.lowerBound + side / 2
        let y = (y.lowerBound + y.upperBound) / 2
        shaper.box(
            .handles, x - 0.012...x + 0.012, y - 0.035...y + 0.035, deep.upperBound...deep.upperBound + 0.008)
        shaper.rod(
            .handles, [x, y, deep.upperBound], [x, y, deep.upperBound + 0.035], radius: 0.007, segments: 8)
        shaper.rod(
            .handles, [x, y + 0.008, deep.upperBound + 0.033], [x, y - 0.1, deep.upperBound + 0.033],
            radius: 0.007, segments: 8)
    }
}
