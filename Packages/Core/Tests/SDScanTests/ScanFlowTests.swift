import Foundation
import SDCore
import Testing

@testable import SDScan

private let start = Date(timeIntervalSince1970: 1_800_000_000)

/// Feeds events and keeps the clock.
private struct Driver {
    var flow: ScanFlow
    var now = start

    init(existing: [UUID] = []) { flow = ScanFlow(now: start, existing: existing) }

    mutating func wait(_ seconds: Int) -> [ScanFlow.Action] {
        (0..<seconds).flatMap { _ -> [ScanFlow.Action] in
            now += 1
            return flow.handle(.clock(now))
        }
    }

    /// Scans a good room and returns its id.
    mutating func scanRoom() -> UUID {
        _ = flow.handle(.roomChanged(walls: 4))
        _ = wait(30)
        return flow.current!.id
    }
}

@Test func roomsAreSplitAtDoorwaysAndProcessedWhileScanningGoesOn() {
    var driver = Driver()
    #expect(driver.flow.phase == .locating(resuming: false))
    let began = driver.flow.handle(.tracking(.normal))
    let first = driver.scanRoom()
    #expect(began == [.startCapture(first)])
    #expect(driver.flow.handle(.leftThroughDoorway) == [.stopCapture])
    #expect(driver.flow.handle(.leftThroughDoorway) == [], "Only one stop per part")
    let next = driver.flow.handle(.captureEnded(nil))
    let second = driver.flow.current!.id
    #expect(next == [.process(first), .startCapture(second)])
    #expect(driver.flow.isProcessing)
    _ = driver.scanRoom()
    #expect(driver.flow.handle(.finishTapped) == [.stopCapture])
    #expect(driver.flow.handle(.captureEnded(nil)) == [.process(second)])
    #expect(driver.flow.handle(.processed(second)) == [], "The first is still being processed")
    #expect(driver.flow.handle(.lost(first, .noWalls)) == [.buildHome])
    #expect(driver.flow.readyCount == 1)
    _ = driver.flow.handle(.homeBuilt)
    #expect(driver.flow.phase == .finished)
}

@Test func walkingThroughAHallwayLeavesNothingBehind() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    let first = driver.flow.current!.id
    _ = driver.wait(3)
    _ = driver.flow.handle(.leftThroughDoorway)
    let actions = driver.flow.handle(.captureEnded(nil))
    #expect(actions == [.discard(first), .startCapture(driver.flow.current!.id)])
    #expect(driver.flow.parts.count == 1)
    #expect(driver.flow.loss == nil)
}

@Test func aRoomIsKeptEvenIfNoWallWasCountedOnTheWay() {
    for end in [ScanFlow.Event.nextRoomTapped, .finishTapped, .pauseTapped, .leftThroughDoorway] {
        var driver = Driver()
        _ = driver.flow.handle(.tracking(.normal))
        let first = driver.flow.current!.id
        _ = driver.wait(20)
        #expect(driver.flow.handle(end) == [.stopCapture])
        #expect(driver.flow.handle(.captureEnded(nil)).first == .process(first))
        #expect(driver.flow.loss == nil)
    }
}

@Test func whatIsLostIsSaid() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    _ = driver.wait(2)
    _ = driver.flow.handle(.nextRoomTapped)
    _ = driver.flow.handle(.captureEnded(nil))
    #expect(driver.flow.loss == .tooShort)
    let second = driver.scanRoom()
    _ = driver.flow.handle(.nextRoomTapped)
    _ = driver.flow.handle(.captureEnded(nil))
    _ = driver.flow.handle(.lost(second, .unreadable("x")))
    #expect(driver.flow.loss == .unreadable("x"))
    #expect(driver.flow.readyCount == 0)
    let third = driver.scanRoom()
    _ = driver.flow.handle(.finishTapped)
    _ = driver.flow.handle(.captureEnded(nil))
    #expect(driver.flow.handle(.processed(third)) == [.buildHome])
    #expect(driver.flow.loss == nil)
}

