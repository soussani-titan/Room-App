import Foundation
import SDCore

/// The picture of a covering that repeats in both directions. Computed, so it fits any size and colour.
public struct CoveringTexture: Sendable {
    /// Metres that one repeat covers.
    public let size: PlanPoint
    public let picture: Picture

    /// - Parameter detail: pixels along the longer side. Nil for as many as its finest lines need.
    /// - Returns: nil for what is a single colour.
    public init?(_ covering: Covering, detail: Int? = nil) {
        guard let pattern = Pattern(covering) else { return nil }
        let detail = detail ?? (covering.pieces == nil ? 512 : 1024)
        let size = pattern.size
        func pixels(_ length: Double) -> Int {
            // Powers of two, so smaller versions for the distance divide evenly.
            let wanted = Double(detail) * length / max(size.x, size.y)
            return min(max(1 << Int(log2(max(wanted, 1)).rounded()), 32), detail)
        }
        let (width, height) = (pixels(size.x), pixels(size.y))
        let pixel = max(size.x / Double(width), size.y / Double(height))
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let color = pattern.color(
                    [
                        (Double(x) + 0.5) / Double(width) * size.x,
                        (Double(y) + 0.5) / Double(height) * size.y,
                    ], pixel)
                let index = (y * width + x) * 4
                for channel in 0..<3 { bytes[index + channel] = UInt8(min(max(color[channel], 0), 1) * 255) }
            }
        }
        self.size = size
        picture = Picture(width: width, height: height, pixels: bytes)
    }

    /// Size of one repeat. Nil for what is a single colour.
    public static func size(of covering: Covering) -> PlanPoint? { Pattern(covering)?.size }
}

extension Covering {
    public var surface: Surface {
        switch gloss {
        case .matte: Surface(roughness: 0.9)
        case .satin: Surface(roughness: 0.45)
        case .gloss: Surface(roughness: 0.15)
        }
    }
}

private struct Pattern {
    typealias Color = SIMD3<Double>

    let covering: Covering
    let size: PlanPoint
    /// Pieces along and across one repeat. For herringbone, lengths of a piece in widths.
    private let counts: (Int, Int)
    private let base: Color
    private let accent: Color

    init?(_ covering: Covering) {
        self.covering = covering
        func color(_ tint: Tint) -> Color { [tint.red, tint.green, tint.blue] }
        base = color(covering.tint)
        accent = covering.accent.map(color) ?? base * 0.55
        switch covering.kind {
        case .paint: return nil
        case .wallpaper:
            guard covering.motif != nil else { return nil }
            let step = max(covering.motifSize ?? 0.1, 0.01)
            counts = (1, 1)
            size = [step, step]
        case .concrete:
            counts = (1, 1)
            size = [2.4, 2.4]
        case .carpet:
            counts = (1, 1)
            size = [0.5, 0.5]
        case .tiles, .wood, .slats:
            guard let pieces = covering.pieces, pieces.length > 0.004, pieces.width > 0.004 else {
                return nil
            }
            if pieces.layout == .herringbone {
                let ratio = min(max(Int((pieces.length / pieces.width).rounded()), 1), 24)
                counts = (ratio, ratio)
                size = PlanPoint(repeating: 2 * Double(ratio) * pieces.width)
                return
            }
            // Enough pieces that nobody sees the same one twice at a glance.
            let area = covering.kind == .tiles ? 1.2 : 2.4
            let along = max(Int((area / pieces.length).rounded()), 2)
            var across = max(Int((area / pieces.width).rounded()), 2)
            switch pieces.layout {
            case .half: across += across % 2
            case .third: across += (3 - across % 3) % 3
            default: break
            }
            counts = (along, across)
            size = [Double(along) * pieces.length, Double(across) * pieces.width]
        }
    }

    /// - Parameter pixel: how large the dots are. Finer things are blurred to that.
    func color(_ point: PlanPoint, _ pixel: Double) -> Color {
        switch covering.kind {
        case .paint: base
        case .wallpaper: wallpaper(point)
        case .concrete: concrete(point / size.x, cells: 6)
        case .carpet: carpet(point)
        case .tiles, .wood, .slats: pieces(point, pixel)
        }
    }

    // MARK: Pieces

