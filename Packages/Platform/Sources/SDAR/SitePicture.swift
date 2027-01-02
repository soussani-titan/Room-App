import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import SDCore

/// A photo as the camera took it, in world coordinates.
struct TakenPhoto: Sendable {
    var photo: SitePhoto
    /// A JPEG file with its upper side up.
    let picture: Data
}

/// Reads and writes the picture files of photos.
public enum SitePicture {
    /// Pixels of the longer side. At three metres, a pixel is about 2 mm.
    private static let side = 2400.0

    /// - Parameter turns: quarters to turn the picture clockwise.
    static func jpeg(_ image: CIImage, turns: Int) -> Data? {
        let upright = image.oriented([.up, .right, .down, .left][turns % 4])
        let scale = min(side / max(upright.extent.width, upright.extent.height), 1)
        let small = upright.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let colors = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let quality = CIImageRepresentationOption(
            rawValue: kCGImageDestinationLossyCompressionQuality as String)
        return CIContext().jpegRepresentation(of: small, colorSpace: colors, options: [quality: 0.85])
    }

    /// The picture with at most so many pixels on its longer side.
    public static func load(_ file: URL, side: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
