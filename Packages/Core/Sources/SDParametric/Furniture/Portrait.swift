import Foundation
import SDCatalog
import SDCore

/// A picture with four bytes for each pixel: red, green, blue and alpha, already multiplied by alpha.
public struct Picture: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public internal(set) var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        (self.width, self.height, self.pixels) = (width, height, pixels)
    }

    /// Without the empty rows and columns around it.
    public var trimmed: Picture {
        var (left, right, top, bottom) = (width, -1, height, -1)
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        guard right >= left, bottom >= top else { return self }
        var rows: [UInt8] = []
        for y in top...bottom {
            let start = (y * width + left) * 4
            rows += pixels[start..<start + (right - left + 1) * 4]
        }
        return Picture(width: right - left + 1, height: bottom - top + 1, pixels: rows)
    }
}

/// Draws an item for the catalog, without a graphics processor. The result is the same everywhere,
/// so pictures can be checked in tests.
public struct Portrait: Sendable {
    public struct Camera: Sendable, Equatable {
        /// Radians around the item: 0 is straight from the front, and positive is from its right.
        public var turn: Double
        /// Radians above the floor.
        public var lift: Double

        public init(turn: Double = 0.55, lift: Double = 0.32) {
            self.turn = turn
            self.lift = lift
        }

        /// A good side for an item that stands, hangs on a wall or hangs from the ceiling.
        public static func fitting(_ mount: CatalogItem.Mount) -> Camera {
            switch mount {
            case .floor, .surface: Camera()
            case .wall: Camera(turn: 0.45, lift: 0.1)
            case .ceiling: Camera(turn: 0.4, lift: -0.12)
            }
        }
    }

    public var camera: Camera
    public var side: Int
    /// A soft shadow on the floor.
    public var hasShadow: Bool

    public init(camera: Camera = Camera(), side: Int = 256, hasShadow: Bool = true) {
        self.camera = camera
        self.side = side
        self.hasShadow = hasShadow
    }

    typealias Vector = SIMD3<Float>

    public func draw(_ parts: [FurnitureMesher.Part], size: SIMD3<Double>, finishes: [Slot: Finish])
        -> Picture
    {
        draw(parts.map { Piece(mesh: $0.mesh, finish: finishes[$0.slot]) }, size: size)
    }

    private struct Piece {
        let mesh: MeshData
        let finish: Finish?
        /// Wood grain runs up and down, as on a door.
        var isUpright = false
        var isClear: Bool { finish?.material == .glass }

        func color(
            _ paint: Paint, _ normal: Vector, toEye: Vector, lit: Float, at point: Vector
        ) -> Vector {
            paint.color(
                normal, toEye: toEye, lit: lit, at: isUpright ? [point.y, point.x, point.z] : point)
        }
    }

    /// A door, a window or a passage in a piece of wall, from the side it opens to.
    public func draw(_ opening: Opening, hingeOnLeft: Bool = true) -> Picture {
        var pieces = OpeningMesher.sample(opening, hingeOnLeft: hingeOnLeft).map {
            Piece(mesh: $0.mesh, finish: $0.finish)
        }
        let (half, rim) = (opening.width / 2, 0.22)
        // The sill decides how much wall is below.
        let low = opening.kind == .window ? -0.25 : 0
        var wall = Shaper()
        let wallDepth = -0.06...0.06
        wall.box(.body, -half - rim ... -half, low...opening.height + rim, wallDepth, round: 0)
        wall.box(.body, half...half + rim, low...opening.height + rim, wallDepth, round: 0)
        wall.box(.body, -half...half, opening.height...opening.height + rim, wallDepth, round: 0)
        if low < 0 { wall.box(.body, -half...half, low...0, wallDepth, round: 0) }
        pieces += wall.meshes.map { Piece(mesh: $0.mesh, finish: Finish(.plaster, 0xDAD8D2)) }
        return draw(
            pieces.map {
                Piece(
                    mesh: $0.mesh.turned(by: 0, movedBy: [0, -low, 0]), finish: $0.finish,
                    isUpright: opening.kind != .window)
            },
            size: [opening.width + 2 * rim, opening.height + rim - low, 0.2])
    }

