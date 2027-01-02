import AVFoundation
import CoreVideo
import Metal
import RealityKit
import SDCore
import SDParametric
import SDPhoto
import UIKit

/// Films a ``Tour`` of the home, as the walkthrough shows it.
@MainActor
public final class TourFilm {
    public enum Failure: Error {
        case noGraphics, noPicture, notWritten
    }

    private static let framesPerSecond: Int32 = 30
    private let (width, height): (Int, Int)
    private let home = HomeRenderer(.walkingThrough)
    private let renderer: RealityRenderer
    private let textures: CVMetalTextureCache
    private let project: Project
    private let light: LightSetting

    /// - Parameter height: of the picture, which is 16 to 9.
    public init(_ project: Project, light: LightSetting, height: Int = 1080) async throws {
        (self.project, self.light) = (project, light)
        // Video needs even numbers.
        (self.height, width) = (height / 2 * 2, height * 16 / 9 / 2 * 2)
        renderer = try RealityRenderer()
        var cache: CVMetalTextureCache?
        guard let device = MTLCreateSystemDefaultDevice(),
            CVMetalTextureCacheCreate(nil, nil, device, nil, &cache) == kCVReturnSuccess, let cache
        else { throw Failure.noGraphics }
        textures = cache

        // In a film nothing may appear later than the rest.
        let wells = StairWell.all(in: project.building, project.items)
        let parts = HomeScene.parts(
            for: project.building, surfaces: project.surfaces, wells: wells, isLitByRoom: true)
        for covering in Set(parts.compactMap(\.covering)) where CoveringTexture.size(of: covering) != nil {
            try Task.checkCancellation()
            _ = await CoveringTextures.shared.texture(covering)
        }
        await home.getReady()
        home.show(project.building, project.items, surfaces: project.surfaces)
        renderer.entities.append(home.root)
        renderer.activeCamera = home.eye
        let sky = Sky(project.building.sun(at: light.date, in: light.zone)).colors
        renderer.cameraSettings.colorBackground = .color(
            UIColor(sky.top.mixed(with: sky.horizon, 0.6)).cgColor)
    }

    /// Takes about as long as the film or longer.
    public func write(_ tour: Tour, to url: URL, onProgress: (Double) -> Void) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: width * height * 7],
                AVVideoColorPropertiesKey: [
                    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
                ],
            ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferMetalCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.notWritten }
        writer.startSession(atSourceTime: .zero)
        do {
            try await film(tour, writer, input, adaptor, onProgress)
        } catch {
            writer.cancelWriting()
            throw error
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.notWritten }
    }

    private func film(
        _ tour: Tour, _ writer: AVAssetWriter, _ input: AVAssetWriterInput,
        _ adaptor: AVAssetWriterInputPixelBufferAdaptor, _ onProgress: (Double) -> Void
    ) async throws {
        let count = Int((tour.duration * Double(Self.framesPerSecond)).rounded())
        var room: Room.ID?
        var title: Title?
        for frame in 0..<count {
            try Task.checkCancellation()
            let seconds = Double(frame) / Double(Self.framesPerSecond)
            guard let (shot, view) = tour.view(at: seconds), let pool = adaptor.pixelBufferPool else {
                throw Failure.notWritten
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw Failure.noPicture }
            home.look(from: view.eye, heading: view.heading, pitch: view.pitch, fieldOfView: view.fieldOfView)
            if room != shot.room {
                room = shot.room
                title = Title(shot.name, height: height)
                home.light(light, in: shot.room, at: view.eye, isSudden: true)
                // The first pictures of a room may still lack shadows or light.
                for _ in 0..<3 { try await draw(on: buffer) }
            }
            try await draw(on: buffer)
            let time = seconds.truncatingRemainder(dividingBy: tour.secondsPerShot)
            title?.draw(on: buffer, opacity: min(time / 0.5, (3 - time) / 0.5, 1))
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? Failure.notWritten }
                try await Task.sleep(for: .milliseconds(4))
            }
            let stamp = CMTime(value: CMTimeValue(frame), timescale: Self.framesPerSecond)
            guard adaptor.append(buffer, withPresentationTime: stamp) else {
                throw writer.error ?? Failure.notWritten
            }
            if frame.isMultiple(of: 10) { onProgress(Double(frame) / Double(count)) }
        }
    }

    private func draw(on buffer: CVPixelBuffer) async throws {
        var reference: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(
            nil, textures, buffer, nil, .bgra8Unorm, width, height, 0, &reference)
        guard let reference, let texture = CVMetalTextureGetTexture(reference) else {
            throw Failure.noPicture
        }
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            do {
                try renderer.updateAndRender(
                    deltaTime: 1 / Double(Self.framesPerSecond), cameraOutput: output,
                    onComplete: { _ in done.resume() })
            } catch {
                done.resume(throwing: error)
            }
        }
        // The texture has to live until the picture is done.
        withExtendedLifetime(reference) {}
    }

    /// The name of a room in the corner of the picture.
    private struct Title {
        private let image: CGImage
        private let place: CGRect

        init?(_ name: String, height: Int) {
            let size = CGFloat(height) / 24
            let shadow = NSShadow()
            shadow.shadowBlurRadius = size / 4
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.6)
            let text = NSAttributedString(
                string: name,
                attributes: [
                    .font: UIFont.systemFont(ofSize: size, weight: .semibold),
                    .foregroundColor: UIColor.white, .shadow: shadow,
                ])
            let bounds = text.size()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let area = CGSize(width: bounds.width + size, height: bounds.height + size)
            let drawn = UIGraphicsImageRenderer(size: area, format: format).image { _ in
                text.draw(at: CGPoint(x: size / 2, y: size / 2))
            }
            guard let image = drawn.cgImage else { return nil }
            self.image = image
            // Core Graphics counts from the bottom.
            place = CGRect(origin: CGPoint(x: size, y: size), size: area)
        }

        func draw(on buffer: CVPixelBuffer, opacity: Double) {
            guard opacity > 0 else { return }
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let context = CGContext(
                    data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer),
                    height: CVPixelBufferGetHeight(buffer), bitsPerComponent: 8,
                    bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space, bitmapInfo: info)
            else { return }
            context.setAlpha(opacity)
            context.draw(image, in: place)
        }
    }
}
