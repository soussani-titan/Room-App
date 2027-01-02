import Foundation
import SDCatalog
import SDCore
import SDParametric

/// What a surface does with light.
struct Look {
    var color: Vector
    var roughness: Float
    /// Metals and mirrors, which colour what they reflect.
    var isMetal = false
    /// Light that it gives off, as it looks on the picture.
    var glow = Vector.zero
    /// Index of the picture on it, or -1.
    var texture: Int32 = -1
    var hasGrain = false

    init(_ finish: Finish) {
        color = Vector(finish.tint)
        // Nothing real gives back more than this.
        color = pointwiseMin(color, Vector(repeating: 0.88))
        switch finish.material {
        case .metal: (roughness, isMetal) = (0.35, true)
        case .chrome: (roughness, isMetal) = (0.08, true)
        case .mirror:
            (roughness, isMetal) = (0, true)
            color = Vector(repeating: 0.9)
        default: roughness = Float(finish.material.surface.roughness)
        }
        hasGrain = finish.material == .wood
    }

    init(_ covering: Covering, texture: Int32) {
        color = texture < 0 ? pointwiseMin(Vector(covering.tint), Vector(repeating: 0.88)) : .one
        roughness = Float(covering.surface.roughness)
        self.texture = texture
    }

    /// Too rough to see anything in.
    var isDull: Bool { roughness > 0.7 }
}

/// A picture that repeats, in amounts of light.
struct Texture {
    let width: Int
    let height: Int
    private let pixels: [Vector]

    init(_ picture: Picture) {
        (width, height) = (picture.width, picture.height)
        let bytes = picture.pixels
        let count = picture.width * picture.height
        var pixels: [Vector] = []
        pixels.reserveCapacity(count)
        for index in 0..<count {
            let first = index * 4
            let red = Self.linear[Int(bytes[first])]
            let green = Self.linear[Int(bytes[first + 1])]
            let blue = Self.linear[Int(bytes[first + 2])]
            pixels.append(Vector(red, green, blue))
        }
        self.pixels = pixels
    }

    private static let linear: [Float] = (0..<256).map {
        let value = Float($0) / 255
        let light: Float = value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        return min(light, 0.88)
    }

    func color(at place: SIMD2<Float>) -> Vector {
        let x = (place.x - place.x.rounded(.down)) * Float(width) - 0.5
        let y = (place.y - place.y.rounded(.down)) * Float(height) - 0.5
        let (left, top) = (x.rounded(.down), y.rounded(.down))
        let (u, v) = (x - left, y - top)
        let (near, far) = ((Int(left) + width) % width, (Int(left) + 1) % width)
        let above = (Int(top) + height) % height * width
        let below = (Int(top) + 1) % height * width
        let upper = pixels[above + near] * (1 - u) + pixels[above + far] * u
        let lower = pixels[below + near] * (1 - u) + pixels[below + far] * u
        return upper * (1 - v) + lower * v
    }
}

/// A hole in an outside wall. All daylight indoors comes through one of these.
struct Window {
    let corner: Vector
    let across: Vector
    let up: Vector
    let normal: Vector
    let area: Float
    /// How many of the sunny spots come from this one.
    var sunShare: Float = 0
}

/// A place indoors that the sun shines on.
struct SunnySpot {
    let point: Vector
    let normal: Vector
    /// What it sends back, divided by how likely it is to be chosen.
    let power: Vector
    /// How likely it is to be chosen, for each square metre.
    let density: Float
}

/// Where the light of a lamp starts.
struct Bulb {
    let center: Vector
    let radius: Float
    /// Lumens of each colour.
    let power: Vector
    let shinesDown: Bool
}

/// A home with its furniture and its light, ready to be photographed.
public struct PhotoScene: Sendable {
    let tree: TriangleTree
    let looks: [Look]
    let textures: [Texture]
    let windows: [Window]
    let sunnySpots: [SunnySpot]
    let bulbs: [Bulb]
    /// LED strips as pieces of surface that shine.
    let strips: [(corner: Vector, edge1: Vector, edge2: Vector, normal: Vector, power: Vector)]
    /// From the sky, as light on the ground from every direction alike.
    let sky: Vector
    let ground: Vector
    /// On a surface that faces the sun.
    let sun: Vector
    let toSun: Vector
    /// What one sees through a window.
    let backdrop: (top: Vector, horizon: Vector, ground: Vector)
    private let rooms: [(outline: [PlanPoint], heights: ClosedRange<Double>)]

