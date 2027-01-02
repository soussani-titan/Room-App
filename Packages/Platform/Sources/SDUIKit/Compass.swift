import CoreLocation
import Observation

/// Where the top of the phone points. Needs no permission, because it never asks for the place.
@MainActor
@Observable
public final class Compass: NSObject {
    public static var isAvailable: Bool { CLLocationManager.headingAvailable() }

    /// Degrees from magnetic north, turning east.
    public private(set) var heading: Double?
    /// Off by more than a quarter of a right angle, or not known.
    public private(set) var isUnsure = false
    public var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            if isOn { manager.startUpdatingHeading() } else { manager.stopUpdatingHeading() }
            heading = nil
        }
    }

    @ObservationIgnored private let manager = CLLocationManager()

    override public init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 1
        manager.headingOrientation = .portrait
    }
}

extension Compass: CLLocationManagerDelegate {
    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateHeading new: CLHeading) {
        let (angle, accuracy) = (new.magneticHeading, new.headingAccuracy)
        // The manager was made on the main thread and reports there.
        MainActor.assumeIsolated {
            guard isOn else { return }
            isUnsure = accuracy < 0 || accuracy > 22
            if accuracy >= 0 { heading = angle }
        }
    }

    nonisolated public func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager)
        -> Bool
    { true }
}