    private struct Piece {
        /// The same for every copy of this piece.
        let seed: Int
        /// From its corner, along and across.
        let place: PlanPoint
        let size: PlanPoint
        /// To the nearest edge.
        var edge: Double { min(min(place.x, size.x - place.x), min(place.y, size.y - place.y)) }
    }

    private func piece(at point: PlanPoint, _ pieces: Covering.Pieces) -> Piece {
        let (length, width) = (pieces.length, pieces.width)
        if pieces.layout == .herringbone { return herringbone(at: point, width) }
        let row = min(Int(point.y / width), counts.1 - 1)
        let shift: Double =
            switch pieces.layout {
            case .half: Double(row % 2) * 0.5
            case .third: Double(row % 3) / 3
            // Ends of boards side by side stay apart.
            case .staggered: (Double(row) * 0.382).truncatingRemainder(dividingBy: 1)
            default: 0
            }
        var x = point.x - shift * length
        if x < 0 { x += size.x }
        let column = min(Int(x / length), counts.0 - 1)
        return Piece(
            seed: Noise.hash(column, row),
            place: [x - Double(column) * length, point.y - Double(row) * width],
            size: [length, width])
    }

    /// Lying and standing pieces that step down together. Lengths are whole multiples of the width.
    private func herringbone(at point: PlanPoint, _ width: Double) -> Piece {
        let ratio = counts.0
        let period = 2 * ratio
        let (x, y) = (point.x / width, point.y / width)
        let (column, row) = (Int(x) % period, Int(y) % period)
        let step = (column - row + period) % period
        let length = Double(ratio) * width
        if step < ratio {
            return Piece(
                seed: Noise.hash(row, 1),
                place: [(Double(step) + x - x.rounded(.down)) * width, (y - y.rounded(.down)) * width],
                size: [length, width])
        }
        // In a standing piece, `down` counts from its upper end.
        let down = period - 1 - step
        return Piece(
            seed: Noise.hash(column, 2),
            place: [(Double(down) + y - y.rounded(.down)) * width, (x - x.rounded(.down)) * width],
            size: [length, width])
    }

    private func pieces(_ point: PlanPoint, _ pixel: Double) -> Color {
        guard let pieces = covering.pieces else { return base }
        let piece = piece(at: point, pieces)
        let joint = min(max((pieces.joint / 2 - piece.edge) / pixel + 0.5, 0), 1)
        let filling = joint > 0 ? accent * (1 + 0.05 * (Noise.value(point * 400, seed: 3) - 0.5)) : .zero
        return joint >= 1 ? filling : filling * joint + surface(of: piece) * (1 - joint)
    }

    private func surface(of piece: Piece) -> Color {
        switch covering.kind {
        case .slats:
            // Rounded a little, so they stand out from the gaps.
            let across = piece.place.y / piece.size.y * 2 - 1
            return wood(piece) * (1.04 - 0.16 * across * across)
        case .wood: return wood(piece)
        default: return tile(piece)
        }
    }

    // MARK: Looks

    private func shade(_ seed: Int, _ amount: Double) -> Double {
        1 + amount * (Noise.unit(seed, 11) * 2 - 1)
    }

    private func wood(_ piece: Piece) -> Color {
        let (s, t) = (piece.place.x + Noise.unit(piece.seed, 5) * 50, piece.place.y)
        let bend = Noise.sum([s * 0.9, t * 7], seed: piece.seed) * 2.2
        let rings = sin((t * 55 + bend * 5) * 2) * 0.5 + 0.5
        let fibres = Noise.sum([s * 9, t * 260], seed: piece.seed + 1)
        let pores = Noise.value([s * 45, t * 900], seed: piece.seed + 2)
        let light = shade(piece.seed, 0.09) * (1 + 0.1 * (rings - 0.5) + 0.16 * (fibres - 0.5))
        let warm = Noise.unit(piece.seed, 7) * 0.03
        return base * light * Color(1 + warm, 1, 1 - warm) * (pores > 0.86 ? 0.9 : 1)
    }

