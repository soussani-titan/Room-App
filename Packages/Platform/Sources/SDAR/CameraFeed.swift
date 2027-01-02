#if !targetEnvironment(simulator)
    import ARKit
    import AVFoundation
    import Synchronization
    import UIKit

    /// The camera picture, drawn without RealityKit.
    ///
    /// On some phones RealityKit's own picture stays black after another 3D view or a scan was open,
    /// while tracking goes on as usual. Apple knows about it and has no fix. This view lies behind
    /// RealityKit's and takes over when that happens.
    @MainActor
    final class CameraFeed: UIView {
        private let picture = AVSampleBufferDisplayLayer()
        /// Takes pictures straight from ARKit, on whatever thread they come.
        let input: Input

        final class Input: @unchecked Sendable {
            private let renderer: AVSampleBufferVideoRenderer
            private let isOn = Mutex(false)

            init(_ renderer: AVSampleBufferVideoRenderer) { self.renderer = renderer }

            func turn(on: Bool) { isOn.withLock { $0 = on } }

            func show(_ image: CVPixelBuffer, at time: TimeInterval) {
                guard isOn.withLock({ $0 }) else { return }
                if renderer.status == .failed { renderer.flush() }
                guard let format = try? CMVideoFormatDescription(imageBuffer: image),
                    let sample = try? CMSampleBuffer(
                        imageBuffer: image, formatDescription: format,
                        sampleTiming: CMSampleTimingInfo(
                            duration: .invalid,
                            presentationTimeStamp: CMTime(seconds: time, preferredTimescale: 1_000_000),
                            decodeTimeStamp: .invalid))
                else { return }
                // Now, not when a clock says so.
                if sample.sampleAttachments.count > 0 {
                    sample.sampleAttachments[0][.displayImmediately] = true
                }
                renderer.enqueue(sample)
            }
        }

        init() {
            input = Input(picture.sampleBufferRenderer)
            super.init(frame: .zero)
            backgroundColor = .black
            picture.videoGravity = .resizeAspectFill
            layer.addSublayer(picture)
            clipsToBounds = true
            isHidden = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        var isOn: Bool {
            get { !isHidden }
            set {
                isHidden = !newValue
                input.turn(on: newValue)
            }
        }

        /// How much of it shows, from the left.
        var share = 1.0 {
            didSet { if share != oldValue { cut() } }
        }

        private func cut() {
            guard share < 1 else {
                layer.mask = nil
                return
            }
            let mask = layer.mask ?? CALayer()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            mask.backgroundColor = UIColor.black.cgColor
            mask.frame = CGRect(x: 0, y: 0, width: bounds.width * share, height: bounds.height)
            layer.mask = mask
            CATransaction.commit()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            cut()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            // The sensor lies on its side in an upright phone.
            let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
            let turn: Double =
                switch orientation {
                case .landscapeRight: 0
                case .landscapeLeft: .pi
                case .portraitUpsideDown: -.pi / 2
                default: .pi / 2
                }
            let size =
                orientation.isLandscape ? bounds.size : CGSize(width: bounds.height, height: bounds.width)
            picture.bounds = CGRect(origin: .zero, size: size)
            picture.position = CGPoint(x: bounds.midX, y: bounds.midY)
            picture.setAffineTransform(CGAffineTransform(rotationAngle: turn))
            CATransaction.commit()
        }
    }

    /// Tells whether RealityKit shows the camera picture or just black.
    enum PictureCheck {
        private static let (columns, rows) = (24, 32)
        private static let dark = 18

        /// Share of the camera's picture that is almost black.
        static func darkness(of image: CVPixelBuffer) -> Double {
            CVPixelBufferLockBaseAddress(image, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return 1 }
            let width = CVPixelBufferGetWidthOfPlane(image, 0)
            let height = CVPixelBufferGetHeightOfPlane(image, 0)
            let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
            var count = 0
            for row in 0..<rows {
                for column in 0..<columns {
                    let place = (row * height / rows) * stride + column * width / columns
                    if base.load(fromByteOffset: place, as: UInt8.self) < UInt8(dark) { count += 1 }
                }
            }
            return Double(count) / Double(rows * columns)
        }

        /// Share of a picture of the screen that is almost black.
        static func darkness(of image: UIImage) -> Double? {
            guard let image = image.cgImage else { return nil }
            var pixels = [UInt8](repeating: 0, count: rows * columns * 4)
            let isDrawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
                guard
                    let context = CGContext(
                        data: bytes.baseAddress, width: columns, height: rows, bitsPerComponent: 8,
                        bytesPerRow: columns * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: rows))
                return true
            }
            guard isDrawn else { return nil }
            let count = stride(from: 0, to: pixels.count, by: 4).count { place in
                pixels[place..<place + 3].allSatisfy { Int($0) < dark }
            }
            return Double(count) / Double(rows * columns)
        }

        static func isBlack(screen: Double, camera: Double) -> Bool {
            screen > 0.5 && camera < 0.25 && screen - camera > 0.4
        }
    }
#endif
