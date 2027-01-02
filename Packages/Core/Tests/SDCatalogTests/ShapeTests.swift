import Foundation
import SDCore
import SDExport
import Testing

@testable import SDCatalog
@testable import SDParametric

struct ShapeTests {
    /// Checked before the last clean-up, which would hide a part that is in the wrong place.
    @Test(arguments: Catalog.items.map(\.id))
    func staysInItsSizeAndFillsIt(_ id: String) throws {
        let item = try #require(Catalog.item(id))
        for (name, size) in [("usual", item.size), ("smallest", item.smallest), ("largest", item.largest)] {
            var low = SIMD3<Double>(repeating: .infinity)
            var high = -low
            for part in FurnitureMesher.rough(item.shape, size: size) {
                #expect(!part.mesh.isEmpty)
                #expect(
                    part.mesh.normals.allSatisfy { abs(($0 * $0).sum() - 1) < 0.02 }, "\(part.slot) normals")
                for position in part.mesh.positions {
                    low = pointwiseMin(low, SIMD3<Double>(position))
                    high = pointwiseMax(high, SIMD3<Double>(position))
                }
            }
            let half = size / 2
            let over = [
                -half.x - low.x, -low.y, -half.z - low.z, high.x - half.x, high.y - size.y, high.z - half.z,
            ]
            #expect(
                over.allSatisfy { $0 < 0.012 },
                "\(name) reaches out by \(over.map { ($0 * 1000).rounded() }) mm")
            // Things with three or five legs don't touch all sides.
            let short = (size - (high - low)) / size
            #expect(
                name != "usual" || short.x < 0.16 && short.y < 0.07 && short.z < 0.17,
                "smaller than it says by \(short * 100) %")
        }
    }

    @Test func everyPartHasAFinish() {
        for item in Catalog.items {
            for part in FurnitureMesher.parts(item.shape, size: item.size) {
                #expect(item.finishes[part.slot] != nil, "\(item.id) has no finish for its \(part.slot)")
            }
        }
    }

    @Test func countTriangles() {
        let counts = Catalog.items.map { item in
            (
                item.id,
                FurnitureMesher.parts(item.shape, size: item.size).reduce(0) { $0 + $1.mesh.triangleCount }
            )
        }
        for (id, count) in counts { #expect(count < 15000, "\(id) has \(count) triangles") }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["PORTRAITS"] != nil))
    func drawPortraits() throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["PORTRAITS"]!)
        let only = ProcessInfo.processInfo.environment["ONLY"]?.split(separator: ",").map(String.init)
        for item in Catalog.items where only?.contains(item.id) ?? true {
            let picture = Portrait(
                camera: .fitting(item.mount), side: 220,
                hasShadow: item.mount == .floor || item.mount == .surface
            )
            .draw(
                FurnitureMesher.parts(item.shape, size: item.size), size: item.size, finishes: item.finishes)
            try PNGWriter.write(width: picture.width, height: picture.height, pixels: picture.pixels)
                .write(to: folder.appending(path: item.id + ".png"))
        }
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["STAIRS"] != nil))
func drawStairs() throws {
    let folder = URL(filePath: ProcessInfo.processInfo.environment["STAIRS"]!)
    let item = try #require(Catalog.item(Catalog.stairs))
    for form in Stairs.Form.allCases {
        for isOpen in [false, true] {
            let stairs = Stairs(form, rise: 2.8, isOpen: isOpen, railing: isOpen ? .bothSides : .oneSide)
            let picture = Portrait(camera: .fitting(.floor), side: 420, hasShadow: true).draw(
                FurnitureMesher.parts(.stairs(stairs), size: stairs.size), size: stairs.size,
                finishes: item.finishes)
            try PNGWriter.write(width: picture.width, height: picture.height, pixels: picture.pixels)
                .write(to: folder.appending(path: "\(form)-\(isOpen).png"))
        }
    }
}