    public var triangleCount: Int { tree.triangles.count }

    /// - Parameter eye: where the picture is taken from. A door right in front of it stands open.
    public init(
        _ building: Building, _ items: [PlacedItem], surfaces: [RoomSurfaces] = [],
        light setting: LightSetting, eye: SIMD3<Double>
    ) {
        let position = building.sun(at: setting.date, in: setting.zone)
        let north = building.shownSite.north
        let light = Sky(position)
        let lampsOn = setting.lampsOn(position)
        let home = HomeLight(building, items, surfaces)

        var builder = Builder()
        let lampIndex = Dictionary(
            home.lamps.enumerated().map { ($1.id, Int32($0)) }, uniquingKeysWith: { first, _ in first })
        let wells = StairWell.all(in: building, items)
        var strips: [(corner: Vector, edge1: Vector, edge2: Vector, normal: Vector, power: Vector)] = []
        let parts = HomeScene.parts(for: building, surfaces: surfaces, wells: wells, isLitByRoom: true)
        for part in parts {
            switch part.role {
            case .shine: continue  // Only a stand-in for the light of a strip.
            case .leaf where Self.isAt(eye, part.mesh): continue
            case .strip(let tint) where lampsOn: strips += Self.strips(part.mesh, tint)
            default: break
            }
            var look = part.covering.map { builder.look(of: $0) } ?? Look(part.role.finish)
            if case .strip(let tint) = part.role, lampsOn { look.glow = Vector(tint) * 1.5 }
            builder.add(
                part.mesh, look, isClear: part.role.finish.material == .glass && part.covering == nil,
                lamp: -1, isIndoors: part.litIn != nil)
        }
        for place in ItemScene.places(of: items, in: building) {
            let item = place.item
            let lamp = lampIndex[item.id] ?? -1
            let floor = building.floors.first { $0.id == item.floor }
            let isOutdoors = floor?.room(at: item.position)?.type.isOutdoor ?? true
            for part in FurnitureMesher.parts(item) {
                let finish = item.finish(part.slot)
                // A lamp that is off is white, not the colour of its light.
                let isOff = part.slot == .light && !lampsOn
                var look = Look(isOff ? Finish(.plastic, 0xF2F0EA) : finish)
                if lamp >= 0, lampsOn {
                    let lamp = home.lamps[Int(lamp)]
                    let warm = Vector(lamp.tint.mixed(with: Tint(0xFFFFFF), 0.35))
                    if part.slot == .light || finish.material == .glow { look.glow = warm * 2.5 }
                    if part.slot == .shade, !lamp.shinesDown { look.glow = warm * look.color * 1.1 }
                }
                builder.add(
                    part.mesh.turned(by: item.angle, movedBy: place.base), look,
                    isClear: finish.material == .glass, lamp: lamp, isIndoors: !isOutdoors)
            }
        }
        tree = TriangleTree(builder.triangles)
        (looks, textures) = (builder.looks, builder.textures)
        self.strips = strips
        var windows = building.floors.flatMap { Self.windows(of: $0) }

        bulbs =
            lampsOn
            ? home.lamps.map { lamp in
                let item = items.first { $0.id == lamp.id }
                let width = item.map { min($0.size.x, $0.size.z) / 2 } ?? 0.06
                return Bulb(
                    center: Vector(lamp.position), radius: Float(min(max(width * 0.6, 0.03), 0.15)),
                    power: Vector(lamp.tint).evened * Float(lamp.lumens), shinesDown: lamp.shinesDown)
            } : []

        let colors = light.colors
        func even(_ tint: Tint, _ share: Double) -> Vector {
            Vector(tint.mixed(with: Tint(0xFFFFFF), share)).evened
        }
        sky = even(colors.top.mixed(with: colors.horizon, 0.5), 0.4) * Float(light.diffuse)
        ground = even(colors.ground, 0.4) * Float(light.total * 0.2)
        sun = position.altitude > 0 ? even(light.sunTint, 0.3) * Float(light.direct) : .zero
        toSun = unit(Vector(position.direction(north: north)))
        sunnySpots = Self.sunnySpots(&windows, sun, toSun, tree, looks, textures)
        self.windows = windows
        backdrop = (Vector(colors.top), Vector(colors.horizon), Vector(colors.ground))

        rooms = building.floors.flatMap { floor in
            floor.rooms.filter { !$0.type.isOutdoor }.map { room in
                let low = floor.elevation + room.floorBuildUp
                return (floor.outline(of: room, .centerline), low...low + room.finishedHeight)
            }
        }
    }

