import Foundation
import Synchronization

/// Appends log lines to one file per app session and keeps the most recent sessions.
///
/// Logging must never break the app, so write failures are swallowed.
public final class LogStore: Sendable {
    private let directory: URL
    private let current: URL
    private let handle: Mutex<FileHandle?>

    public init(directory: URL, sessionsToKeep: Int = 5, now: Date = Date()) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Zero-padded milliseconds, so names sort chronologically.
        let stamp = String(Int(now.timeIntervalSince1970 * 1000))
        let padded = String(repeating: "0", count: max(0, 15 - stamp.count)) + stamp
        current = directory.appendingPathComponent("session-\(padded).log")
        if !FileManager.default.fileExists(atPath: current.path) {
            try Data().write(to: current)
        }
        let file = try FileHandle(forWritingTo: current)
        try file.seekToEnd()
        handle = Mutex(file)
        for old in try sessionFiles().dropLast(max(1, sessionsToKeep)) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    public func append(_ line: String) {
        let data = Data((line.replacingOccurrences(of: "\n", with: "\\n") + "\n").utf8)
        handle.withLock { _ = try? $0?.write(contentsOf: data) }
    }

    /// Oldest first.
    public func sessionFiles() throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("session-") && $0.pathExtension == "log" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
