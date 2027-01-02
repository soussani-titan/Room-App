import CoreGraphics
import RealityKit
import SDCore
import SDParametric
import UIKit

/// The sun, the lamps and the light around in every room, for someone who walks through the home.
///
/// RealityKit gives all things the same light from around. A room without windows would be as
/// bright as a balcony, so every room has a light of its own here.
@MainActor
final class LightRig {
    let root = Entity()
    private let sun = DirectionalLight()
    /// Keeps the sun from getting in where walls and ceilings meet.
    private var slabs: ModelEntity?
    /// The light around for each room. Nil is outdoors.
    private var rooms: [Room.ID?: Entity] = [:]
    private var lamps: [Lamp.ID: Entity] = [:]
    /// Bulbs in rooms without a lamp.
    private var bulbs: [Lamp.ID: ModelEntity] = [:]
    private var pictures: (day: EnvironmentResource, lamps: EnvironmentResource)?

    private var home: HomeLight?
    private var building: Building?
    private var target: LightScene?
    private var shown = Shown()
    private var isSettled = true

    /// What is on screen now. It follows the target slowly, like eyes do.
    private struct Shown {
        var sun = 0.0
        var rooms: [Room.ID?: LightScene.Ambient] = [:]
        var lamps: [Lamp.ID: Double] = [:]
    }

    private var loading: Task<Void, Never>?

    init() {
        root.addChild(sun)
        loading = Task { [weak self] in
            guard let day = Self.picture(tint: [0.97, 0.99, 1]),
                let lamps = Self.picture(tint: [1, 0.86, 0.68]),
                let first = try? await EnvironmentResource(equirectangular: day, withName: nil),
                let second = try? await EnvironmentResource(equirectangular: lamps, withName: nil)
            else { return }
            self?.pictures = (first, second)
            self?.apply()
        }
    }

    func getReady() async { await loading?.value }

    /// The entity whose light falls on everything in a room.
    func light(in room: Room.ID?) -> Entity {
        if let entity = rooms[room] { return entity }
        let entity = Entity()
        root.addChild(entity)
        rooms[room] = entity
        return entity
    }

    func show(_ building: Building, _ items: [PlacedItem], _ surfaces: [RoomSurfaces]) {
        let home = HomeLight(building, items, surfaces)
        guard home != self.home || building != self.building else { return }
        self.home = home
        self.building = building
        for entity in lamps.values { entity.removeFromParent() }
        for entity in bulbs.values { entity.removeFromParent() }
        lamps = [:]
        bulbs = [:]
        shown.lamps = [:]
        for lamp in home.lamps where lamp.isStandIn {
            let bulb = ModelEntity(mesh: .generateSphere(radius: 0.045))
            bulb.position = SIMD3<Float>(lamp.position)
            let cord = ModelEntity(
                mesh: .generateCylinder(height: 0.22, radius: 0.004),
                materials: [UnlitMaterial(color: .darkGray)])
            cord.position.y = 0.15
            bulb.addChild(cord)
            root.addChild(bulb)
            bulbs[lamp.id] = bulb
        }
    }

