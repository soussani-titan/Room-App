import Foundation

/// Results of the on-device feasibility tests (docs/PLAN.md §4).
/// Holds counts and timings only, never geometry.
public struct LabReport: Codable, Sendable, Equatable {
    public var environment: Environment?
    public var scan: [RoomScan] = []
    public var merge: Merge?
    public var relocalization: [Relocalization] = []
    public var occlusion: Occlusion?
    public var performance: [Performance] = []

    public init() {}

    public struct Environment: Codable, Sendable, Equatable {
        public var deviceModel: String
        public var systemVersion: String
        public var appVersion: String
        public var commit: String
        public var bundleIdentifier: String
        public var likelyInsideLiveContainer: Bool
        public var roomPlanSupported: Bool
        public var meshSupported: Bool
        public var sceneDepthSupported: Bool
        public var personOcclusionSupported: Bool
        public var availableMemoryMB: Int
        public var maximumFramesPerSecond: Int

        public init(
            deviceModel: String, systemVersion: String, appVersion: String, commit: String,
            bundleIdentifier: String, likelyInsideLiveContainer: Bool, roomPlanSupported: Bool,
            meshSupported: Bool, sceneDepthSupported: Bool, personOcclusionSupported: Bool,
            availableMemoryMB: Int, maximumFramesPerSecond: Int
        ) {
            self.deviceModel = deviceModel
            self.systemVersion = systemVersion
            self.appVersion = appVersion
            self.commit = commit
            self.bundleIdentifier = bundleIdentifier
            self.likelyInsideLiveContainer = likelyInsideLiveContainer
            self.roomPlanSupported = roomPlanSupported
            self.meshSupported = meshSupported
            self.sceneDepthSupported = sceneDepthSupported
            self.personOcclusionSupported = personOcclusionSupported
            self.availableMemoryMB = availableMemoryMB
            self.maximumFramesPerSecond = maximumFramesPerSecond
        }
    }

    public struct RoomScan: Codable, Sendable, Equatable {
        public var index: Int
        public var seconds: Double = 0
        public var walls = 0
        public var doors = 0
        public var windows = 0
        public var openings = 0
        public var objects = 0
        /// Mesh anchors seen before and after our configuration was re-applied.
        public var meshAnchorsBeforeReapply = 0
        public var meshAnchorsAfterReapply = 0
        public var depthSeenBeforeReapply = false
        public var depthSeenAfterReapply = false
        public var configurationReapplied = false
        /// How often each coaching instruction appeared, e.g. "lowTexture".
        public var instructions: [String: Int] = [:]
        public var limitedTrackingSamples = 0
        public var totalSamples = 0
        public var worstThermalState = "nominal"
        public var worldMapBytes: Int?
        public var error: String?

        public init(index: Int) { self.index = index }
    }

    public struct Merge: Codable, Sendable, Equatable {
        public var rooms: Int
        public var walls: Int
        public var seconds: Double
        public var error: String?

        public init(rooms: Int, walls: Int, seconds: Double, error: String? = nil) {
            self.rooms = rooms
            self.walls = walls
            self.seconds = seconds
            self.error = error
        }
    }

    public struct Relocalization: Codable, Sendable, Equatable {
        public var date: Date
        /// Seconds until tracking became normal; nil when it never did.
        public var seconds: Double?

        public init(date: Date, seconds: Double?) {
            self.date = date
            self.seconds = seconds
        }
    }

    public struct Occlusion: Codable, Sendable, Equatable {
        public var hiddenByRoom: Bool
        public var hiddenByPeople: Bool

        public init(hiddenByRoom: Bool, hiddenByPeople: Bool) {
            self.hiddenByRoom = hiddenByRoom
            self.hiddenByPeople = hiddenByPeople
        }
    }

    public struct Performance: Codable, Sendable, Equatable {
        public var scene: String
        public var stats: FrameStats

        public init(scene: String, stats: FrameStats) {
            self.scene = scene
            self.stats = stats
        }
    }
}
