// swift-tools-version: 6.2
import PackageDescription

// The Apple-framework tier. Keep it thin: logic that can be pure belongs in Core.

let core = Target.Dependency.product(name: "Core", package: "Core")

let package = Package(
    name: "Platform",
    platforms: [.iOS("26.0")],
    products: [
        .library(
            name: "Platform",
            targets: ["SDDiagnostics", "SDCapture", "SDRender", "SDAR", "SDPlatformExport", "SDUIKit"])
    ],
    dependencies: [.package(path: "../Core")],
    targets: [
        .target(name: "SDDiagnostics", dependencies: [core]),
        .target(name: "SDCapture", dependencies: [core, "SDDiagnostics"]),
        .target(name: "SDRender", dependencies: [core, "SDDiagnostics", "SDUIKit"]),
        .target(name: "SDAR", dependencies: [core, "SDDiagnostics", "SDRender"]),
        .target(name: "SDPlatformExport", dependencies: [core]),
        .target(name: "SDUIKit", dependencies: [core]),
    ],
    swiftLanguageModes: [.v6]
)
