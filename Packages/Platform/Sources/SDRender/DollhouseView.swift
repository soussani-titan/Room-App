import RealityKit
import SDCore
import SDParametric
import SwiftUI

/// The home seen from outside, with the nearest walls cut away.
///
/// One finger circles, two fingers slide, pinch zooms.
public struct DollhouseView: View {
    private let building: Building
    private let visibleFloor: Floor.ID?
    @State private var camera = OrbitCamera()
    @State private var renderer = HomeRenderer(.fromOutside)

    /// - Parameter visibleFloor: shows one floor; nil shows the whole home.
    public init(building: Building, visibleFloor: Floor.ID?) {
        self.building = building
        self.visibleFloor = visibleFloor
    }

    private var floors: [Floor] { building.floors.filter { visibleFloor == nil || $0.id == visibleFloor } }

    public var body: some View {
        GeometryReader { geometry in
            RealityView { content in
                content.camera = .virtual
                content.add(renderer.root)
            }
            .gesture(
                TouchPan(
                    touches: 1...1,
                    onMove: { movement in
                        camera.orbit(
                            horizontal: movement.width / geometry.size.height * 4,
                            vertical: movement.height / geometry.size.height * 3)
                    })
            )
            .gesture(
                TouchPan(
                    touches: 2...2,
                    onMove: { movement in
                        camera.pan(
                            right: movement.width / geometry.size.height,
                            down: movement.height / geometry.size.height)
                    })
            )
            .gesture(PinchZoom { factor, _ in camera.zoom(by: factor) })
            .onChange(of: visibleFloor, initial: true) { frame(geometry.size) }
            .onChange(of: geometry.size) { frame(geometry.size) }
            // Not in RealityView's closures: its setup can run late, with an outdated camera.
            .onChange(of: content, initial: true) {
                renderer.show(building)
                renderer.look(from: camera, visibleFloor: visibleFloor)
            }
        }
        .background {
            LinearGradient(
                colors: [Color(.systemBackground), Color(.secondarySystemBackground)], startPoint: .top,
                endPoint: .bottom)
        }
        .accessibilityElement()
        .accessibilityLabel("3D view of your home")
        .accessibilityIdentifier("dollhouse")
    }

    private struct Content: Equatable {
        let building: Building
        let camera: OrbitCamera
        let visibleFloor: Floor.ID?
    }

    private var content: Content {
        Content(building: building, camera: camera, visibleFloor: visibleFloor)
    }

    private func frame(_ size: CGSize) {
        guard size.height > 0 else { return }
        camera.frame(floors, aspect: size.width / size.height)
    }
}
