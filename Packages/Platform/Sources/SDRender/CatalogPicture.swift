import CoreGraphics
import ImageIO
import SDCatalog
import SDCore
import SDParametric
import SwiftUI
import UniformTypeIdentifiers

/// Draws catalog pictures once and keeps them, in memory and in the caches folder.
///
/// Each takes a processor core for about a tenth of a second. All at once, they would leave nothing for
/// the camera while someone picks furniture in AR, so only two are drawn at a time.
actor CatalogPictures {
    static let shared = CatalogPictures()

    private let images = NSCache<NSString, CGImage>()
    private let folder: URL
    private var drawing = 0
    /// Who waits to draw. The last one goes first: that is what is on screen now.
    private var waiting: [(id: UUID, go: CheckedContinuation<Bool, Never>)] = []

    private init() {
        images.totalCostLimit = 48 << 20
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

    /// Nil when the caller was cancelled, for example because its cell has scrolled away.
    func image(of item: CatalogItem, side: Int) async -> CGImage? {
        let key = "\(item.id)-\(side)"
        let file = folder.appending(path: "\(key).png")
        if let image = images.object(forKey: key as NSString) { return image }
        if let image = await Task.detached(operation: { Self.read(file) }).value { return keep(image, key) }
        guard await waitForTurn() else { return nil }
        defer { endTurn() }
        // Someone else may have drawn it meanwhile.
        if let image = images.object(forKey: key as NSString) { return image }
        let image = await Task.detached(priority: .utility) { () -> CGImage? in
            let image = Self.draw(item, side: side)
            if let image { Self.write(image, to: file) }
            return image
        }.value
        return image.map { keep($0, key) }
    }

    /// Draws what is missing, one after the other, so that the catalog is ready when it is opened.
    func prepare(side: Int) async {
        for item in Catalog.items where !Task.isCancelled {
            let file = folder.appending(path: "\(item.id)-\(side).png")
            guard !FileManager.default.fileExists(atPath: file.path) else { continue }
            _ = await image(of: item, side: side)
        }
    }

    private func keep(_ image: CGImage, _ key: String) -> CGImage {
        images.setObject(image, forKey: key as NSString, cost: image.width * image.height * 4)
        return image
    }

    // MARK: Turns

    private func waitForTurn() async -> Bool {
        if drawing < 2 {
            drawing += 1
            return true
        }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { go in
                if Task.isCancelled { go.resume(returning: false) } else { waiting.append((id, go)) }
            }
        } onCancel: {
            Task { await self.leave(id) }
        }
    }

    private func leave(_ id: UUID) {
        guard let place = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: place).go.resume(returning: false)
    }

    private func endTurn() {
        // The turn goes on to the next one.
        if let next = waiting.popLast() { next.go.resume(returning: true) } else { drawing -= 1 }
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

extension OwnPiece {
    /// A picture of it that is not kept, for as long as it can still change.
    public func picture(side: Int) -> CGImage? {
        let portrait = Portrait(camera: .fitting(mount), side: side, hasShadow: mount == .floor)
        return portrait.draw(FurnitureMesher.parts(of: self), size: size, finishes: item.finishes).image
    }
}

extension Picture {
    public var image: CGImage? {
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
    /// Draws the whole catalog ahead of time. Cancel it when the phone has better things to do.
    public static func prepareAll() async { await CatalogPictures.shared.prepare(side: 256) }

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
        .task(id: item.id) {
            if let new = await CatalogPictures.shared.image(of: item, side: side) { image = new }
        }
        .accessibilityHidden(true)
    }
}
