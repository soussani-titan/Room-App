import Foundation
import Observation
import RealityKit
import SDCore
import SDDesign
import SDParametric
import SDPersistence
import SDRender
import SDSolve
import SwiftUI
import UIKit

#if !targetEnvironment(simulator)
    import ARKit
#endif

/// Shows a piece of furniture in the real room and finds out whether it fits there.
@MainActor
@Observable
public final class FitController {
    /// The check needs LiDAR.
    public static var isSupported: Bool {
        #if targetEnvironment(simulator)
            true
        #else
            ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        #endif
    }

    public private(set) var trouble: ARController.Trouble? = .starting
    /// Nil until the phone points at a floor.
    public private(set) var box: FitBox?
    public private(set) var result: FitCheck.Result?
    /// It stays where it is, and the phone can look at it from other sides.
    public private(set) var isPlaced = false
    /// What is checked. Its place doesn't matter.
    public var item: PlacedItem { didSet { if item != oldValue { renew() } } }

    @ObservationIgnored let driver: any ARDriver
    @ObservationIgnored private let root = Entity()
    @ObservationIgnored private let furniture = HomeRenderer(.overReality)
    /// The floor that should stay free in front.
    @ObservationIgnored private let halo = Entity()
    /// World coordinates are its plan.
    @ObservationIgnored private let world = Floor(name: "")
    @ObservationIgnored private var aimed: PlanPoint?
    @ObservationIgnored private var quarters = 0
    @ObservationIgnored private var ground: Double?
    @ObservationIgnored private var watch: Task<Void, Never>?

    /// - Parameter floor: what the Simulator plays the real room with.
    public init(_ item: PlacedItem, floor: Floor?) {
        self.item = item
        #if targetEnvironment(simulator)
            driver = SimulatedARDriver(
                floor: floor ?? DemoHome.studio.makeProject().building.floors[0])
        #else
            driver = DeviceARDriver()
        #endif
        root.addChild(furniture.root)
        root.addChild(halo)
        root.isEnabled = false
        driver.add(root)
    }

    public func start() {
        guard watch == nil else { return }
        driver.setSimplePicture(UserDefaults.standard.bool(forKey: "simpleCameraPicture"))
        driver.start(worldMap: nil)
        driver.setHidesBehindRealThings(true)
        watch = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                look()
                tick += 1
                if tick % 4 == 0 { await check() }
            }
        }
    }

    public func stop() {
        watch?.cancel()
        watch = nil
        driver.stop(saving: nil, to: ScanStore(package: .temporaryDirectory))  // Nothing to save.
    }

    public func setPlaced(_ isPlaced: Bool) {
        self.isPlaced = isPlaced
        if !isPlaced { aimed = nil }
    }

    public func turn() {
        quarters = (quarters + 1) % 4
        guard isPlaced, var box else { return }
        box.angle += .pi / 2
        show(box)
    }

    /// Goes to the free place the check has found.
    public func moveToFreePlace() {
        guard case .movesTo(let free) = result?.verdict else { return }
        isPlaced = true
        show(free)
    }

    // MARK: Aiming

    private func look() {
        let reading = driver.reading()
        let trouble = reading.trouble
        if trouble != self.trouble { self.trouble = trouble }
        guard let sight = reading.sight, trouble == nil else { return }
        if let found = sight.ground { ground = found }
        guard !isPlaced, let ground, let spot = spot(above: ground) else { return }
        // Hands shake.
        if let last = aimed, (spot - last).length < 0.4 {
            aimed = last + (spot - last) * 0.4
        } else {
            aimed = spot
        }
        guard let aimed else { return }
        let towards = PlanPoint(x: sight.camera.x, y: sight.camera.z) - aimed
        let free = FitBox(
            center: aimed, angle: atan2(-towards.x, towards.y), size: item.size, elevation: item.elevation)
        // Turned by quarters, its side stands at the wall instead of its back.
        let snapped = free.turned(quarters: quarters).withAngle(free.angle).snapped(to: sight.walls)
        var box = free
        box.center = snapped.center
        box.angle = snapped.angle + Double(quarters) * .pi / 2
        show(box)
    }

    /// Under the middle of the picture.
    private func spot(above ground: Double) -> PlanPoint? {
        let middle = CGPoint(x: driver.view.bounds.midX, y: driver.view.bounds.midY)
        if let point = driver.surface(at: middle)?.point { return [point.x, point.z] }
        guard let ray = driver.ray(through: middle), let spot = ray.meets(height: ground),
            (spot - [ray.origin.x, ray.origin.z]).length < 6
        else { return nil }
        return spot
    }

    private func renew() {
        guard var box else { return }
        box.size = item.size
        box.elevation = item.elevation
        result = nil
        show(box)
    }

    // MARK: Checking

    private func check() async {
        guard let box, let ground, trouble == nil else { return }
        let reach = box.size.max() + FitCheck.reach
        let triangles = driver.triangles(near: box.center, reach: reach)
        let result = await Task.detached(priority: .userInitiated) {
            FitCheck(triangles: triangles, ground: ground, around: box).check(box)
        }.value
        // It has moved on since.
        guard let now = self.box, now.size == box.size, (now.center - box.center).length < 0.1 else { return }
        if result != self.result {
            self.result = result
            show(now)
        }
    }

    // MARK: Showing

    private func show(_ box: FitBox) {
        if box != self.box { self.box = box }
        var item = item
        (item.position, item.angle) = (box.center, box.angle)
        let fits = result.map { $0.fits || $0.verdict == .unseen } ?? true
        furniture.show(
            Building(floors: [world]), [item], surfaces: [], selection: [item.id],
            wrong: fits ? [] : [item.id])
        root.position.y = Float(ground ?? 0)
        root.isEnabled = true
        showHalo(box)
    }

    private func showHalo(_ box: FitBox) {
        halo.children.removeAll()
        guard let depth = item.spaceInFront else { return }
        let (side, start) = (box.along * (box.size.x / 2), box.center + box.front * (box.size.z / 2))
        let end = start + box.front * depth
        let mesh = HomeOverlay.patches([[start - side, start + side, end + side, end - side]], on: world)
        guard let mesh = try? HomeRenderer.resource(mesh, name: "halo") else { return }
        let isShort = result?.inFront.map { $0 < depth - 0.02 } ?? false
        var material = UnlitMaterial(color: isShort ? .systemOrange : .systemGreen)
        material.blending = .transparent(opacity: 0.35)
        halo.addChild(ModelEntity(mesh: mesh, materials: [material]))
    }
}

extension FitBox {
    fileprivate func withAngle(_ angle: Double) -> FitBox {
        var box = self
        box.angle = angle
        return box
    }
}

/// The camera picture with the furniture in it.
public struct FitView: View {
    private let controller: FitController

    public init(controller: FitController) { self.controller = controller }

    public var body: some View {
        CameraPicture(view: controller.driver.view)
            .accessibilityElement()
            .accessibilityLabel("Camera view with the furniture")
            .accessibilityIdentifier("fit-view")
    }
}