    /// With the lamps on where it would be dark otherwise: in a bathroom without a window, or behind
    /// closed doors. Only when nobody has decided about the lamps.
    public static func lit(
        _ building: Building, _ items: [PlacedItem], surfaces: [RoomSurfaces] = [],
        light: LightSetting, eye: SIMD3<Double>
    ) -> PhotoScene {
        let scene = PhotoScene(building, items, surfaces: surfaces, light: light, eye: eye)
        guard light.lamps == .automatic, scene.bulbs.isEmpty, scene.level(at: eye) < 20 else { return scene }
        var light = light
        light.lamps = .on
        return PhotoScene(building, items, surfaces: surfaces, light: light, eye: eye)
    }

    /// Lux at a place, averaged over all directions.
    func level(at eye: SIMD3<Double>) -> Double {
        let isIndoors = rooms.contains {
            $0.heights.contains(eye.y) && PlanGeometry.contains($0.outline, [eye.x, eye.z])
        }
        let sides: [Vector] = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]
        let count = 64
        return withUnsafeTemporaryAllocation(of: Int32.self, capacity: 2 * TriangleTree.depth) { stack in
            guard let base = stack.baseAddress else { return 0 }
            let tracer = Tracer(self, white: max(luminance(sky), 1000), stack: base)
            var sum: Float = 0
            for (index, side) in sides.enumerated() {
                for number in 0..<count {
                    var dice = Dice(index, 3, number)
                    let light = tracer.light(on: Vector(eye), facing: side, isIndoors: isIndoors, &dice)
                    sum += luminance(light)
                }
            }
            return Double(sum) / Double(sides.count * count)
        }
    }

    /// Follows the sun through every window to where it ends up.
    private static func sunnySpots(
        _ windows: inout [Window], _ sun: Vector, _ toSun: Vector, _ tree: TriangleTree, _ looks: [Look],
        _ textures: [Texture]
    ) -> [SunnySpot] {
        guard sun != .zero else { return [] }
        let beams = windows.map { $0.area * max(dot($0.normal, toSun), 0) }
        let all = beams.reduce(0, +)
        guard all > 1e-3 else { return [] }
        let count = 8192
        var spots: [SunnySpot] = []
        withUnsafeTemporaryAllocation(of: Int32.self, capacity: 2 * TriangleTree.depth) { stack in
            guard let base = stack.baseAddress else { return }
            for (index, beam) in beams.enumerated() where beam / all > 1e-3 {
                let window = windows[index]
                let own = max(Int((beam / all * Float(count)).rounded()), 1)
                windows[index].sunShare = Float(own) / Float(count)
                var dice = Dice(index, 7, 0)
                for number in 0..<own {
                    dice = Dice(index, 7, number)
                    let luck = dice.pair()
                    var point = window.corner + window.across * luck.x + window.up * luck.y
                    var light = tree.passes(point, toSun, .infinity, without: -1, base)
                    while light > 0 {
                        guard let hit = tree.hit(point, -toSun, base) else { break }
                        let triangle = tree.triangles[hit.triangle]
                        point -= toSun * (hit.distance + 1e-3)
                        if triangle.isClear {
                            light *= 0.94
                            continue
                        }
                        var normal = unit(cross(triangle.edge1, triangle.edge2))
                        if dot(normal, toSun) < 0 { normal = -normal }
                        let facing = dot(normal, toSun)
                        let look = looks[Int(triangle.look)]
                        guard triangle.isIndoors, !look.isMetal, look.glow == .zero, facing > 1e-3 else {
                            break
                        }
                        var color = look.color
                        if look.texture >= 0 {
                            let w: Float = 1 - hit.u - hit.v
                            var place: SIMD2<Float> = triangle.places.0 * w
                            place += triangle.places.1 * hit.u
                            place += triangle.places.2 * hit.v
                            color = textures[Int(look.texture)].color(at: place)
                        }
                        let share = windows[index].sunShare
                        let strength: Float = light * beam / share
                        let power: Vector = color * sun * strength
                        let start: Vector = point + toSun * 1e-3
                        spots.append(
                            SunnySpot(
                                point: start + normal * 2e-4, normal: normal, power: power,
                                density: share * facing / beam))
                        break
                    }
                }
            }
        }
        // Some of the sun ends on a sill or a blind outside.
        let scale = Float(spots.count) / Float(count)
        return spots.map {
            SunnySpot(point: $0.point, normal: $0.normal, power: $0.power * scale, density: $0.density)
        }
    }

    private static func isAt(_ eye: SIMD3<Double>, _ mesh: MeshData) -> Bool {
        guard let first = mesh.positions.first else { return false }
        let low = SIMD3<Double>(mesh.positions.reduce(first) { pointwiseMin($0, $1) })
        let high = SIMD3<Double>(mesh.positions.reduce(first) { pointwiseMax($0, $1) })
        let away = pointwiseMax(pointwiseMax(low - eye, eye - high), .zero)
        return (away * away).sum() < 0.9 * 0.9
    }

    private static func strips(
        _ mesh: MeshData, _ tint: Tint
    ) -> [(corner: Vector, edge1: Vector, edge2: Vector, normal: Vector, power: Vector)] {
        var all: [(corner: Vector, edge1: Vector, edge2: Vector, normal: Vector, area: Float)] = []
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
            let corners = (0..<3).map { mesh.positions[Int(mesh.indices[start + $0])] }
            let (edge1, edge2) = (corners[1] - corners[0], corners[2] - corners[0])
            let turned = cross(edge1, edge2)
            all.append((corners[0], edge1, edge2, unit(turned), dot(turned, turned).squareRoot() / 2))
        }
        // It is as high as the gap it shines through.
        let heights = mesh.positions.map(\.y)
        let height = max((heights.max() ?? 0) - (heights.min() ?? 0), 0.01)
        let color = Vector(tint).evened * Float(HomeLight.strip) / height
        return all.map { ($0.corner, $0.edge1, $0.edge2, $0.normal, color * $0.area) }
    }

    private static func windows(of floor: Floor) -> [Window] {
        let facades = floor.facades()
        return floor.walls.flatMap { wall -> [Window] in
            guard let side = facades[wall.id] else { return [] }
            let holes =
                wall.kind == .open
                ? [(0...wall.length, 0...wall.height)]
                : wall.openings.filter { $0.kind != .door || $0.shownStyle.leaf.isGlazed }.map {
                    ($0.range, $0.sill...$0.sill + $0.height)
                }
            let normal = wall.normal(side)
            return holes.map { range, heights in
                let start = wall.start + wall.direction * range.lowerBound
                let size = (
                    x: range.upperBound - range.lowerBound, y: heights.upperBound - heights.lowerBound
                )
                return Window(
                    corner: Vector(SIMD3(start.x, floor.elevation + heights.lowerBound, start.y)),
                    across: Vector(SIMD3(wall.direction.x, 0, wall.direction.y) * size.x),
                    up: Vector(0, Float(size.y), 0), normal: Vector(SIMD3(normal.x, 0, normal.y)),
                    area: Float(size.x * size.y))
            }
        }
    }
}

