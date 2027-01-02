import Foundation
import SDCore
import SDPersistence
import Testing

struct BackupReminderTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ count: Double) -> Date { start.addingTimeInterval(count * 86_400) }

    private func project(changed: Double = 0) -> Project {
        var project = Project(
            name: "Home", createdAt: start, building: DemoHome.studio.makeProject().building)
        project.modifiedAt = day(changed)
        return project
    }

    @Test func asksOnceAMonth() {
        var reminder = BackupReminder(lastBackup: nil, lastDismissed: nil)
        #expect(!reminder.isDue([project()], now: day(29)))
        #expect(reminder.isDue([project()], now: day(31)))
        reminder.lastDismissed = day(31)
        #expect(!reminder.isDue([project()], now: day(60)))
        #expect(reminder.isDue([project()], now: day(62)))
    }

    @Test func staysQuietWithoutChanges() {
        let reminder = BackupReminder(lastBackup: day(10), lastDismissed: nil)
        #expect(!reminder.isDue([project(changed: 5)], now: day(400)))
        #expect(reminder.isDue([project(changed: 20)], now: day(41)))
        #expect(!reminder.isDue([project(changed: 20)], now: day(39)))
    }

    @Test func emptyProjectsAreNothingToLose() {
        let reminder = BackupReminder(lastBackup: nil, lastDismissed: nil)
        #expect(!reminder.isDue([Project(name: "Empty", createdAt: start)], now: day(100)))
        #expect(!reminder.isDue([], now: day(100)))
    }

    @Test func aWrongClockDoesNotSilenceIt() {
        let reminder = BackupReminder(lastBackup: nil, lastDismissed: day(3650))
        #expect(reminder.isDue([project()], now: day(40)))
    }
}