    private func cover(_ building: Building) {
        slabs?.removeFromParent()
        slabs = nil
        guard let mesh = try? HomeRenderer.resource(HomeOverlay.slabs(of: building), name: "slabs") else {
            return
        }
        let entity = ModelEntity(mesh: mesh, materials: [ScenePart.Role.exteriorWall.finish.rendered])
        entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light(in: nil)))
        root.addChild(entity)
        slabs = entity
    }

    /// - Parameter isSudden: without the time eyes take to get used to it.
    /// - Returns: what the sky looks like.
    @discardableResult
    func light(
        _ setting: LightSetting, in room: Room.ID?, at eye: SIMD3<Double>, isSudden: Bool
    ) -> LightScene? {
        guard let home, let building else { return nil }
        let scene = LightScene(home, building, setting, in: room, at: eye)
        let wasLit = target?.lampsOn
        target = scene
        aim(scene, at: building)
        if scene.lampsOn != wasLit {
            for bulb in bulbs.values {
                bulb.model?.materials = [UnlitMaterial(color: scene.lampsOn ? .white : .lightGray)]
            }
        }
        if isSudden {
            shown.sun = scene.sun
            shown.lamps = scene.lamps
            for room in rooms.keys { shown.rooms[room] = ambient(room, in: scene) }
        }
        isSettled = false
        apply()
        return scene
    }

    func step(_ seconds: Double) {
        guard !isSettled, let target else { return }
        let share = 1 - exp(-min(seconds, 0.1) * 5)
        var farthest = 0.0
        /// - Parameter scale: what counts as a full step.
        func follow(_ value: Double, _ goal: Double, scale: Double) -> Double {
            farthest = max(farthest, abs(goal - value) / scale)
            return value + (goal - value) * share
        }
        shown.sun = follow(shown.sun, target.sun, scale: LightScene.white)
        for room in rooms.keys {
            guard let goal = ambient(room, in: target) else { continue }
            let now = shown.rooms[room] ?? goal
            shown.rooms[room] = .init(
                level: follow(now.level, goal.level, scale: 1),
                warmth: follow(now.warmth, goal.warmth, scale: 1))
        }
        for id in Set(shown.lamps.keys).union(target.lamps.keys) {
            let goal = target.lamps[id] ?? 0
            let value = follow(shown.lamps[id] ?? 0, goal, scale: 4 * .pi * LightScene.white)
            shown.lamps[id] = goal == 0 && value < 20 ? nil : value
        }
        isSettled = farthest < 0.002
        apply()
    }

    private func ambient(_ room: Room.ID?, in scene: LightScene) -> LightScene.Ambient? {
        room.map { scene.rooms[$0] } ?? scene.outdoors
    }

    private func aim(_ scene: LightScene, at building: Building) {
        let corners = building.floors.flatMap { floor in
            floor.walls.flatMap { wall in
                [wall.start, wall.end].flatMap { point -> [SIMD3<Double>] in
                    [
                        [point.x, floor.elevation, point.y],
                        [point.x, floor.elevation + wall.height, point.y],
                    ]
                }
            }
        }
        guard let first = corners.first, scene.sunDirection.y > 0 else { return }
        let (low, high) = (corners.reduce(first, pointwiseMin), corners.reduce(first, pointwiseMax))
        let middle = SIMD3<Float>((low + high) / 2)
        let size = Float((((high - low) * (high - low)).sum()).squareRoot()) + 1
        sun.look(at: middle, from: middle + SIMD3<Float>(scene.sunDirection) * size, relativeTo: nil)
        let bothSides: MaterialParameterTypes.FaceCulling = .none
        // Fitted to the home, not to what the camera sees, so edges don't crawl while one looks around.
        sun.shadow = DirectionalLightComponent.Shadow(
            shadowProjection: .fixed(zNear: 0.1, zFar: 2 * size, orthographicScale: size), depthBias: 1,
            cullMode: bothSides)
        sun.light.color = UIColor(scene.sunTint)
    }

    private func apply() {
        sun.light.intensity = Float(shown.sun)
        sun.isEnabled = shown.sun > 1
        for (id, lumens) in shown.lamps {
            let entity = lamps[id] ?? make(id)
            if var spot = entity?.components[SpotLightComponent.self] {
                spot.intensity = Float(lumens)
                entity?.components.set(spot)
            } else if var point = entity?.components[PointLightComponent.self] {
                point.intensity = Float(lumens)
                entity?.components.set(point)
            }
        }
        for (id, entity) in lamps where shown.lamps[id] == nil {
            entity.removeFromParent()
            lamps[id] = nil
        }
        guard let pictures else { return }
        for (room, entity) in rooms {
            guard let ambient = shown.rooms[room] else { continue }
            // The pictures are half as bright as they could be, to leave room for windows.
            let level = Float(max(ambient.level, 1e-4)) * 2
            entity.components.set(
                ImageBasedLightComponent(
                    source: .blend(pictures.day, pictures.lamps, Float(ambient.warmth)),
                    intensityExponent: log2(level)))
        }
    }

    private func make(_ id: Lamp.ID) -> Entity? {
        guard let lamp = home?.lamps.first(where: { $0.id == id }) else { return nil }
        // Eyes take most of the yellow away.
        let color = UIColor(lamp.tint.mixed(with: Tint(0xFFFFFF), 0.35))
        let entity = Entity()
        entity.position = SIMD3<Float>(lamp.position)
        if lamp.shinesDown {
            entity.components.set(
                SpotLightComponent(
                    color: color, intensity: 0, innerAngleInDegrees: 50, outerAngleInDegrees: 155,
                    attenuationRadius: 12))
            entity.components.set(SpotLightComponent.Shadow())
            entity.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        } else {
            entity.components.set(PointLightComponent(color: color, intensity: 0, attenuationRadius: 12))
        }
        root.addChild(entity)
        lamps[id] = entity
        return entity
    }

    /// What surrounds someone in a bright room: light walls, a darker floor and a few windows, so that
    /// shiny things have something to reflect.
    private static func picture(tint: SIMD3<Double>) -> CGImage? {
        let (width, height) = (256, 128)
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            // From straight up to straight down.
            let up = cos(Double.pi * (Double(y) + 0.5) / Double(height))
            for x in 0..<width {
                let around = Double(x) / Double(width) * 3
                let isWindow = up > 0.05 && up < 0.5 && abs(around - around.rounded()) < 0.13
                let light = isWindow ? 1 : up > 0 ? 0.47 + 0.05 * up : 0.47 + 0.16 * up
                for channel in 0..<3 {
                    let value = light * tint[channel]
                    let encoded = value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
                    bytes[(y * width + x) * 4 + channel] = UInt8((min(encoded, 1) * 255).rounded())
                }
            }
        }
        guard let data = CGDataProvider(data: Data(bytes) as CFData),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

extension UIColor {
    convenience init(_ tint: Tint) {
        self.init(red: tint.red, green: tint.green, blue: tint.blue, alpha: 1)
    }
}
