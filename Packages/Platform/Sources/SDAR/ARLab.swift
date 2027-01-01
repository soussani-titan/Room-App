#if !targetEnvironment(simulator)
    import ARKit
    import Observation
    import RealityKit
    import SDDiagnostics
    import SwiftUI

    /// Checks relocalization and occlusion in RealityView on our own ARSession.
    @MainActor
    @Observable
    public final class ARLabController {
        public enum Status: Equatable {
            case starting, relocalizing
            case tracking(seconds: Double)
            case timedOut
            case failed(String)
        }

        public private(set) var status = Status.starting
        public private(set) var canPlaceBox = false

        @ObservationIgnored let root = Entity()
        @ObservationIgnored private let arSession = ARSession()
        @ObservationIgnored private let spatial = SpatialTrackingSession()
        private static let timeout = 60.0

        public init() {}

        /// - Parameter worldMap: pass a saved map to test relocalization.
        public func run(worldMap: URL?) async {
            let configuration = ARWorldTrackingConfiguration()
            configuration.planeDetection = [.horizontal, .vertical]
            configuration.environmentTexturing = .automatic
            if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
                configuration.sceneReconstruction = .mesh
            }
            if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
                configuration.frameSemantics.insert(.personSegmentationWithDepth)
            }
            if let worldMap {
                do {
                    let map = try NSKeyedUnarchiver.unarchivedObject(
                        ofClass: ARWorldMap.self, from: Data(contentsOf: worldMap))
                    configuration.initialWorldMap = map
                } catch {
                    status = .failed("The saved map could not be read.")
                    Log.error(.lab, "World map unreadable: \(error)")
                    return
                }
            }
            let missing = await spatial.run(
                .init(tracking: [.camera, .plane], sceneUnderstanding: [.occlusion, .shadow]),
                session: arSession, arConfiguration: configuration)
            if let missing { Log.info(.lab, "Unavailable AR capabilities: \(missing)") }
            arSession.run(configuration, options: [.resetTracking, .removeExistingAnchors])
            await waitForTracking(relocalizing: worldMap != nil)
        }

        public func stop() async {
            await spatial.stop()
            arSession.pause()
        }

        private func waitForTracking(relocalizing: Bool) async {
            status = relocalizing ? .relocalizing : .starting
            let start = Date.now
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(start)
                if case .normal? = arSession.currentFrame?.camera.trackingState {
                    status = .tracking(seconds: elapsed)
                    canPlaceBox = true
                    return
                }
                if elapsed > Self.timeout {
                    status = .timedOut
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }

        /// Puts a bright box 1.5 m ahead of the camera.
        public func placeBox() {
            guard let camera = arSession.currentFrame?.camera else { return }
            var forward = matrix_identity_float4x4
            forward.columns.3.z = -1.5
            let box = ModelEntity(
                mesh: .generateBox(size: 0.3, cornerRadius: 0.02),
                materials: [SimpleMaterial(color: .systemOrange, roughness: 0.4, isMetallic: false)])
            box.position = Transform(matrix: camera.transform * forward).translation
            root.children.removeAll()
            root.addChild(box)
        }
    }

    public struct ARLabView: View {
        private let controller: ARLabController

        public init(controller: ARLabController) { self.controller = controller }

        public var body: some View {
            RealityView { content in
                content.camera = .spatialTracking
                content.add(controller.root)
            }
            .ignoresSafeArea()
        }
    }
#endif
