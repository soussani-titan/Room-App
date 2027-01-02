import Foundation
import SDCore

/// Follows light backwards, from the eye to where it comes from.
///
/// Amounts of light are in lux. What a surface sends out counts as the light that a white one would
/// need to look the same.
struct Tracer {
    let scene: PhotoScene
    /// Light that makes a white surface look white.
    let white: Float
    /// No single ray may bring more, or it would be a bright dot that takes thousands of others to even out.
    private let most: Float
    private let hasDaylight: Bool
    /// Room for the search through the tree.
    let stack: UnsafeMutablePointer<Int32>

    private static let gap: Float = 2e-4

    init(_ scene: PhotoScene, white: Float, stack: UnsafeMutablePointer<Int32>) {
        self.scene = scene
        self.white = white
        self.stack = stack
        most = white * 12
        hasDaylight = luminance(scene.sky) > white * 1e-4
    }

    /// What one ray from the eye sees.
    struct Sample {
        /// Light that falls on the first surface.
        var light = Vector.zero
        /// Of that surface, and of everything the ray went through before.
        var color = Vector.zero
        /// What is mirrored in it.
        var gloss = Vector.zero
        /// Lamps and the sky, as they look on the picture.
        var glow = Vector.zero
        var normal = Vector.zero
        var distance: Float = 0
        var isSurface = false
    }

    private struct Spot {
        var point: Vector
        /// Towards where the ray came from.
        var normal: Vector
        var color: Vector
        var look: Look
        var isClear: Bool
        var isIndoors: Bool
    }

    private func spot(_ hit: TriangleTree.Hit, _ origin: Vector, _ way: Vector) -> Spot {
        let triangle = scene.tree.triangles[hit.triangle]
        let look = scene.looks[Int(triangle.look)]
        let (u, v, w) = (hit.u, hit.v, 1 - hit.u - hit.v)
        var flat = unit(cross(triangle.edge1, triangle.edge2))
        if dot(flat, way) > 0 { flat = -flat }
        var normal = unit(triangle.normals.0 * w + triangle.normals.1 * u + triangle.normals.2 * v)
        if dot(normal, flat) < 0 { normal = -normal }
        // A round shape made of flat pieces must not look away from the eye.
        if dot(normal, way) > -0.02 { normal = flat }
        let point = origin + way * hit.distance + flat * Self.gap
        var color = look.color
        if look.texture >= 0 {
            let place = triangle.places.0 * w + triangle.places.1 * u + triangle.places.2 * v
            color = scene.textures[Int(look.texture)].color(at: place)
        } else if look.hasGrain {
            color *= 1 + 0.07 * Self.grain(point)
        }
        return Spot(
            point: point, normal: normal, color: color, look: look, isClear: triangle.isClear,
            isIndoors: triangle.isIndoors)
    }

    private static func grain(_ p: Vector) -> Float {
        let wide: Float = p.y * 190 + sin(p.x * 11) * 2.4 + p.z * 160
        let fine: Float = p.z * 430 + p.y * 370 + sin(p.x * 23)
        return sin(wide) * 0.5 + sin(fine) * 0.35
    }

    // MARK: From the eye

