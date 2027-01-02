import Foundation
import SDCore

/// Decides when to suggest a backup: once a month, and only when there is something new to lose.
public struct BackupReminder: Sendable, Equatable {
    /// When the last backup was made. Nil if there was none.
    public var lastBackup: Date?
    /// When someone last said "not now".
    public var lastDismissed: Date?

    public static let pause: TimeInterval = 30 * 24 * 60 * 60

    public init(lastBackup: Date?, lastDismissed: Date?) {
        self.lastBackup = lastBackup
        self.lastDismissed = lastDismissed
    }

    public func isDue(_ projects: [Project], now: Date = Date()) -> Bool {
        let own = projects.filter { !$0.building.isEmpty }
        // Opening a project doesn't change it, so a library nobody works on stays quiet.
        let unsaved = own.filter { project in lastBackup.map { project.modifiedAt > $0 } ?? true }
        guard let oldest = unsaved.map(\.createdAt).min() else { return false }
        let since = [lastBackup, lastDismissed].compactMap { $0 }.max() ?? oldest
        // A clock that was wrong must not silence this for years.
        return now.timeIntervalSince(since) >= Self.pause || since.timeIntervalSince(now) > Self.pause
    }
}