    /// Draws several items together, such as a kitchen.
    /// - Parameter angle: the plan angle of an item that should face the camera's side.
    public func draw(_ items: [PlacedItem], facing angle: Double) -> Picture {
        func local(_ point: PlanPoint) -> PlanPoint { PlanFrame.turn(point, by: -angle) }
        guard let bounds = PlanGeometry.bounds(items.flatMap(\.footprint).map(local)) else {
            return Picture(width: side, height: side, pixels: .init(repeating: 0, count: side * side * 4))
        }
        let middle = (bounds.min + bounds.max) / 2
        let pieces = items.flatMap { item -> [Piece] in
            let place = local(item.position) - middle
            return FurnitureMesher.parts(item).map { part in
                let mesh = part.mesh.turned(
                    by: item.angle - angle, movedBy: [place.x, item.elevation, place.y])
                return Piece(mesh: mesh, finish: item.finish(part.slot))
            }
        }
        let tall = items.map(\.heights.upperBound).max() ?? 1
        return draw(pieces, size: [bounds.max.x - bounds.min.x, tall, bounds.max.y - bounds.min.y])
    }

    private func draw(_ parts: [Piece], size: SIMD3<Double>) -> Picture {
        let fine = side * 2
        let eye = Eye(camera: camera, size: size, pixels: fine)
        let light = ShadowMap(meshes: parts.filter { !$0.isClear }.map(\.mesh), size: size)
        var image = [SIMD4<Float>](repeating: .zero, count: fine * fine)
        var depths = [Float](repeating: .infinity, count: fine * fine)
        if hasShadow { shadow(&image, eye, light, size) }
        for part in parts where !part.isClear {
            let paint = Paint(part.finish)
            raster(part.mesh, eye, fine) { index, depth, point, normal in
                guard depth < depths[index] else { return }
                depths[index] = depth
                let lit = light.brightness(point, normal)
                image[index] = SIMD4(
                    part.color(
                        paint, normal, toEye: direction(eye.position - point), lit: lit, at: point), 1)
            }
        }
        for part in parts where part.isClear {
            let paint = Paint(part.finish)
            var nearest = [Float](repeating: .infinity, count: fine * fine)
            var layer = [SIMD4<Float>](repeating: .zero, count: fine * fine)
            raster(part.mesh, eye, fine) { index, depth, point, normal in
                guard depth < depths[index], depth < nearest[index] else { return }
                nearest[index] = depth
                let toEye = direction(eye.position - point)
                let edge = pow(1 - max((normal * toEye).sum(), 0), 3)
                let alpha = 0.22 + 0.5 * edge
                layer[index] = SIMD4(part.color(paint, normal, toEye: toEye, lit: 1, at: point), 1) * alpha
            }
            for index in image.indices where layer[index].w > 0 {
                image[index] = layer[index] + image[index] * (1 - layer[index].w)
            }
        }
        return shrink(image, fine)
    }