@Test func doorwaysCanBeIgnored() {
    var driver = Driver()
    driver.flow.splitsAtDoorways = false
    _ = driver.flow.handle(.tracking(.normal))
    _ = driver.scanRoom()
    #expect(driver.flow.handle(.leftThroughDoorway) == [])
    #expect(driver.flow.handle(.nextRoomTapped) == [.stopCapture])
}

@Test func heatStopsTheScanAndBlocksResuming() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    let first = driver.scanRoom()
    #expect(driver.flow.handle(.heat(.serious)) == [])
    #expect(driver.flow.handle(.heat(.critical)) == [.stopCapture])
    #expect(driver.flow.handle(.captureEnded(.tooHot)) == [.process(first)])
    #expect(driver.flow.phase == .paused(.heat))
    #expect(driver.flow.handle(.resumeTapped) == [])
    _ = driver.flow.handle(.heat(.warm))
    #expect(driver.flow.handle(.resumeTapped).count == 1)
    #expect(driver.flow.phase == .scanning)
}

@Test func failuresKeepWhatWasScanned() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    let first = driver.scanRoom()
    // RoomPlan can stop by itself at any time.
    #expect(driver.flow.handle(.captureEnded(.tracking)) == [.process(first)])
    #expect(driver.flow.phase == .paused(.problem(.tracking)))
    _ = driver.flow.handle(.tracking(.limited))
    #expect(driver.flow.handle(.resumeTapped) == [.relocate])
    #expect(driver.flow.phase == .locating(resuming: true))
    #expect(driver.flow.handle(.tracking(.normal)).count == 1)

    // A heat stop that arrives while moving on to the next room must not start it.
    _ = driver.scanRoom()
    _ = driver.flow.handle(.nextRoomTapped)
    _ = driver.flow.handle(.captureEnded(.tooHot))
    #expect(driver.flow.phase == .paused(.heat))
}

@Test func pausesWinOverMovingOn() {
    for event in [ScanFlow.Event.interrupted, .heat(.critical), .pauseTapped] {
        var driver = Driver()
        _ = driver.flow.handle(.tracking(.normal))
        let first = driver.scanRoom()
        _ = driver.flow.handle(.leftThroughDoorway)
        #expect(driver.flow.handle(event) == [])
        #expect(driver.flow.handle(.captureEnded(nil)) == [.process(first)], "Must not start the next part")
    }
    var waiting = Driver()
    _ = waiting.flow.handle(.interrupted)
    #expect(waiting.flow.phase == .paused(.interruption))
}

@Test func afterAnInterruptionThePositionIsFoundAgainFirst() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    _ = driver.scanRoom()
    _ = driver.flow.handle(.interrupted)
    _ = driver.flow.handle(.captureEnded(nil))
    // Tracking may claim to be fine, but the coordinates can have moved.
    #expect(driver.flow.handle(.resumeTapped) == [.relocate])
    #expect(driver.flow.tracking == .unavailable)
    _ = driver.flow.handle(.positionLost)
    #expect(driver.flow.phase == .paused(.positionLost))
    #expect(driver.flow.handle(.resumeTapped) == [], "New rooms would not line up")
    let part = driver.flow.parts[0].id
    #expect(driver.flow.handle(.finishTapped) == [])
    #expect(driver.flow.handle(.processed(part)) == [.buildHome])
}

@Test func aShortUserPauseNeedsNoRelocation() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    _ = driver.scanRoom()
    _ = driver.flow.handle(.pauseTapped)
    _ = driver.flow.handle(.captureEnded(nil))
    #expect(driver.flow.handle(.resumeTapped) == [.startCapture(driver.flow.current!.id)])
}

@Test func unprocessedPartsFromACrashHoldBackTheHome() {
    let ids = [UUID(), UUID()]
    var flow = ScanFlow(now: start, existing: ids, unprocessed: [ids[1]])
    #expect(flow.handle(.finishTapped) == [])
    #expect(flow.handle(.processed(ids[1])) == [.buildHome])
}