    func look(_ eye: Vector, _ direction: Vector, _ dice: inout Dice) -> Sample {
        var sample = Sample()
        var (origin, way, through) = (eye, direction, Vector.one)
        for _ in 0..<12 {
            guard let hit = scene.tree.hit(origin, way, stack) else {
                sample.glow = through * backdrop(way)
                return sample
            }
            let spot = spot(hit, origin, way)
            sample.distance += hit.distance
            let facing = -dot(spot.normal, way)
            if spot.isClear {
                // A pane mirrors more at a flat angle. Its back adds as much, seen in the same place.
                if !sample.isSurface {
                    let part = 2 * Self.fresnel(0.04, facing)
                    let turned = way + spot.normal * (2 * facing)
                    let seen = gather(spot.point, turned, mirrors: true, pdf: nil, from: spot, &dice)
                    sample.gloss = through * limited(seen) * part
                    (sample.isSurface, sample.normal) = (true, spot.normal)
                }
                through *= 0.97
                origin = spot.point - spot.normal * (2 * Self.gap)
                continue
            }
            if spot.look.glow != .zero {
                sample.glow = through * spot.look.glow
                return sample
            }
            if spot.look.isMetal {
                let (turned, share) = mirrored(way, spot, &dice)
                guard share > 0 else { return sample }
                through *= spot.color * share
                (origin, way) = (spot.point, turned)
                // In brushed metal nothing is sharp. What it mirrors can be evened out.
                guard spot.look.roughness > 0.05 else { continue }
                let seen = gather(origin, way, mirrors: true, pdf: nil, from: spot, &dice)
                sample.gloss += through * limited(seen)
                (sample.isSurface, sample.normal) = (true, spot.normal)
                return sample
            }
            sample.isSurface = true
            sample.normal = spot.normal
            sample.color = through * spot.color
            sample.light = direct(on: spot, &dice)
            let bounce = self.bounce(from: spot, &dice)
            sample.light += bounce
            if !spot.look.isDull {
                // A surface mirrors little. Every second ray is enough to see it.
                guard dice.roll() < 0.5 else { return sample }
                let (turned, share) = mirrored(way, spot, &dice)
                guard share > 0 else { return sample }
                let half = unit(turned - way)
                let part = Self.fresnel(0.04, max(dot(half, turned), 0))
                let seen = gather(spot.point, turned, mirrors: true, pdf: nil, from: spot, &dice)
                sample.gloss += through * limited(seen) * (2 * share * part)
            }
            return sample
        }
        return sample
    }

    /// Light that falls on a place, from everywhere.
    /// - Parameter isIndoors: whether daylight only gets there through windows.
    func light(on point: Vector, facing normal: Vector, isIndoors: Bool, _ dice: inout Dice) -> Vector {
        let spot = Spot(
            point: point, normal: normal, color: .one, look: Look(Finish(.plaster, 0xFFFFFF)), isClear: false,
            isIndoors: isIndoors)
        return direct(on: spot, &dice) + bounce(from: spot, &dice)
    }

    private func limited(_ light: Vector) -> Vector {
        let bright = luminance(light)
        return bright > most ? light * (most / bright) : light
    }

    private func backdrop(_ way: Vector) -> Vector {
        let (top, horizon, ground) = scene.backdrop
        // Never so bright that there is nothing left to see, and dark at night.
        let level = min(luminance(scene.sky) / white, 1.25)
        if way.y < 0 { return (ground + (horizon - ground) * exp(way.y * 14)) * level }
        return (top + (horizon - top) * exp(-way.y * 5)) * level
    }

    @inline(__always) private static func fresnel(_ straight: Float, _ facing: Float) -> Float {
        let rest = max(1 - facing, 0)
        let squared = rest * rest
        return straight + (1 - straight) * squared * squared * rest
    }

    /// A direction that a more or less smooth surface sends a ray to, and how much of it.
    private func mirrored(_ way: Vector, _ spot: Spot, _ dice: inout Dice) -> (way: Vector, share: Float) {
        let normal = spot.normal
        let alpha = spot.look.roughness * spot.look.roughness
        guard alpha > 1e-4 else { return (way - normal * (2 * dot(way, normal)), 1) }
        // Of all the tiny mirrors a surface consists of, one that the eye can see.
        let (right, ahead) = frame(around: normal)
        let eye = Vector(-dot(way, right), -dot(way, ahead), -dot(way, normal))
        let stretched = unit(Vector(alpha * eye.x, alpha * eye.y, eye.z))
        let flat = stretched.x * stretched.x + stretched.y * stretched.y
        let first: Vector =
            flat > 1e-9 ? Vector(-stretched.y, stretched.x, 0) / flat.squareRoot() : Vector(1, 0, 0)
        let second = cross(stretched, first)
        let luck = dice.pair()
        let radius = luck.x.squareRoot()
        let angle = 2 * Float.pi * luck.y
        let x = radius * cos(angle)
        let share = 0.5 * (1 + stretched.z)
        let y = (1 - share) * max(1 - x * x, 0).squareRoot() + share * radius * sin(angle)
        let z = max(1 - x * x - y * y, 0).squareRoot()
        let found: Vector = first * x + second * y + stretched * z
        let half = unit(Vector(alpha * found.x, alpha * found.y, max(found.z, 1e-6)))
        let turned = half * (2 * dot(eye, half)) - eye
        guard turned.z > 1e-4 else { return (normal, 0) }
        let squared = alpha * alpha
        func hidden(_ z: Float) -> Float {
            (-1 + (1 + squared * max(1 - z * z, 0) / (z * z)).squareRoot()) / 2
        }
        let (ofEye, ofLight) = (hidden(max(eye.z, 1e-4)), hidden(turned.z))
        return (
            unit(right * turned.x + ahead * turned.y + normal * turned.z), (1 + ofEye) / (1 + ofEye + ofLight)
        )
    }

