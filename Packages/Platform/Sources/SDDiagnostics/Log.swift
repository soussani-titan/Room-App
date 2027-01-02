import Foundation
import SDPersistence
import os

/// App-wide logging to the system log and to a file the user can send.
///
/// Never log names, geometry, location or file contents.
public enum Log {
    public enum Category: String, Sendable {
        case app, storage, capture, render, ar, export, lab
    }

    private static let store: LogStore? = {
        let folder = URL.applicationSupportDirectory.appending(path: "Logs", directoryHint: .isDirectory)
        return try? LogStore(directory: folder)
    }()

    public static func info(_ category: Category, _ message: String) {
        logger(category).info("\(message, privacy: .public)")
        write("INFO", category, message)
    }

    public static func error(_ category: Category, _ message: String) {
        logger(category).error("\(message, privacy: .public)")
        write("ERROR", category, message)
    }

    /// Oldest first.
    public static func files() -> [URL] { (try? store?.sessionFiles()) ?? [] }

    private static func logger(_ category: Category) -> Logger {
        Logger(subsystem: "app.spacedraft", category: category.rawValue)
    }

    private static func write(_ level: String, _ category: Category, _ message: String) {
        let time = Date.now.ISO8601Format(.init(includingFractionalSeconds: true))
        store?.append("\(time) \(level) [\(category.rawValue)] \(message)")
    }
}