@Test func interruptionsAndEarlyFinishesEndCleanly() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    let first = driver.scanRoom()
    #expect(driver.flow.handle(.interrupted) == [.stopCapture])
    #expect(driver.flow.handle(.finishTapped) == [], "Waits for the part that is closing")
    #expect(driver.flow.handle(.captureEnded(nil)) == [.process(first)])
    #expect(driver.flow.phase == .finishing)
    #expect(driver.flow.handle(.processed(first)) == [.buildHome])

    var untouched = Driver()
    #expect(untouched.flow.handle(.finishTapped) == [.buildHome])
    #expect(untouched.flow.handle(.captureEnded(nil)) == [])
}

@Test func resumingKeepsEarlierRooms() {
    let ids = [UUID(), UUID()]
    var driver = Driver(existing: ids)
    #expect(driver.flow.phase == .locating(resuming: true))
    #expect(driver.flow.readyCount == 2)
    #expect(driver.flow.handle(.removeTapped(ids[0])) == [.discard(ids[0])])
    _ = driver.flow.handle(.tracking(.normal))
    #expect(driver.flow.parts.count == 2)
    #expect(driver.flow.handle(.removeTapped(driver.flow.current!.id)) == [], "Not while scanning it")
}

@Test func longPartsAreCutAndBackgroundTimeIsIgnored() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    _ = driver.flow.handle(.roomChanged(walls: 4))
    driver.now += 3600
    #expect(driver.flow.handle(.clock(driver.now)) == [])
    _ = driver.wait(241)
    #expect(driver.flow.isPartLong)
    #expect(driver.wait(240).contains(.stopCapture))
}

@Test func trackingQualityIsMeasured() {
    var driver = Driver()
    _ = driver.flow.handle(.tracking(.normal))
    _ = driver.wait(30)
    _ = driver.flow.handle(.tracking(.limited))
    _ = driver.wait(10)
    #expect(abs(driver.flow.current!.goodTracking - 0.75) < 0.01)
}

@Test func tipsAreCalmButUrgentOnesAreImmediate() {
    var driver = Driver()
    var coach = ScanCoach()
    func tip(plainWalls: Bool = false) -> ScanCoach.Tip {
        coach.update(driver.flow, seesPlainWalls: plainWalls, now: driver.now)
        return coach.tip
    }
    #expect(tip() == .findPosition)
    _ = driver.flow.handle(.tracking(.normal))
    #expect(tip() == .showCorners)
    #expect(tip(plainWalls: true) == .showCorners, "Too soon to change")
    _ = driver.wait(3)
    #expect(tip(plainWalls: true) == .plainWalls)
    _ = driver.scanRoom()
    #expect(tip() == .keepGoing)
    _ = driver.flow.handle(.tracking(.limited))
    _ = driver.wait(1)
    #expect(tip() == .keepGoing, "Short dips aren't worth a message")
    _ = driver.wait(1)
    #expect(tip() == .trackingLost)
    _ = driver.flow.handle(.heat(.critical))
    #expect(tip() == .cooling)
}

@Test func onlyReallyLeavingCountsAsLeaving() {
    let door = DoorwayWatcher.Doorway(center: [2, 0], direction: [1, 0], width: 0.9)
    func walk(_ points: [PlanPoint]) -> Int {
        var watcher = DoorwayWatcher()
        return points.count { watcher.update(position: $0, doorways: [door]) }
    }
    #expect(walk([[2, 1], [2, 0.3], [2, -0.2], [2, -0.5], [2, -0.8], [2, -2]]) == 1)
    #expect(walk([[2, 1], [2, -0.3], [2, 0.4], [2, 1]]) == 0, "Leaned in and came back")
    #expect(walk([[4, 1], [4, -1], [4, -3]]) == 0, "Passed beside the door, not through it")
    #expect(walk([[2, 1], [2, -1]]) == 0, "One jump needs a second look")
    #expect(walk([[2, -2], [2, -0.1], [2, 0.3], [2, 0.9]]) == 1, "Works in both directions")
}
