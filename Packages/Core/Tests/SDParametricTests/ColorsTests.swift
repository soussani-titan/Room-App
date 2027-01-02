import SDCore
import SDDesign
import SDParametric
import Testing

@Suite struct ColorsTests {
    /// Colours over the real home are only what the design puts there, and always in front of it.
    @Test(arguments: DemoHome.allCases) func colorsLieInFront(_ home: DemoHome) throws {
        let project = home.makeFurnishedProject()
        let parts = HomeScene.parts(for: project.building, surfaces: project.surfaces)
        let colors = HomeOverlay.colors(parts)
        #expect(!colors.isEmpty)
        #expect(colors.allSatisfy { $0.covering != nil && $0.role != .exteriorWall })
        for color in colors {
            let part = try #require(parts.first { $0.id == color.id })
            #expect(part.covering == color.covering)
            for (index, normal) in part.mesh.normals.enumerated() {
                let way = color.mesh.positions[index] - part.mesh.positions[index]
                let ahead = (way * normal).sum()
                #expect(ahead > 0.005 && ahead < 0.035)
            }
        }
    }
}
