import ARKit
import SDCore
import UIKit
import os

#if canImport(RoomPlan) && !targetEnvironment(simulator)
    import RoomPlan
#endif

/// Facts about the phone and the install, for bug reports and the device lab.
@MainActor
public enum DeviceEnvironment {
    public static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    public static var commit: String {
        Bundle.main.infoDictionary?["SDCommitSHA"] as? String ?? "unknown"
    }

    public static func current() -> LabReport.Environment {
        LabReport.Environment(
            deviceModel: hardwareModel,
            systemVersion: UIDevice.current.systemVersion,
            appVersion: appVersion,
            commit: commit,
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "unknown",
            likelyInsideLiveContainer: likelyInsideLiveContainer,
            roomPlanSupported: roomPlanSupported,
            meshSupported: ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification),
            sceneDepthSupported: ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth),
            personOcclusionSupported: ARWorldTrackingConfiguration.supportsFrameSemantics(
                .personSegmentationWithDepth),
            availableMemoryMB: Int(os_proc_available_memory() / 1_048_576),
            maximumFramesPerSecond: maximumFramesPerSecond)
    }

    private static var maximumFramesPerSecond: Int {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen.maximumFramesPerSecond }
            .max() ?? 0
    }

    public static var roomPlanSupported: Bool {
        #if canImport(RoomPlan) && !targetEnvironment(simulator)
            RoomCaptureSession.isSupported
        #else
            false
        #endif
    }

    /// A guess. LiveContainer keeps guest apps in its own Documents folder, while
    /// installed apps live in the system's bundle container.
    private static var likelyInsideLiveContainer: Bool {
        Bundle.main.bundlePath.contains("/Documents/Applications/")
            || ProcessInfo.processInfo.environment["LC_HOME_PATH"] != nil
    }

    private static var hardwareModel: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
