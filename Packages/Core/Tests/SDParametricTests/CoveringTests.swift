import Foundation
import SDCatalog
import SDCore
import SDExport
import Testing

@testable import SDParametric

private let all = Coverings.Place.allCases.flatMap { place in
    Coverings.kinds(for: place).flatMap { Coverings.items($0, for: place) }
}

/// Set `COVERINGS` to a folder to look at every pattern.
@Test(.enabled(if: ProcessInfo.processInfo.environment["COVERINGS"] != nil))
func saveCoverings() throws {
    let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["COVERINGS"]))
    for item in all {
        guard let picture = CoveringTexture(item.covering, detail: 512)?.picture else { continue }
        try PNGWriter.write(width: picture.width, height: picture.height, pixels: picture.pixels)
            .write(to: folder.appending(path: "\(item.id).png"))
    }
}

@Test func everyPatternRepeatsWithoutASeam() throws {
    for item in all {
        guard let texture = CoveringTexture(item.covering, detail: 128) else {
            #expect(item.covering.kind == .paint)
            continue
        }
        let picture = texture.picture
        let (width, height) = (picture.width, picture.height)
        func light(_ x: Int, _ y: Int) -> Double {
            let index = (y * width + x) * 4
            return Double(picture.pixels[index]) + Double(picture.pixels[index + 1])
        }
        // Pixels on both sides of the seam differ about as much as those on both sides of a joint.
        func difference(_ x: Int) -> Double {
            (0..<height).reduce(0) { $0 + abs(light(x, $1) - light((x + 1) % width, $1)) } / Double(height)
        }
        func difference(row y: Int) -> Double {
            (0..<width).reduce(0) { $0 + abs(light($1, y) - light($1, (y + 1) % height)) } / Double(width)
        }
        let columns = (0..<width - 1).map { difference($0) }.max() ?? 0
        let rows = (0..<height - 1).map { difference(row: $0) }.max() ?? 0
        #expect(difference(width - 1) <= columns * 1.8 + 2, "\(item.id)")
        #expect(difference(row: height - 1) <= rows * 1.8 + 2, "\(item.id)")
    }
}