    // MARK: Around the room

    private func bounce(from spot: Spot, _ dice: inout Dice) -> Vector {
        let (way, pdf) = scattered(spot.normal, &dice)
        return limited(gather(spot.point, way, mirrors: false, pdf: pdf, from: spot, &dice))
    }

    private func scattered(_ normal: Vector, _ dice: inout Dice) -> (way: Vector, pdf: Float) {
        let luck = dice.pair()
        let radius = luck.x
        let angle = 2 * Float.pi * luck.y
        let (right, ahead) = frame(around: normal)
        let (flat, up) = (radius.squareRoot(), max(1 - radius, 1e-6).squareRoot())
        return (unit(right * (flat * cos(angle)) + ahead * (flat * sin(angle)) + normal * up), up / .pi)
    }

    /// The light that comes from one direction.
    /// - Parameters:
    ///   - mirrors: whether the lamps themselves count. Otherwise they have been counted already.
    ///   - pdf: how likely this direction was, when windows have been asked as well.
    private func gather(
        _ start: Vector, _ direction: Vector, mirrors: Bool, pdf: Float?, from first: Spot,
        _ dice: inout Dice
    ) -> Vector {
        var (origin, way, through, light) = (start, direction, Vector.one, Vector.zero)
        var (mirrors, pdf, last) = (mirrors, pdf, first)
        var bounces = 0
        for _ in 0..<24 {
            guard let hit = scene.tree.hit(origin, way, stack) else {
                var share: Float = 1
                if let pdf, last.isIndoors {
                    let other = windowPDF(last, way)
                    share = pdf / (pdf + other)
                }
                return light + through * outside(way) * share
            }
            let spot = spot(hit, origin, way)
            if spot.isClear {
                through *= 0.94
                origin = spot.point - spot.normal * (2 * Self.gap)
                continue
            }
            if spot.look.glow != .zero { return mirrors ? light + through * spot.look.glow * white : light }
            if spot.look.isMetal {
                let (turned, share) = mirrored(way, spot, &dice)
                guard share > 0 else { return light }
                through *= spot.color * share
                (origin, way, mirrors, pdf) = (spot.point, turned, true, nil)
                continue
            }
            light +=
                through * spot.color
                * direct(on: spot, from: last.isIndoors ? last.point : nil, pdf: pdf, &dice)
            through *= spot.color
            bounces += 1
            // What is left is worth less every time. Some rays stop, and the others count for more.
            let chance = min(max(through.x, through.y, through.z), 0.9)
            guard bounces < 12, dice.roll() < chance else { return light }
            through /= chance
            let (next, likely) = scattered(spot.normal, &dice)
            (origin, way, mirrors, pdf, last) = (spot.point, next, false, likely, spot)
        }
        return light
    }

    private func outside(_ way: Vector) -> Vector { way.y >= 0 ? scene.sky : scene.ground }

    // MARK: Straight from a lamp, the sun or a window

    /// - Parameter pdf: how likely the ray was that found this place, when sunny spots have been asked
    ///   as well.
    private func direct(on spot: Spot, from eye: Vector? = nil, pdf: Float? = nil, _ dice: inout Dice)
        -> Vector
    {
        // Always the same numbers for the same purpose, so that they stay evenly spread.
        let (choice, lampLuck, skyLuck, sunLuck) = (dice.pair(), dice.pair(), dice.pair(), dice.pair())
        var light = bulb(on: spot, choice.x, lampLuck)
        if !scene.strips.isEmpty { light += strip(on: spot, dice.roll(), dice.pair()) }
        guard hasDaylight else { return light }
        if scene.sun != .zero {
            light += sun(on: spot, from: eye, pdf: pdf, sunLuck)
            if spot.isIndoors { light += sunnySpot(seenFrom: spot, dice.roll()) }
        }
        if spot.isIndoors { light += window(on: spot, choice.y, skyLuck) }
        return light
    }

