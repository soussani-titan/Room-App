import RealityKit
import SDCore
import SwiftUI

/// A synthetic furnished home that measures sustained frame rate.
public struct StressSceneView: View {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case entities, instanced
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .entities: "400 separate items"
            case .instanced: "2,000 instanced items"
            }
        }
    }

    private let mode: Mode
    private let duration: Double
    private let onFinish: (FrameStats?) -> Void
    @State private var recorder = FrameRecorder()

    public init(mode: Mode, duration: Double = 8, onFinish: @escaping (FrameStats?) -> Void) {
        self.mode = mode
        self.duration = duration
        self.onFinish = onFinish
    }

    public var body: some View {
        RealityView { content in
            content.camera = .virtual
            let camera = PerspectiveCamera()
            content.add(camera)
            content.add(Self.makeLight())
            do {
                content.add(try Self.makeItems(mode))
            } catch {
                onFinish(nil)
                return
            }
            let recorder = recorder
            let duration = duration
            let onFinish = onFinish
            recorder.subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                MainActor.assumeIsolated {
                    recorder.record(event.deltaTime)
                    let angle = Float(recorder.elapsed) * 0.5
                    camera.look(at: .zero, from: [9 * cos(angle), 6, 9 * sin(angle)], relativeTo: nil)
                    if recorder.elapsed >= duration, !recorder.isFinished {
                        recorder.isFinished = true
                        onFinish(FrameStats(durations: recorder.durations))
                    }
                }
            }
        }
    }

    private static func makeLight() -> DirectionalLight {
        let light = DirectionalLight()
        light.light.intensity = 3000
        light.shadow = DirectionalLightComponent.Shadow(maximumDistance: 25, depthBias: 2)
        light.look(at: .zero, from: [4, 8, 3], relativeTo: nil)
        return light
    }

    /// Twenty distinct meshes, like a home with twenty kinds of furniture.
    private static func makeItems(_ mode: Mode) throws -> Entity {
        let root = Entity()
        let kinds = 20
        let copies = mode == .entities ? 20 : 100
        for kind in 0..<kinds {
            let size = 0.15 + Float(kind) * 0.01
            let mesh: MeshResource =
                kind.isMultiple(of: 2)
                ? .generateSphere(radius: size / 2) : .generateBox(size: size, cornerRadius: size / 8)
            let material = SimpleMaterial(
                color: UIColor(
                    hue: CGFloat(kind) / CGFloat(kinds), saturation: 0.4, brightness: 0.9, alpha: 1),
                roughness: 0.5, isMetallic: false)
            let positions = (0..<copies).map { position(kind: kind, copy: $0, copies: copies) }
            switch mode {
            case .entities:
                for position in positions {
                    let item = ModelEntity(mesh: mesh, materials: [material])
                    item.position = position
                    root.addChild(item)
                }
            case .instanced:
                let data = try LowLevelInstanceData(instanceCount: copies)
                data.withMutableTransforms { transforms in
                    for (index, position) in positions.enumerated() {
                        transforms[index] = Transform(translation: position).matrix
                    }
                }
                let group = ModelEntity(mesh: mesh, materials: [material])
                group.components.set(try MeshInstancesComponent(mesh: mesh, instances: data))
                root.addChild(group)
            }
        }
        return root
    }

    private static func position(kind: Int, copy: Int, copies: Int) -> SIMD3<Float> {
        let index = Float(copy * 20 + kind)
        let total = Float(copies * 20)
        let radius = 6 * (index / total).squareRoot()
        let angle = index * 2.399_963
        return [radius * cos(angle), Float(kind % 4) * 0.4, radius * sin(angle)]
    }
}

@MainActor
private final class FrameRecorder {
    var subscription: EventSubscription?
    var isFinished = false
    private(set) var elapsed = 0.0
    private(set) var durations: [Double] = []

    func record(_ delta: Double) {
        elapsed += delta
        // The first second includes shader compilation and loading.
        if elapsed > 1 { durations.append(delta) }
    }
}