    private func shrink(_ image: [SIMD4<Float>], _ fine: Int) -> Picture {
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let corner = y * 2 * fine + x * 2
                let sum =
                    (image[corner] + image[corner + 1] + image[corner + fine] + image[corner + fine + 1]) / 4
                guard sum.w > 0 else { continue }
                let index = (y * side + x) * 4
                for channel in 0..<3 {
                    let value = Self.encoded(min(sum[channel] / sum.w, 1)) * sum.w
                    pixels[index + channel] = UInt8(value * 255 + 0.5)
                }
                pixels[index + 3] = UInt8(min(sum.w, 1) * 255 + 0.5)
            }
        }
        return Picture(width: side, height: side, pixels: pixels)
    }

    private static func encoded(_ value: Float) -> Float {
        value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }

    private func shadow(_ image: inout [SIMD4<Float>], _ eye: Eye, _ light: ShadowMap, _ size: SIMD3<Double>)
    {
        guard camera.lift > 0 else { return }
        let half = SIMD2<Float>(Float(size.x) / 2, Float(size.z) / 2)
        let fine = eye.pixels
        for y in 0..<fine {
            for x in 0..<fine {
                let way = eye.ray(Float(x) + 0.5, Float(y) + 0.5)
                guard way.y < -1e-4 else { continue }
                let point = eye.position - way * (eye.position.y / way.y)
                let out = SIMD2(max(abs(point.x) - half.x, 0), max(abs(point.z) - half.y, 0))
                let far = (out * out).sum().squareRoot() / max(half.x, half.y)
                guard far < 1 else { continue }
                let cast = (1 - light.coverage(point, spread: 7)) * 0.34
                let near = light.above(point) * 0.3
                let alpha = min(cast + near, 0.5) * (1 - far * far)
                if alpha > 0.004 { image[y * fine + x] = [0, 0, 0, alpha] }
            }
        }
    }

    private func raster(
        _ mesh: MeshData, _ eye: Eye, _ fine: Int,
        _ plot: (_ index: Int, _ depth: Float, _ point: Vector, _ normal: Vector) -> Void
    ) {
        let places = mesh.positions.map { eye.project($0) }
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
            let (i, j, k) = (
                Int(mesh.indices[start]), Int(mesh.indices[start + 1]), Int(mesh.indices[start + 2])
            )
            let (a, b, c) = (places[i], places[j], places[k])
            let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
            // The picture's y goes down, so a front turns the other way around.
            guard area < -1e-9 else { continue }
            let (left, right) = (max(Int(min(a.x, b.x, c.x)), 0), min(Int(max(a.x, b.x, c.x)), fine - 1))
            let (top, bottom) = (max(Int(min(a.y, b.y, c.y)), 0), min(Int(max(a.y, b.y, c.y)), fine - 1))
            guard left <= right, top <= bottom else { continue }
            for y in top...bottom {
                for x in left...right {
                    let p = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
                    let u = ((b.x - p.x) * (c.y - p.y) - (b.y - p.y) * (c.x - p.x)) / area
                    let v = ((c.x - p.x) * (a.y - p.y) - (c.y - p.y) * (a.x - p.x)) / area
                    let w = 1 - u - v
                    guard u >= 0, v >= 0, w >= 0 else { continue }
                    // z holds one over the distance, which is even across the picture.
                    let inverse = u * a.z + v * b.z + w * c.z
                    let (s, t, r) = (u * a.z / inverse, v * b.z / inverse, w * c.z / inverse)
                    plot(
                        y * fine + x, 1 / inverse,
                        mesh.positions[i] * s + mesh.positions[j] * t + mesh.positions[k] * r,
                        direction(mesh.normals[i] * s + mesh.normals[j] * t + mesh.normals[k] * r))
                }
            }
        }
    }
}

private func direction(_ v: SIMD3<Float>) -> SIMD3<Float> { v / max((v * v).sum().squareRoot(), 1e-9) }

private func product(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    [a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x]
}

/// Where the picture is taken from.
private struct Eye {
    let position: SIMD3<Float>
    let forward: SIMD3<Float>
    let right: SIMD3<Float>
    let up: SIMD3<Float>
    let pixels: Int
    private var zoom: Float = 1
    private var shift: SIMD2<Float> = .zero

    init(camera: Portrait.Camera, size: SIMD3<Double>, pixels: Int) {
        let (turn, lift) = (Float(camera.turn), Float(camera.lift))
        let out: SIMD3<Float> = [sin(turn) * cos(lift), sin(lift), cos(turn) * cos(lift)]
        let half = SIMD3<Float>(size) / 2
        let center: SIMD3<Float> = [0, half.y, 0]
        let reach = (half * half).sum().squareRoot()
        position = center + out * reach * 5.5
        forward = -out
        right = direction(product(forward, [0, 1, 0]))
        up = product(right, forward)
        self.pixels = pixels
        // Fill the picture, with a small margin.
        var (low, high) = (SIMD2<Float>(repeating: .infinity), SIMD2<Float>(repeating: -.infinity))
        for index in 0..<8 {
            let corner =
                center + half * [index & 1 == 0 ? -1 : 1, index & 2 == 0 ? -1 : 1, index & 4 == 0 ? -1 : 1]
            let place = flat(corner)
            low = pointwiseMin(low, [place.x, place.y])
            high = pointwiseMax(high, [place.x, place.y])
        }
        zoom = 0.9 * Float(pixels) / max((high - low).max(), 1e-6)
        shift = -(low + high) / 2
    }

    private func flat(_ point: SIMD3<Float>) -> SIMD3<Float> {
        let to = point - position
        let far = (to * forward).sum()
        return [(to * right).sum() / far, (to * up).sum() / far, far]
    }

    func project(_ point: SIMD3<Float>) -> SIMD3<Float> {
        let place = flat(point)
        let half = Float(pixels) / 2
        return [half + (place.x + shift.x) * zoom, half - (place.y + shift.y) * zoom, 1 / place.z]
    }