    private func sun(on spot: Spot, from eye: Vector?, pdf: Float?, _ luck: SIMD2<Float>) -> Vector {
        // A little larger than the real one, for softer edges.
        let (right, ahead) = frame(around: scene.toSun)
        let radius = 0.008 * luck.x.squareRoot()
        let angle = 2 * Float.pi * luck.y
        let way = unit(scene.toSun + right * (radius * cos(angle)) + ahead * (radius * sin(angle)))
        let facing = dot(spot.normal, way)
        guard facing > 0 else { return .zero }
        var share: Float = 1
        if spot.isIndoors {
            // Deep inside, most places can't see it. Windows are quicker to check than furniture.
            guard let window = scene.windows.first(where: { Self.meets($0, spot.point, way) != nil }) else {
                return .zero
            }
            if let eye, let pdf, window.sunShare > 0 {
                let to = eye - spot.point
                let far = dot(to, to)
                let turned = max(dot(to, spot.normal) / far.squareRoot(), 1e-4)
                let other = window.sunShare * facing / (window.area * dot(way, window.normal)) * far / turned
                share = pdf / (pdf + other)
            }
        }
        let passed = scene.tree.passes(spot.point, way, .infinity, without: -1, stack)
        return scene.sun * (facing * passed * share)
    }

    /// Light from one of the places in the room that the sun shines on. They are small and very bright,
    /// so rays that look for light by chance rarely hit them.
    private func sunnySpot(seenFrom spot: Spot, _ luck: Float) -> Vector {
        guard !scene.sunnySpots.isEmpty else { return .zero }
        let sunny = scene.sunnySpots[
            min(Int(luck * Float(scene.sunnySpots.count)), scene.sunnySpots.count - 1)]
        let to = sunny.point - spot.point
        let squared = max(dot(to, to), 1e-5)
        let far = squared.squareRoot()
        let way = to / far
        let (facing, turned) = (dot(way, spot.normal), -dot(way, sunny.normal))
        guard facing > 0, turned > 0 else { return .zero }
        let passed = scene.tree.passes(spot.point, way, far - 2 * Self.gap, without: -1, stack)
        guard passed > 0 else { return .zero }
        let pdf = sunny.density * squared / turned
        let other = facing / .pi
        return sunny.power * (passed * facing * turned / (.pi * squared) * pdf / (pdf + other))
    }

    private func bulb(on spot: Spot, _ choice: Float, _ luck: SIMD2<Float>) -> Vector {
        func weight(_ bulb: Bulb) -> Float {
            let to = bulb.center - spot.point
            let far = dot(to, to)
            guard dot(to, spot.normal) > -bulb.radius else { return 0 }
            let down: Float = bulb.shinesDown ? max(4 * to.y / max(far.squareRoot(), 1e-4), 0) : 1
            return luminance(bulb.power) * down / (far + 0.02)
        }
        var all: Float = 0
        for bulb in scene.bulbs { all += weight(bulb) }
        guard all > 0 else { return .zero }
        var rest = choice * all
        for (index, bulb) in scene.bulbs.enumerated() {
            let weight = weight(bulb)
            rest -= weight
            guard rest <= 0, weight > 0 else { continue }
            // Somewhere on the ball.
            let height = 2 * luck.x - 1
            let angle = 2 * Float.pi * luck.y
            let flat = max(1 - height * height, 0).squareRoot()
            let place = bulb.center + Vector(flat * cos(angle), height, flat * sin(angle)) * bulb.radius
            let to = place - spot.point
            let squared = max(dot(to, to), 1e-4)
            let far = squared.squareRoot()
            let way = to / far
            let facing = dot(way, spot.normal)
            guard facing > 0 else { return .zero }
            let strength: Float = bulb.shinesDown ? max(way.y, 0) / .pi : 1 / (4 * .pi)
            guard strength > 0 else { return .zero }
            let passed = scene.tree.passes(spot.point, way, far * 0.999, without: Int32(index), stack)
            return bulb.power * (strength * facing * passed * all / (weight * squared))
        }
        return .zero
    }

