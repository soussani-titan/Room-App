import Foundation
import RealityKit
import SDCore
import SDParametric
import SDPersistence
import SDSolve
import UIKit

/// The camera side of AR. On a phone that is ARKit, in the Simulator a made-up room.
@MainActor
protocol ARDriver: AnyObject {
    /// Shows the camera picture with `add`ed entities in it, in world coordinates.
    var view: UIView { get }
    func add(_ entity: Entity)
    /// True when the picture is a photo, so invisible walls can hide what is behind them.
    var showsPhoto: Bool { get }
    /// - Parameter worldMap: where to look for a known position.
    func start(worldMap: URL?)
    /// - Parameter design: saved with the camera's map before it stops.
    func stop(saving design: ScanStore.DesignMap?, to store: ScanStore)
    func reading() -> ARReading
    /// The line of sight through a point of the view, in world coordinates.
    func ray(through point: CGPoint) -> Ray?
    /// The nearest real surface behind a point of the view.
    func surface(at point: CGPoint) -> ARSurface?
    /// What LiDAR has found near a point: the corners of triangles, three for each, in world coordinates.
    func triangles(near point: PlanPoint, reach: Double) -> [SIMD3<Double>]
    /// Hides furniture behind real things. People are always in front of what is behind them.
    func setHidesBehindRealThings(_ isOn: Bool)
    /// Draws the camera picture without RealityKit, for phones on which that stays black.
    func setSimplePicture(_ isOn: Bool)
    /// - Parameter share: how much of the picture, from the left, shows only what is really there.
    func setBefore(_ share: Double?)
    /// What the camera sees now. Nil if that didn't work.
    func takePhoto(on floor: Floor.ID) async -> TakenPhoto?
    /// The corner the user is asked to point at next.
    func expect(_ corner: PlanPoint?)
}

struct ARReading {
    enum Tracking {
        case starting, good
        /// Comparing the camera picture with a saved map.
        case searching
        case tooFast, tooDark, lost
    }

    var tracking: Tracking

    var trouble: ARController.Trouble? {
        switch tracking {
        case .good: nil
        case .starting: .starting
        case .searching: .searchingMap
        case .tooFast: .tooFast
        case .tooDark: .tooDark
        case .lost: .lost
        }
    }
    /// Nil until the camera has a position.
    var sight: PlacementGuide.Sight?
}

struct ARSurface {
    let point: SIMD3<Double>
    /// Flat surfaces that reach near the point.
    let around: [FlatSurface]
}
