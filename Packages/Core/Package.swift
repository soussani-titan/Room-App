// swift-tools-version: 6.2
import PackageDescription

// The pure tier: no Apple UI, graphics or simd imports. CI builds this on Linux,
// so an accidental `import CoreGraphics` fails the build. See docs/ARCHITECTURE.md §1.

let package = Package(
    name: "Core",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [
        .library(
            name: "Core",
            targets: [
                "SDCore", "SDScan", "SDSolve", "SDParametric", "SDDesign",
                "SDPlan2D", "SDExport", "SDCatalog", "SDPersistence", "SDPhoto",
            ])
    ],
    targets: [
        .target(name: "SDCore"),
        .target(name: "SDScan", dependencies: ["SDCore"]),
        .target(name: "SDSolve", dependencies: ["SDCore"]),
        .target(name: "SDParametric", dependencies: ["SDCore", "SDCatalog"]),
        .target(name: "SDDesign", dependencies: ["SDCore", "SDSolve", "SDPlan2D", "SDCatalog"]),
        .target(name: "SDPlan2D", dependencies: ["SDCore", "SDCatalog"]),
        .target(
            name: "SDExport", dependencies: ["SDCore", "SDCatalog", "SDDesign", "SDParametric", "SDPlan2D"]),
        .target(name: "SDCatalog", dependencies: ["SDCore"]),
        .target(name: "SDPersistence", dependencies: ["SDCore", "SDCatalog", "SDExport"]),
        // Follows millions of rays. Without optimization that takes fifty times as long, also in tests.
        .target(
            name: "SDPhoto", dependencies: ["SDCore", "SDCatalog", "SDParametric"],
            swiftSettings: [.unsafeFlags(["-O"])]),
        .testTarget(name: "SDPhotoTests", dependencies: ["SDPhoto", "SDDesign", "SDExport"]),
        .testTarget(name: "SDCoreTests", dependencies: ["SDCore"]),
        .testTarget(name: "SDExportTests", dependencies: ["SDExport", "SDDesign", "SDCatalog"]),
        .testTarget(
            name: "SDParametricTests", dependencies: ["SDParametric", "SDCatalog", "SDDesign", "SDExport"]),
        .testTarget(name: "SDCatalogTests", dependencies: ["SDCatalog", "SDParametric", "SDExport"]),
        .testTarget(
            name: "SDDesignTests",
            dependencies: ["SDDesign", "SDSolve", "SDCatalog", "SDExport", "SDParametric"]),
        .testTarget(
            name: "SDPlan2DTests", dependencies: ["SDPlan2D", "SDDesign"], exclude: ["Snapshots"]),
        .testTarget(name: "SDScanTests", dependencies: ["SDScan"]),
        .testTarget(name: "SDSolveTests", dependencies: ["SDSolve"]),
        .testTarget(name: "SDPersistenceTests", dependencies: ["SDPersistence", "SDCatalog", "SDExport"]),
    ],
    swiftLanguageModes: [.v6]
)