    private func tile(_ piece: Piece) -> Color {
        let place = piece.place + PlanPoint(Noise.unit(piece.seed, 5), Noise.unit(piece.seed, 6)) * 20
        switch covering.grain ?? .plain {
        case .plain:
            return base * shade(piece.seed, 0.018) * (1 + 0.012 * (Noise.sum(place * 20, seed: 4) - 0.5))
        case .wood: return wood(piece)
        case .concrete:
            return base * shade(piece.seed, 0.03) * (1 + 0.16 * (Noise.sum(place * 3, seed: 8) - 0.5))
        case .brick:
            let rough = Noise.sum(place * 90, seed: 9)
            // Only darker, so that white bricks stay white.
            let light = 1 - 0.24 * Noise.unit(piece.seed, 11) - 0.22 * max(rough - 0.35, 0)
            return base * light * (1 + Color(0.02, 0, -0.02) * (Noise.unit(piece.seed, 8) * 2 - 1))
        case .marble:
            let clouds = Noise.sum(place * 3, seed: 14)
            let dark =
                vein(place, 1.3, width: 0.004, seed: 15) * 0.4 + vein(place, 3.4, width: 0.0015, seed: 16)
                * 0.22
            return base * (1 - 0.07 * clouds) * (1 - dark)
        case .terrazzo: return chips(place)
        }
    }

    /// A line where a smooth field crosses its middle, equally wide everywhere.
    private func vein(_ place: PlanPoint, _ density: Double, width: Double, seed: Int) -> Double {
        func field(_ p: PlanPoint) -> Double {
            let bend = PlanPoint(Noise.sum(p * 3, seed: seed + 20), Noise.sum(p * 3, seed: seed + 21)) * 0.35
            // Stretched, so veins run mostly one way.
            return Noise.sum(
                PlanPoint(p.x + p.y * 0.6, (p.y - p.x * 0.6) * 0.45) * density + bend, seed: seed) - 0.5
        }
        let step = 0.002
        let here = field(place)
        let slope =
            PlanPoint(field(place + [step, 0]) - here, field(place + [0, step]) - here).length / step
        let strength = min(slope / (density * 0.5), 1) * Noise.sum(place * 2, seed: seed + 22)
        return max(0, 1 - abs(here) / max(slope, 0.01) / width) * strength
    }