extension Opening.Style.Leaf {
    fileprivate var isGlazed: Bool {
        switch self {
        case .glass, .grid, .glassAbove: true
        case .flat, .grooved, .panels: false
        }
    }
}

private struct Builder {
    var triangles: [Triangle] = []
    var looks: [Look] = []
    var textures: [Texture] = []
    private var known: [Covering: Int32] = [:]

    mutating func look(of covering: Covering) -> Look {
        if let index = known[covering] { return Look(covering, texture: index) }
        var index: Int32 = -1
        if let texture = CoveringTexture(covering) {
            index = Int32(textures.count)
            textures.append(Texture(texture.picture))
        }
        known[covering] = index
        return Look(covering, texture: index)
    }

    mutating func add(_ mesh: MeshData, _ look: Look, isClear: Bool, lamp: Int32, isIndoors: Bool) {
        let index = Int32(looks.count)
        looks.append(look)
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
            let (a, b, c) = (
                Int(mesh.indices[start]), Int(mesh.indices[start + 1]), Int(mesh.indices[start + 2])
            )
            let corner = mesh.positions[a]
            let (edge1, edge2) = (mesh.positions[b] - corner, mesh.positions[c] - corner)
            let turned = cross(edge1, edge2)
            guard dot(turned, turned) > 1e-16 else { continue }
            triangles.append(
                Triangle(
                    corner: corner, edge1: edge1, edge2: edge2,
                    normals: (mesh.normals[a], mesh.normals[b], mesh.normals[c]),
                    places: (
                        mesh.textureCoordinates[a], mesh.textureCoordinates[b], mesh.textureCoordinates[c]
                    ), look: index, lamp: lamp, isClear: isClear, isIndoors: isIndoors))
        }
    }
}