    func ray(_ x: Float, _ y: Float) -> SIMD3<Float> {
        let half = Float(pixels) / 2
        return direction(forward + right * ((x - half) / zoom - shift.x) + up * ((half - y) / zoom - shift.y))
    }
}

/// What the main light reaches.
private struct ShadowMap {
    static let way = direction([-0.5, 1, 0.62])
    private static let side = 384
    private let right: SIMD3<Float>
    private let up: SIMD3<Float>
    private let center: SIMD3<Float>
    private let scale: Float
    private let bias: Float
    private var heights = [Float](repeating: -.infinity, count: side * side)
    /// How low the item comes, seen from above.
    private var lowest = [Float](repeating: .infinity, count: side * side)
    private let tall: Float

    init(meshes: [MeshData], size: SIMD3<Double>) {
        right = direction(SIMD3<Float>(Self.way.z, 0, -Self.way.x))
        up = product(Self.way, right)
        let half = SIMD3<Float>(size) / 2
        let reach = (half * half).sum().squareRoot()
        center = [0, half.y, 0]
        scale = Float(Self.side) / 2 / (reach * 1.05)
        bias = max(reach * 0.014, 0.004)
        tall = max(Float(size.y), 0.01)
        for mesh in meshes {
            fill(mesh) {
                heights[$0] = max(heights[$0], $1)
            } place: { point in
                let to = point - center
                return [(to * right).sum(), (to * up).sum(), (to * Self.way).sum()]
            }
            fill(mesh) {
                lowest[$0] = min(lowest[$0], $1)
            } place: {
                [$0.x, $0.z, $0.y]
            }
        }
    }

    private func index(_ place: SIMD3<Float>) -> SIMD2<Float> {
        SIMD2(place.x, place.y) * scale + Float(Self.side) / 2
    }

    private func fill(
        _ mesh: MeshData, _ plot: (Int, Float) -> Void, place: (SIMD3<Float>) -> SIMD3<Float>
    ) {
        let places = mesh.positions.map(place)
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
            let corners = (0..<3).map { places[Int(mesh.indices[start + $0])] }
            let (a, b, c) = (index(corners[0]), index(corners[1]), index(corners[2]))
            let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
            let low = pointwiseMax(pointwiseMin(pointwiseMin(a, b), c), .zero)
            let high = pointwiseMin(
                pointwiseMax(pointwiseMax(a, b), c), SIMD2(repeating: Float(Self.side - 1)))
            guard low.x <= high.x, low.y <= high.y else { continue }
            for y in Int(low.y)...Int(high.y) {
                for x in Int(low.x)...Int(high.x) {
                    guard abs(area) > 1e-9 else {
                        plot(y * Self.side + x, (corners[0].z + corners[1].z + corners[2].z) / 3)
                        continue
                    }
                    let p = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
                    let u = ((b.x - p.x) * (c.y - p.y) - (b.y - p.y) * (c.x - p.x)) / area
                    let v = ((c.x - p.x) * (a.y - p.y) - (c.y - p.y) * (a.x - p.x)) / area
                    guard u >= -0.01, v >= -0.01, u + v <= 1.01 else { continue }
                    plot(y * Self.side + x, u * corners[0].z + v * corners[1].z + (1 - u - v) * corners[2].z)
                }
            }
        }
    }

    /// Share of the light that arrives, from 0 to 1.
    func coverage(_ point: SIMD3<Float>, spread: Int) -> Float {
        let to = point - center
        let place = index([(to * right).sum(), (to * up).sum(), 0])
        let height = (to * Self.way).sum() + bias
        var (free, count): (Float, Float) = (0, 0)
        let pace = max(spread / 3, 1)
        for dy in stride(from: -spread, through: spread, by: pace) {
            for dx in stride(from: -spread, through: spread, by: pace) {
                let (x, y) = (Int(place.x) + dx, Int(place.y) + dy)
                count += 1
                guard x >= 0, y >= 0, x < Self.side, y < Self.side else {
                    free += 1
                    continue
                }
                if heights[y * Self.side + x] <= height { free += 1 }
            }
        }
        return free / count
    }

    func brightness(_ point: SIMD3<Float>, _ normal: SIMD3<Float>) -> Float {
        guard (normal * Self.way).sum() > 0 else { return 0 }
        return coverage(point + normal * bias, spread: 2)
    }

    /// How much of the floor here is under something low.
    func above(_ point: SIMD3<Float>) -> Float {
        let place = index([point.x, point.z, 0])
        var (sum, count): (Float, Float) = (0, 0)
        for dy in stride(from: -12, through: 12, by: 3) {
            for dx in stride(from: -12, through: 12, by: 3) {
                let (x, y) = (Int(place.x) + dx, Int(place.y) + dy)
                count += 1
                guard x >= 0, y >= 0, x < Self.side, y < Self.side else { continue }
                let low = lowest[y * Self.side + x]
                if low < .infinity { sum += 1 / (1 + max(low, 0) * 6) }
            }
        }
        return sum / count
    }
}