    /// Small stones in three shades, one in each square of a grid that is out of place.
    private func chips(_ place: PlanPoint) -> Color {
        let grid = place / 0.011
        let (column, row) = (Int(grid.x.rounded(.down)), Int(grid.y.rounded(.down)))
        for (dx, dy) in [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)] {
            let (x, y) = (column + dx, row + dy)
            let seed = Noise.hash(x, y)
            guard Noise.unit(seed, 1) < 0.62 else { continue }
            let center = PlanPoint(
                Double(x) + 0.5 + (Noise.unit(seed, 2) - 0.5) * 0.8,
                Double(y) + 0.5 + (Noise.unit(seed, 3) - 0.5) * 0.8)
            let turn = Noise.unit(seed, 4) * .pi
            let offset = grid - center
            let (u, v) = (
                offset.x * cos(turn) + offset.y * sin(turn), offset.y * cos(turn) - offset.x * sin(turn)
            )
            let long = 0.2 + 0.4 * Noise.unit(seed, 5)
            guard abs(u) + abs(v) * 1.5 < long else { continue }
            switch seed % 5 {
            case 0: return accent
            case 1, 2: return base * 0.7
            case 3: return base * Color(0.86, 0.74, 0.62)
            default: return base * 1.15 + Color(repeating: 0.05)
            }
        }
        return base
    }

    private func concrete(_ place: PlanPoint, cells: Int) -> Color {
        let clouds = Noise.sum(place * Double(cells), seed: 21, repeating: cells)
        let grains = Noise.value(place * 512, seed: 22, repeating: 512)
        return base * (1 + 0.2 * (clouds - 0.5) + 0.04 * (grains - 0.5))
    }

    private func carpet(_ point: PlanPoint) -> Color {
        let place = point / size.x
        let tufts = Noise.value(place * 128, seed: 31, repeating: 128)
        let fibres = Noise.value(place * 256, seed: 32, repeating: 256)
        let areas = Noise.sum(place * 4, seed: 33, repeating: 4)
        return base * (1 + 0.22 * (tufts - 0.5) + 0.12 * (fibres - 0.5) + 0.05 * (areas - 0.5))
    }

    // MARK: Wallpaper

    private func wallpaper(_ point: PlanPoint) -> Color {
        let share = figure(point / size.x)
        return base + (accent - base) * share
    }

    /// How much of the figure covers a point of the unit square, with soft edges.
    private func figure(_ p: PlanPoint) -> Double {
        func soft(_ distance: Double) -> Double { min(max(0.5 - distance / 0.012, 0), 1) }
        /// Copies at the corners make a second row between the first.
        func both(_ shape: (PlanPoint) -> Double) -> Double {
            var share = shape(p - 0.5)
            for x in [0.0, 1] { for y in [0.0, 1] { share = max(share, shape(p - PlanPoint(x, y))) } }
            return share
        }
        switch covering.motif ?? .stripes {
        case .stripes: return soft(abs(p.x - 0.5) - 0.25)
        case .checks: return (soft(abs(p.x - 0.5) - 0.25) + soft(abs(p.y - 0.5) - 0.25)) / 2
        case .dots: return both { soft($0.length - 0.11) }
        case .diamonds:
            return both { soft(abs(abs($0.x) + abs($0.y) * 0.6 - 0.27) - 0.012) }
        case .scallops:
            // Arches over arches: the lowest one that reaches the point is in front.
            for row in stride(from: 1.5, through: -0.5, by: -0.5) {
                let isOdd = Int(row * 2 + 4) % 2 == 1
                for x in isOdd ? [0.0, 1] : [0.5] {
                    let distance = (p - PlanPoint(x, row)).length
                    if distance < 0.5, p.y < row {
                        return max(soft(abs(distance - 0.48) - 0.014), soft(abs(distance - 0.3) - 0.008))
                    }
                }
            }
            return 0
        case .leaves:
            func leaf(_ offset: PlanPoint, _ angle: Double) -> Double {
                let (u, v) = (
                    offset.x * cos(angle) + offset.y * sin(angle),
                    offset.y * cos(angle) - offset.x * sin(angle)
                )
                guard u > 0, u < 0.34 else { return 0 }
                let half = 0.085 * sin(u / 0.34 * .pi)
                return soft(abs(v) - half) * (abs(v) < 0.006 ? 0.2 : 1)
            }
            return both { offset in
                let stem = offset.y > -0.2 && offset.y < 0.24 ? soft(abs(offset.x) - 0.006) : 0
                return [(-0.1, -0.65), (-0.1, -2.5), (0.07, -0.65), (0.07, -2.5), (-0.17, -.pi / 2)].reduce(
                    stem
                ) { max($0, leaf(offset - PlanPoint(0, $1.0), $1.1)) }
            }
        }
    }
}

/// Smooth random values that are the same on every device.
private enum Noise {
    static func hash(_ x: Int, _ y: Int) -> Int {
        var h = UInt32(truncatingIfNeeded: x) &* 0x9E37_79B1 ^ UInt32(truncatingIfNeeded: y) &* 0x85EB_CA77
        h = (h ^ h >> 15) &* 0x2C1B_3C6D
        h = (h ^ h >> 12) &* 0x297A_2D39
        return Int(h ^ h >> 15)
    }

    static func unit(_ x: Int, _ y: Int) -> Double { Double(hash(x, y)) / 4_294_967_296 }

    /// - Parameter repeating: after this many cells it starts over.
    static func value(_ p: PlanPoint, seed: Int, repeating: Int? = nil) -> Double {
        let (left, top) = (p.x.rounded(.down), p.y.rounded(.down))
        let (fx, fy) = (p.x - left, p.y - top)
        let (x, y) = (Int(left), Int(top))
        func corner(_ dx: Int, _ dy: Int) -> Double {
            guard let repeating else { return unit(hash(x + dx, seed), y + dy) }
            return unit(hash((x + dx) % repeating, seed), (y + dy) % repeating)
        }
        let (u, v) = (fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy))
        let upper = corner(0, 0) * (1 - u) + corner(1, 0) * u
        let lower = corner(0, 1) * (1 - u) + corner(1, 1) * u
        return upper * (1 - v) + lower * v
    }

    /// Finer and finer values on top of each other, around one half.
    static func sum(_ p: PlanPoint, seed: Int, repeating: Int? = nil) -> Double {
        (value(p, seed: seed, repeating: repeating) * 4
            + value(p * 2, seed: seed + 100, repeating: repeating.map { $0 * 2 }) * 2
            + value(p * 4, seed: seed + 200, repeating: repeating.map { $0 * 4 })) / 7
    }
}
