import Foundation
import SDCatalog
import SDCore
import SDParametric
import Testing

@testable import SDDesign

/// A phone draws several million triangles and a thousand separate things at 60 pictures a second.
/// Far below that, furniture far away needs no simpler shapes.
@Test(arguments: DemoHome.allCases) func aFurnishedHomeIsEasyToDraw(demo: DemoHome) {
    let project = demo.makeFurnishedProject()
    let parts = HomeScene.parts(
        for: project.building, surfaces: project.surfaces, isLitByRoom: true)
    let furniture = project.items.map { FurnitureMesher.parts($0) }
    let triangles =
        parts.reduce(0) { $0 + $1.mesh.triangleCount }
        + furniture.joined().reduce(0) { $0 + $1.mesh.triangleCount }
    #expect(triangles < 250_000)
    #expect(parts.count + furniture.reduce(0) { $0 + $1.count } < 600)
}

@Test func noPieceIsHeavy() {
    for item in Catalog.items {
        let triangles = FurnitureMesher.parts(item.shape, size: item.size)
            .reduce(0) { $0 + $1.mesh.triangleCount }
        #expect(triangles < 15_000, "\(item.id)")
    }
}
