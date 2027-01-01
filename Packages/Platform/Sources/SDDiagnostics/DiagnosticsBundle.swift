import Foundation
import SDCore
import SDExport

/// Builds the zip a user can attach to a bug report.
public enum DiagnosticsBundle {
    /// - Parameter extraFiles: archive name and file. Pass scan data only with the user's consent.
    public static func make(
        environment: LabReport.Environment, labReport: LabReport?, extraFiles: [(name: String, url: URL)] = []
    ) throws -> URL {
        let stamp = Int(Date.now.timeIntervalSince1970)
        let url = URL.temporaryDirectory.appending(path: "diagnostics-\(stamp).zip")
        let zip = try ZipWriter(url: url)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try zip.add("environment.json", data: encoder.encode(environment))
        if let labReport { try zip.add("lab-report.json", data: encoder.encode(labReport)) }
        for file in Log.files() {
            try zip.add("logs/\(file.lastPathComponent)", data: Data(contentsOf: file))
        }
        for file in extraFiles {
            try zip.add(file.name, data: Data(contentsOf: file.url, options: .mappedIfSafe))
        }
        try zip.finish()
        return url
    }
}
