import Foundation
import Observation
import SDCore
import os

/// How the app is doing right now, for the panel in the developer menu.
@MainActor
@Observable
public final class Readings {
    public static let shared = Readings()

    /// What is on screen in 3D. Nil when nothing is.
    public fileprivate(set) var view: String?
    public fileprivate(set) var rate = 0.0
    public fileprivate(set) var low = 0.0
    /// What the last 3D view that was set up consists of.
    public private(set) var entities = 0
    public private(set) var triangles = 0
    /// What the camera knows about where it is.
    public private(set) var tracking: String?

    private init() {}

    public func setScene(entities: Int, triangles: Int) {
        if entities != self.entities { self.entities = entities }
        if triangles != self.triangles { self.triangles = triangles }
    }

    public func setTracking(_ text: String?) {
        if text != tracking { tracking = text }
    }

    /// Memory that counts against the app's limit, in megabytes.
    public static var memory: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(task_self_trap(), task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : 0
    }

    public static var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "cool"
        case .fair: "warm"
        case .serious: "hot"
        case .critical: "too hot"
        @unknown default: "unknown"
        }
    }
}

/// Measures a 3D view while it is open and writes one line about it to the log.
@MainActor
public final class FrameMeter {
    private let name: String
    private var all = FrameTally()
    private var recent = FrameTally()

    public init(_ name: String) { self.name = name }

    /// - Parameter seconds: since the last picture.
    public func add(_ seconds: Double) {
        all.add(seconds)
        recent.add(seconds)
        guard recent.seconds >= 1 else { return }
        let readings = Readings.shared
        readings.view = name
        (readings.rate, readings.low) = (recent.average, recent.low)
        recent = FrameTally()
    }

    /// When the view goes.
    public func finish() {
        let readings = Readings.shared
        if readings.view == name { readings.view = nil }
        // A glance says nothing.
        if all.seconds >= 3 {
            Log.info(
                .render,
                "\(name): \(all.summary), \(readings.entities) entities, \(readings.triangles) triangles, \(Readings.memory) MB, \(Readings.heat)"
            )
        }
        (all, recent) = (FrameTally(), FrameTally())
    }
}

extension Log {
    /// Does something and logs how long it took, when one would notice. Instruments shows it too.
    /// - Parameter name: must not say anything about the home.
    public static func measure<Result, Failure: Error>(
        _ category: Category, _ name: StaticString, _ work: () throws(Failure) -> Result
    ) throws(Failure) -> Result {
        let signposter = OSSignposter(subsystem: "app.spacedraft", category: category.rawValue)
        let state = signposter.beginInterval(name)
        let start = ContinuousClock.now
        defer {
            signposter.endInterval(name, state)
            let milliseconds = Int((ContinuousClock.now - start) / .milliseconds(1))
            if milliseconds >= 50 { info(category, "\(name) took \(milliseconds) ms") }
        }
        return try work()
    }

    /// Seconds since iOS started the app. Inside another app, since that one started.
    public static var secondsSinceLaunch: Double? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var path = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&path, UInt32(path.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_starttime
        let launch = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        let seconds = Date.now.timeIntervalSince1970 - launch
        return seconds > 0 && seconds < 600 ? seconds : nil
    }
}
