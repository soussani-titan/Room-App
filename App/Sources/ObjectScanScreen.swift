import SDCapture
import SDCatalog
import SDUIKit
import SwiftUI

extension EnvironmentValues {
    /// Set where the camera already runs. Two of them don't work at once.
    @Entry var cameraIsBusy = false
}

#if targetEnvironment(simulator)
    /// The Simulator has no camera, and the frameworks for this are missing there.
    struct ObjectScanScreen: View {
        static let isSupported = false
        let onDone: (OwnPiece) -> Void
        var body: some View { EmptyView() }
    }
#else
    import RealityKit

    /// Walk around a piece of furniture with the camera, and get a 3D model of it.
    struct ObjectScanScreen: View {
        static var isSupported: Bool { ObjectScan.isSupported }
        let onDone: (OwnPiece) -> Void
        @State private var scan = ObjectScan()
        @State private var attempt = 0
        @State private var aimsBadly = false
        @Environment(\.dismiss) private var dismiss
        @Environment(\.accessibilityReduceTransparency) private var isOpaque

        var body: some View {
            Group {
                switch scan.phase {
                case .taking:
                    ZStack {
                        Color.black.ignoresSafeArea()
                        if let session = scan.session {
                            ObjectCaptureView(session: session).ignoresSafeArea()
                            controls(session)
                        }
                    }
                    .overlay(alignment: .topLeading) { closeButton.padding() }
                case .building(let share):
                    VStack(spacing: 20) {
                        ProgressView(value: share) { Text("Building the Model…").font(.headline) }
                        Text("This takes a few minutes. Keep the app open.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button("Cancel", role: .cancel) { dismiss() }.buttonStyle(.bordered)
                    }
                    .multilineTextAlignment(.center)
                    .padding(40)
                    .frame(maxWidth: 500)
                case .finished(let model):
                    ImportModelScreen(scanned: model, onDone: onDone)
                case .failed(let failure):
                    ContentUnavailableView {
                        Label("That Didn't Work", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(Self.advice(failure))
                    } actions: {
                        Button("Try Again") {
                            scan.cleanUp()
                            scan = ObjectScan()
                            attempt += 1
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Close") { dismiss() }
                    }
                }
            }
            .task(id: attempt) { await scan.run() }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                scan.cancel()
                scan.cleanUp()
            }
            .interactiveDismissDisabled()
        }

        private var closeButton: some View {
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
        }

        // MARK: Taking pictures

        private func controls(_ session: ObjectCaptureSession) -> some View {
            VStack(spacing: 12) {
                Text(advice(session)).font(.headline).multilineTextAlignment(.center)
                buttons(session).controlSize(.large)
            }
            .padding(16)
            .background(
                isOpaque ? AnyShapeStyle(.background) : AnyShapeStyle(.regularMaterial),
                in: .rect(cornerRadius: 24)
            )
            .padding()
            .frame(maxWidth: 500)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }

        @ViewBuilder private func buttons(_ session: ObjectCaptureSession) -> some View {
            switch session.state {
            case .ready:
                Button("Choose This Piece") { aimsBadly = !session.startDetecting() }
                    .buttonStyle(.borderedProminent)
            case .detecting:
                HStack {
                    Button("Back") { session.resetDetection() }.buttonStyle(.bordered)
                    Button("Start") { session.startCapturing() }.buttonStyle(.borderedProminent)
                }
            case .capturing:
                HStack {
                    if session.userCompletedScanPass {
                        Button("Another Round") { session.beginNewScanPass() }.buttonStyle(.bordered)
                    }
                    // With fewer pictures there is nothing to build a model from.
                    Button("Done") { session.finish() }
                        .buttonStyle(.borderedProminent)
                        .disabled(session.numberOfShotsTaken < 20)
                }
            default: ProgressView()
            }
        }

        private func advice(_ session: ObjectCaptureSession) -> LocalizedStringKey {
            let feedback = session.feedback
            switch session.state {
            case .ready:
                return aimsBadly
                    ? "Point at the floor where it stands, and try again"
                    : "Point at a piece of furniture that you can walk around"
            case .detecting: return "Drag the box until the whole piece is in it"
            case .capturing:
                if feedback.contains(.environmentTooDark) { return "Too dark. Turn on a light" }
                if feedback.contains(.movingTooFast) { return "Move more slowly" }
                if feedback.contains(.objectTooClose) { return "Step back a little" }
                if feedback.contains(.objectTooFar) { return "Go closer" }
                if feedback.contains(.outOfFieldOfView) { return "Point at the piece" }
                if session.userCompletedScanPass {
                    return "All around. Another round from higher up shows the top better"
                }
                return "Walk around it slowly. \(session.numberOfShotsTaken) pictures"
            case .finishing, .completed: return "Saving the pictures"
            default: return "Starting the camera"
            }
        }

        private static func advice(_ failure: ObjectScan.Failure) -> LocalizedStringKey {
            switch failure {
            case .space: "There is not enough free space on the phone for the pictures."
            case .tracking: "The phone lost its position. Try again with more light, and move slowly."
            case .building:
                "The pictures don't fit together. Glass, mirrors and plain shiny surfaces often don't work. Try again with more light and more pictures."
            case .other: "The camera could not take the pictures. Close other apps and try again."
            }
        }
    }
#endif
