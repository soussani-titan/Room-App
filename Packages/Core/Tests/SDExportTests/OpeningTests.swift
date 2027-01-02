import Foundation
import SDCore
import SDExport
import SDParametric
import Testing

private func opening(_ kind: Opening.Kind, _ change: (inout Opening.Style) -> Void = { _ in }) -> Opening {
    var opening = Opening(
        kind: kind, center: 1, width: kind == .window ? 1.6 : 0.9, height: kind == .window ? 1.3 : 2.1,
        sill: kind == .window ? 0.9 : 0)
    var style = opening.standardStyle
    change(&style)
    opening.style = style
    return opening
}

/// Run with DOORS set to a folder to look at them.
@Test func everyStyleCanBeDrawn() throws {
    var all: [(String, Opening)] = []
    for leaf in Opening.Style.Leaf.allCases {
        all.append(("leaf-\(leaf)", opening(.door) { $0.leaf = leaf }))
    }
    for motion in Opening.Style.Motion.allCases {
        all.append(("motion-\(motion)", opening(.door) { $0.motion = motion }))
    }
    for bars in Opening.Style.Bars.allCases {
        all.append(("bars-\(bars)", opening(.window) { $0.bars = bars }))
    }
    for count in 1...4 { all.append(("sashes-\(count)", opening(.window) { $0.sashes = count })) }
    all.append(("passage", opening(.passage) { $0.casing = Finish(.lacquer, 0xF4F2EE) }))
    for (name, opening) in all {
        let picture = Portrait(side: 300, hasShadow: false).draw(opening)
        #expect(!picture.pixels.allSatisfy { $0 == 0 }, "\(name)")
        guard let folder = ProcessInfo.processInfo.environment["DOORS"] else { continue }
        try PNGWriter.write(width: picture.width, height: picture.height, pixels: picture.pixels)
            .write(to: URL(filePath: "\(folder)/\(name).png"))
    }
}
