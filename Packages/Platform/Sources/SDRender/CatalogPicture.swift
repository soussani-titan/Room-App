import CoreGraphics
import ImageIO
import SDCatalog
import SDCore
import SDParametric
import SwiftUI
import UniformTypeIdentifiers

/// Draws catalog pictures once and keeps them, in memory and in the caches folder.
actor CatalogPictures {
    static let shared = CatalogPictures()

    private var images: [String: CGImage] = [:]
    private var running: [String: Task<CGImage?, Never>] = [:]
    private let folder: URL

    private init() {
        // Another version of the app may draw things differently.
        let version = Bundle.main.object(forInfoDictionaryKey: "SDCommitSHA") as? String ?? "local"
        let root = URL.cachesDirectory.appending(path: "CatalogPictures", directoryHint: .isDirectory)
        folder = root.appending(path: version, directoryHint: .isDirectory)
        let files = FileManager.default
        for old in (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where old.lastPathComponent != version {
            try? files.removeItem(at: old)
        }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func image(of item: CatalogItem, side: Int) async -> CGImage? {
        let key = "\(item.id)-\(side)"
        if let image = images[key] { return image }
        if let task = running[key] { return await task.value }
        let file = folder.appending(path: "\(key).png")
        let task = Task.detached(priority: .userInitiated) { () -> CGImage? in
            if let image = Self.read(file) { return image }
            let image = Self.draw(item, side: side)
            if let image { Self.write(image, to: file) }
            return image
        }
        running[key] = task
        let image = await task.value
        running[key] = nil
        images[key] = image
        return image
    }

    private static func draw(_ item: CatalogItem, side: Int) -> CGImage? {
        let portrait = Portrait(camera: .fitting(item.mount), side: side, hasShadow: item.mount == .floor)
        return portrait.draw(
            FurnitureMesher.parts(item.shape, size: item.size), size: item.size, finishes: item.finishes
        ).image
    }

    private static func read(_ file: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func write(_ image: CGImage, to file: URL) {
        guard
            let target = CGImageDestinationCreateWithURL(
                file as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(target, image, nil)
        CGImageDestinationFinalize(target)
    }
}

extension Picture {
    var image: CGImage? {
        guard let data = CGDataProvider(data: Data(pixels) as CFData),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// A picture of a catalog item, drawn in the background.
public struct CatalogPicture: View {
    private let item: CatalogItem
    private let side: Int
    @State private var image: CGImage?

    /// - Parameter side: in pixels.
    public init(_ item: CatalogItem, side: Int = 256) {
        self.item = item
        self.side = side
    }

    public var body: some View {
        ZStack {
            Color.clear
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: item.id) { image = await CatalogPictures.shared.image(of: item, side: side) }
        .accessibilityHidden(true)
    }
}