    private func strip(on spot: Spot, _ choice: Float, _ luck: SIMD2<Float>) -> Vector {
        // Close ones matter most, but every one has a chance.
        func weight(_ index: Int) -> Float {
            let strip = scene.strips[index]
            let to = strip.corner + (strip.edge1 + strip.edge2) / 3 - spot.point
            return luminance(strip.power) / (dot(to, to) + 0.3)
        }
        var all: Float = 0
        for index in scene.strips.indices { all += weight(index) }
        var rest = choice * all
        for index in scene.strips.indices {
            let weight = weight(index)
            rest -= weight
            guard rest <= 0, weight > 0 else { continue }
            let strip = scene.strips[index]
            var (u, v) = (luck.x, luck.y)
            if u + v > 1 { (u, v) = (1 - u, 1 - v) }
            let to = strip.corner + strip.edge1 * u + strip.edge2 * v - spot.point
            let squared = max(dot(to, to), 4e-4)
            let far = squared.squareRoot()
            let way = to / far
            let facing = dot(way, spot.normal)
            guard facing > 0 else { return .zero }
            let passed = scene.tree.passes(spot.point, way, far - 0.003, without: -1, stack)
            let turned = abs(dot(way, strip.normal))
            return strip.power * (facing * turned * passed * all / (.pi * weight * squared))
        }
        return .zero
    }

    /// How much a window matters for a place.
    private func weight(_ window: Window, _ spot: Spot) -> Float {
        let to = window.corner + (window.across + window.up) * 0.5 - spot.point
        let far = dot(to, to)
        let behind = dot(to, window.normal)
        guard behind > 0 else { return 0 }
        let length = far.squareRoot()
        let facing = max(dot(to, spot.normal) / length, 0.05)
        return window.area * (behind / length + 0.02) * facing / (far + window.area * 0.3)
    }

    private func window(on spot: Spot, _ choice: Float, _ luck: SIMD2<Float>) -> Vector {
        var all: Float = 0
        for window in scene.windows { all += weight(window, spot) }
        guard all > 0 else { return .zero }
        var rest = choice * all
        for window in scene.windows {
            let weight = weight(window, spot)
            rest -= weight
            guard rest <= 0, weight > 0 else { continue }
            let to = window.corner + window.across * luck.x + window.up * luck.y - spot.point
            let squared = dot(to, to)
            let far = squared.squareRoot()
            let way = to / far
            let (facing, behind) = (dot(way, spot.normal), dot(way, window.normal))
            guard facing > 0, behind > 1e-3 else { return .zero }
            let passed = scene.tree.passes(spot.point, way, .infinity, without: -1, stack)
            guard passed > 0 else { return .zero }
            let pdf = windowPDF(spot, way, all)
            let other = facing / .pi
            return outside(way) * (passed * other / (pdf + other))
        }
        return .zero
    }

    /// How likely a window leads to this direction.
    private func windowPDF(_ spot: Spot, _ way: Vector, _ known: Float? = nil) -> Float {
        var all = known ?? 0
        if known == nil { for window in scene.windows { all += weight(window, spot) } }
        guard all > 0 else { return 0 }
        var pdf: Float = 0
        for window in scene.windows {
            guard let far = Self.meets(window, spot.point, way) else { continue }
            pdf += weight(window, spot) / all * far * far / (window.area * dot(way, window.normal))
        }
        return pdf
    }

    @inline(__always) private static func meets(_ window: Window, _ origin: Vector, _ way: Vector) -> Float? {
        let facing = dot(way, window.normal)
        guard facing > 1e-3 else { return nil }
        let to = window.corner - origin
        let far = dot(to, window.normal) / facing
        guard far > 0 else { return nil }
        let place = way * far - to
        let across = dot(place, window.across)
        let up = dot(place, window.up)
        guard across >= 0, up >= 0, across <= dot(window.across, window.across),
            up <= dot(window.up, window.up)
        else { return nil }
        return far
    }
}