/// How a finish answers to light.
private struct Paint {
    let base: SIMD3<Float>
    let material: Finish.Material

    init(_ finish: Finish?) {
        let finish = finish ?? Finish(.plastic, 0xff00ff)
        material = finish.material
        func linear(_ value: Double) -> Float {
            Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
        }
        base = [linear(finish.tint.red), linear(finish.tint.green), linear(finish.tint.blue)]
    }

    func color(_ normal: SIMD3<Float>, toEye: SIMD3<Float>, lit: Float, at point: SIMD3<Float>) -> SIMD3<
        Float
    > {
        guard material != .glow else { return base * 1.15 }
        let facing = max((normal * ShadowMap.way).sum(), 0)
        let sky: Float = 0.36 + 0.2 * normal.y + 0.06 * normal.z
        let bright: Float = sky + 0.78 * facing * lit
        var color: SIMD3<Float> = base * bright
        let mirrored = normal * (2 * (normal * toEye).sum()) - toEye
        let half = direction(ShadowMap.way + toEye)
        let shine = max((normal * half).sum(), 0)
        let edge = pow(1 - max((normal * toEye).sum(), 0), 5)
        func gloss(_ power: Float, _ strength: Float) -> SIMD3<Float> {
            SIMD3(repeating: pow(shine, power) * strength * lit)
        }
        switch material {
        case .chrome, .mirror:
            let strength: Float = 0.75 + 0.25 * lit
            color = base * room(mirrored) * strength + gloss(200, 1)
            if material == .mirror {
                // Slanted streaks, so that it reads as a mirror.
                let streak: Float = sin((point.x + point.y * 0.6) * 7)
                color *= 1.15 + 0.22 * max(min(streak * 3, 1), -1)
            }
        case .metal:
            let plain: Float = 0.68 * (sky + 0.6 * facing * lit)
            let around: SIMD3<Float> = room(mirrored) * 0.45 + SIMD3(repeating: plain)
            color = base * (around + gloss(30, 0.5))
        case .glass, .screen:
            let strength: Float = 0.1 + 0.6 * edge
            color += room(mirrored) * strength + gloss(300, 1)
        case .ceramic, .lacquer:
            let strength: Float = 0.045 + 0.5 * edge
            color += room(mirrored) * strength + gloss(120, 0.35)
        case .leather, .plastic, .stone:
            let strength: Float = 0.02 + 0.25 * edge
            color += room(mirrored) * strength + gloss(40, 0.1)
        case .wood:
            let pattern: Float = 1 + 0.1 * grain(point)
            color *= pattern
            color += gloss(30, 0.05) + SIMD3(repeating: edge * 0.04)
        case .fabric, .plant, .plaster, .glow:
            color += base * (edge * 0.25)
        }
        return color
    }

    /// A bright room with a window, for things that reflect.
    private func room(_ way: SIMD3<Float>) -> SIMD3<Float> {
        let height = way.y
        let base: Float = height > 0 ? 0.55 + 0.45 * height : 0.38 + 0.2 * height
        let window: Float = way.z > 0.3 && height > 0.05 && height < 0.75 && sin(way.x * 9) > -0.2 ? 0.45 : 0
        return SIMD3(repeating: base + window)
    }

    private func grain(_ p: SIMD3<Float>) -> Float {
        let wide: Float = p.y * 190 + sin(p.x * 11) * 2.4 + p.z * 160
        let fine: Float = p.z * 430 + p.y * 370 + sin(p.x * 23)
        return sin(wide) * 0.5 + sin(fine) * 0.35
    }
}
