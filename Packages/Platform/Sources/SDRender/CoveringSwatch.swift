import SDCore
import SDParametric
import SwiftUI

/// Small pictures of coverings, drawn once.
private actor CoveringPictures {
    static let shared = CoveringPictures()
    private var images: [Covering: CGImage] = [:]

    func image(of covering: Covering) -> CGImage? {
        if let image = images[covering] { return image }
        let image = CoveringTexture(covering, detail: 128)?.picture.image
        // Every step of a slider makes another one.
        if images.count > 200 { images = [:] }
        images[covering] = image
        return image
    }
}

/// A covering as a square to choose.
public struct CoveringSwatch: View {
    private let covering: Covering
    private let side: Double
    @State private var image: CGImage?

    /// - Parameter side: in points.
    public init(_ covering: Covering, side: Double = 62) {
        self.covering = covering
        self.side = side
    }

    /// Metres that the square shows: some tiles, or some figures of a wallpaper.
    private var span: Double {
        switch covering.kind {
        case .wallpaper: 2.5 * (covering.motifSize ?? 0.1)
        case .slats: 0.4
        case .tiles, .wood: min(max((covering.pieces?.width ?? 0.3) * 3.5, 0.15), 1.4)
        case .paint, .concrete, .carpet: 1
        }
    }

    public var body: some View {
        Canvas { context, area in
            guard let image, let size = CoveringTexture.size(of: covering) else { return }
            let picture = context.resolve(Image(decorative: image, scale: 1))
            let (width, height) = (side * size.x / span, side * size.y / span)
            context.translateBy(x: area.width / 2, y: area.height / 2)
            context.rotate(by: .degrees(covering.angle))
            // Far enough for a square that is turned.
            let (across, down) = (Int(side * 0.75 / width) + 1, Int(side * 0.75 / height) + 1)
            for x in -across..<across {
                for y in -down..<down {
                    context.draw(
                        picture,
                        in: CGRect(
                            x: Double(x) * width, y: Double(y) * height, width: width, height: height))
                }
            }
        }
        .frame(width: side, height: side)
        .background(Color(covering.tint))
        .clipShape(.rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.15)) }
        .task(id: covering) { image = await CoveringPictures.shared.image(of: covering) }
    }
}
