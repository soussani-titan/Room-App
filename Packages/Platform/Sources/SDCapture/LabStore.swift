import Foundation
import Observation
import SDCore
import SDDiagnostics

/// Keeps device-lab results and captured files between launches, so relocalization
/// can be tested the next day.
@MainActor
@Observable
public final class LabStore {
    public private(set) var report: LabReport
    public let folder: URL
    private var reportURL: URL { folder.appending(path: "report.json") }

    public init() {
        folder = URL.applicationSupportDirectory.appending(path: "Lab", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let saved = try? Data(contentsOf: folder.appending(path: "report.json"))
        report = saved.flatMap { try? JSONDecoder().decode(LabReport.self, from: $0) } ?? LabReport()
    }

    public func update(_ change: (inout LabReport) -> Void) {
        change(&report)
        do {
            try JSONEncoder().encode(report).write(to: reportURL, options: .atomic)
        } catch {
            Log.error(.lab, "Could not save lab report: \(error)")
        }
    }

    public var worldMapURL: URL { folder.appending(path: "last.worldmap") }
    public var hasWorldMap: Bool { FileManager.default.fileExists(atPath: worldMapURL.path) }

    /// Raw and processed RoomPlan files. These describe the user's home.
    public func scanFiles() -> [(name: String, url: URL)] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" && $0.lastPathComponent != "report.json" }
            .map { ("scan/\($0.lastPathComponent)", $0) }
    }

    public func removeScanFiles() {
        for file in scanFiles() { try? FileManager.default.removeItem(at: file.url) }
        try? FileManager.default.removeItem(at: worldMapURL)
    }
}
