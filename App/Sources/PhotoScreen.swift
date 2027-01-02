import CoreTransferable
import SDCore
import SDDiagnostics
import SDExport
import SDParametric
import SDPhoto
import SDRender
import SDUIKit
import SwiftUI

/// A picture with real light, taken from where someone stands in the walkthrough. It gets better while
/// one looks at it.
struct PhotoScreen: View {
    /// Where the picture is taken, and when.
    struct Shot: Identifiable {
        let id = UUID()
        let view: Photo.View
        let light: LightSetting
        let room: Room.ID?
    }

    let project: Project
    let shot: Shot
    @Environment(\.dismiss) private var dismiss
    @State private var format = Format.wide
    @State private var quality = Quality.quick
    @State private var job = PhotoJob()

    enum Format: CaseIterable {
        case wide, square, upright

        /// Width by height.
        var shape: Double {
            switch self {
            case .wide: 1.5
            case .square: 1
            case .upright: 2 / 3
            }
        }

        /// From bottom to top, so that a wide picture doesn't pull things apart at its sides.
        var fieldOfView: Double {
            switch self {
            case .wide: 52
            case .square: 60
            case .upright: 68
            }
        }
    }

    enum Quality: CaseIterable {
        case quick, good, best

        /// Pixels of the longer side.
        var side: Double {
            switch self {
            case .quick: 960
            case .good: 1680
            case .best: 2400
            }
        }

        var passes: Int {
            switch self {
            case .quick: 12
            case .good: 32
            case .best: 64
            }
        }
    }

    private struct Request: Equatable {
        let format: Format
        let quality: Quality
    }

    private var name: String {
        project.building.floors.flatMap(\.rooms).first { $0.id == shot.room }?.name ?? project.name
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                picture.frame(maxWidth: .infinity, maxHeight: .infinity)
                controls
            }
            .padding()
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if let file = job.file(named: name), let image = job.image {
                        ShareLink(
                            item: file, preview: SharePreview(name, image: Image(decorative: image, scale: 1))
                        )
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task(id: Request(format: format, quality: quality)) {
            let (width, height) =
                format.shape >= 1
                ? (quality.side, quality.side / format.shape) : (quality.side * format.shape, quality.side)
            var view = shot.view
            view.fieldOfView = format.fieldOfView
            await job.take(
                project, view, shot.light, width: Int(width), height: Int(height), passes: quality.passes)
        }
        .task(id: job.exposure) { await job.develop() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.success, trigger: job.isFinished) { $1 }
    }

    private var picture: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image = job.image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .accessibilityElement()
                    .accessibilityLabel("Photo of \(name)")
                    .accessibilityIdentifier(job.isFinished ? "photo-finished" : "photo")
                    .accessibilityAddTraits(.isImage)
            } else {
                ProgressView().controlSize(.large)
            }
        }
        .aspectRatio(format.shape, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 12))
    }

    private var controls: some View {
        VStack(spacing: 16) {
            // Keeps its place, so that nothing jumps when the picture is done.
            ProgressView(value: job.progress) {
                Text(job.isFinished ? "Done" : "Following the light…")
            } currentValueLabel: {
                if let rest = job.remaining, !job.isFinished {
                    Text(
                        "About \(Duration.seconds(rest), format: .units(allowed: [.minutes, .seconds], width: .wide)) left"
                    )
                }
            }
            .font(.footnote)
            Slider(value: $job.exposure, in: -1.5...1.5, step: 0.1) {
                Text("Brightness")
            } minimumValueLabel: {
                Image(systemName: "sun.min")
            } maximumValueLabel: {
                Image(systemName: "sun.max")
            }
            .disabled(job.image == nil)
            Picker("Shape", selection: $format) {
                Text("Wide").tag(Format.wide)
                Text("Square").tag(Format.square)
                Text("Upright").tag(Format.upright)
            }
            Picker("Quality", selection: $quality) {
                Text("Quick").tag(Quality.quick)
                Text("Good").tag(Quality.good)
                Text("Best").tag(Quality.best)
            }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 480)
    }
}

/// Takes one photo in the background.
@MainActor @Observable
final class PhotoJob {
    private(set) var image: CGImage?
    /// From 0 to 1.
    private(set) var progress = 0.0
    private(set) var isFinished = false
    /// Seconds, once that can be told.
    private(set) var remaining: Double?
    var exposure = 0.0
    private var negative: Negative?

    func take(
        _ project: Project, _ view: Photo.View, _ light: LightSetting, width: Int, height: Int, passes: Int
    ) async {
        (negative, image, progress, isFinished, remaining) = (nil, nil, 0, false, nil)
        let scene = await Self.scene(project, light, view)
        guard !Task.isCancelled else { return }
        let start = ContinuousClock.now
        let result = await Photo(scene, view, width: width, height: height).take(passes: passes) {
            [weak self] progress, soFar in
            await self?.show(progress, soFar, since: start)
        }
        guard let result, !Task.isCancelled else { return }
        await show(1, result, since: start)
        isFinished = true
        let seconds = (ContinuousClock.now - start) / .seconds(1)
        Log.info(
            .render,
            "Photo \(width)x\(height), \(passes) passes, \(scene.triangleCount) triangles in \(seconds.formatted(.number.precision(.fractionLength(1)))) s"
        )
    }

    private func show(_ progress: Double, _ soFar: Negative?, since start: ContinuousClock.Instant) async {
        guard !Task.isCancelled else { return }
        self.progress = progress
        let seconds = (ContinuousClock.now - start) / .seconds(1)
        remaining = seconds > 2 ? max((seconds / progress * (1 - progress)).rounded(), 1) : nil
        guard let soFar else { return }
        negative = soFar
        await develop()
    }

    /// Makes the picture as bright as it should be.
    func develop() async {
        guard let negative else { return }
        let exposure = exposure
        let image = await Self.image(negative, exposure)
        // Someone may have moved the slider on, or asked for another picture.
        if exposure == self.exposure, self.negative != nil { self.image = image }
    }

    func file(named name: String) -> PhotoFile? {
        guard isFinished, let negative else { return nil }
        return PhotoFile(negative: negative, exposure: exposure, name: name)
    }

    @concurrent nonisolated private static func scene(
        _ project: Project, _ light: LightSetting, _ view: Photo.View
    ) async -> PhotoScene {
        PhotoScene.lit(
            project.building, project.items, surfaces: project.surfaces, light: light, eye: view.eye)
    }

    @concurrent nonisolated private static func image(_ negative: Negative, _ exposure: Double) async
        -> CGImage?
    {
        negative.picture(exposure: exposure).image
    }
}

/// A photo as a file, made when it is shared.
struct PhotoFile: Transferable {
    let negative: Negative
    let exposure: Double
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .jpeg) { SentTransferredFile(try $0.write()) }
    }

    private func write() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "Photos", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: ExportFiles.fileName(name) + ".jpg")
        try negative.writeJPEG(to: url, exposure: exposure)
        return url
    }
}

extension Negative {
    nonisolated func writeJPEG(to url: URL, exposure: Double) throws {
        guard let image = picture(exposure: exposure).image,
            let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.92)
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
