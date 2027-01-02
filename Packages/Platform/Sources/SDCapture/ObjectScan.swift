#if !targetEnvironment(simulator)
    import Foundation
    import Observation
    import RealityKit
    import SDDiagnostics
    // RealityKit's object capture is only there together with SwiftUI.
    import SwiftUI

    /// Turns pictures of a real piece of furniture, taken while walking around it, into a 3D model.
    ///
    /// Apple's Object Capture does the work: first taking the pictures, then building the model from them,
    /// all on the phone.
    @MainActor
    @Observable
    public final class ObjectScan {
        public enum Phase: Equatable {
            case taking
            /// From 0 to 1.
            case building(Double)
            case finished(URL)
            case failed(Failure)
        }

        public enum Failure: Equatable { case space, tracking, building, other }

        public static var isSupported: Bool {
            ObjectCaptureSession.isSupported && PhotogrammetrySession.isSupported
        }

        public private(set) var phase = Phase.taking
        /// Nil while no pictures are taken. The phone needs its memory for the model then.
        public private(set) var session: ObjectCaptureSession?
        private let folder = URL.temporaryDirectory.appending(path: "ObjectScan-\(UUID().uuidString)")
        private var images: URL { folder.appending(path: "Images", directoryHint: .isDirectory) }
        private var checkpoint: URL { folder.appending(path: "Checkpoint", directoryHint: .isDirectory) }

        public init() {}

        /// Runs until the model is there, or something went wrong.
        public func run() async {
            guard session == nil, phase == .taking else { return }
            do {
                for place in [images, checkpoint] {
                    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
                }
            } catch {
                return fail(.space, error)
            }
            let session = ObjectCaptureSession()
            self.session = session
            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = checkpoint
            session.start(imagesDirectory: images, configuration: configuration)
            for await state in session.stateUpdates {
                if case .failed(let error) = state {
                    self.session = nil
                    // Closing the screen is no failure.
                    if case ObjectCaptureSession.Error.cancelled = error { return }
                    return fail(Self.reason(error), error)
                }
                if state == .completed { break }
            }
            guard !Task.isCancelled, session.state == .completed else { return }
            Log.info(.capture, "Object pictures taken: \(session.numberOfShotsTaken)")
            self.session = nil
            phase = .building(0)
            await build()
        }

        private func build() async {
            let model = folder.appending(path: "Model.usdz")
            do {
                try await Self.build(images, checkpoint, model) { [weak self] share in
                    Task { @MainActor in
                        if case .building = self?.phase { self?.phase = .building(share) }
                    }
                }
                guard !Task.isCancelled else { return }
                phase = .finished(model)
            } catch is CancellationError {
                return
            } catch {
                fail(.building, error)
            }
        }

        @concurrent private static func build(
            _ images: URL, _ checkpoint: URL, _ model: URL, progress: @escaping @Sendable (Double) -> Void
        ) async throws {
            var configuration = PhotogrammetrySession.Configuration()
            configuration.checkpointDirectory = checkpoint
            let session = try PhotogrammetrySession(input: images, configuration: configuration)
            // The phone knows no finer detail than this one.
            try session.process(requests: [.modelFile(url: model, detail: .reduced)])
            for try await output in session.outputs {
                if Task.isCancelled {
                    session.cancel()
                    throw CancellationError()
                }
                switch output {
                case .requestProgress(_, let share): progress(share)
                case .requestError(_, let error): throw error
                case .processingCancelled: throw CancellationError()
                case .processingComplete: return
                default: break
                }
            }
            try Task.checkCancellation()
        }

        public func cancel() {
            session?.cancel()
            session = nil
        }

        /// Deletes the pictures. The model goes with them.
        public func cleanUp() { try? FileManager.default.removeItem(at: folder) }

        private func fail(_ reason: Failure, _ error: any Swift.Error) {
            Log.error(.capture, "Object not scanned: \(error)")
            phase = .failed(reason)
        }

        private static func reason(_ error: any Swift.Error) -> Failure {
            switch error as? ObjectCaptureSession.Error {
            case .insufficientStorage: .space
            case .trackingFailed, .sensorFailed: .tracking
            default: .other
            }
        }
    }
#endif
