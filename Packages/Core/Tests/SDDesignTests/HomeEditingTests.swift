import Foundation
import SDCore
import SDDesign
import SDSolve
import Testing

/// `#expect` can't take a call that changes something.
private func result<T>(_ value: T) -> T { value }

private func apartment() -> Floor { DemoHome.apartment.makeProject().building.floors[0] }

@Test(arguments: DemoHome.allCases)
func aCopiedFloorHasTheSameOuterWalls(demo: DemoHome) throws {
    var home = demo.makeProject().building
    home.floors = [home.floors[0]]
    let id = home.addFloor(above: true, copiesWalls: true, roomName: "Room")
    let floor = try #require(home.floors.last)
    #expect(floor.id == id)
    #expect(floor.name == "Floor 1")
    #expect(floor.elevation == 3)
    #expect(floor.rooms.count == 1)
    // One open room covers everything indoors and the inner walls.
    let inner = home.floors[0].rooms.reduce(0) { $0 + home.floors[0].area(of: $1) }
    let area = floor.area(of: floor.rooms[0])
    #expect(area > inner && area < inner * 1.12)
}

@Test func floorsStayInOrder() {
    var home = DemoHome.house.makeProject().building
    let basement = home.addFloor(above: false, copiesWalls: false, roomName: "Room")
    #expect(home.floors[0].id == basement)
    #expect(home.floors[0].name == "Basement")
    #expect(home.floors[0].elevation == -3)
    #expect(home.floor(below: home.floors[1].id)?.id == basement)
    #expect(home.floor(below: basement) == nil)
    // A new height between two floors takes the floors above along.
    #expect(result(home.setHeight(of: home.floors[1].id, aboveFloorBelow: 2.6)))
    #expect(home.floors.map(\.elevation).map { ($0 * 10).rounded() } == [-30, -4, 26])
    #expect(!result(home.setHeight(of: basement, aboveFloorBelow: 3)), "Nothing is below it")
    #expect(!result(home.setHeight(of: home.floors[1].id, aboveFloorBelow: 0.2)))
    home.deleteFloor(basement)
    #expect(home.floors.count == 2)
}

@Test func aMovedFloorKeepsItsPlaceInTheScan() throws {
    var floor = apartment()
    floor.scanFrame = PlanFrame(origin: [1.3, -2], angle: 0.4)
    let corner = floor.walls[3].start
    let world = try #require(floor.scanFrame).toWorld(corner)
    let moved = floor.moved(by: [2, -1], turnedBy: .pi / 2, around: [3, 3])
    #expect((moved.walls[3].start - corner).length > 1)
    #expect((try #require(moved.scanFrame).toWorld(moved.walls[3].start) - world).length < 1e-9)
    for (a, b) in zip(floor.rooms, moved.rooms) {
        #expect(abs(floor.area(of: a) - moved.area(of: b)) < 1e-9)
    }
}

@Test func balconiesAreOutdoors() throws {
    var home = DemoHome.apartment.makeProject().building
    let before = home.area
    // Drawn against the outer face of the bedroom wall.
    let id = try home.floors[0].addRoom(
        [[11.15, 0.5], [12.5, 0.5], [12.5, 3.5], [11.15, 3.5]], name: "Balcony", type: .balcony,
        height: 1.05)
    let floor = home.floors[0]
    let room = try #require(floor.rooms.first { $0.id == id })
    #expect(abs(home.area - before) < 1e-9)
    #expect(abs(home.outdoorArea - 1.35 * 3) < 0.15)
    let heights = Set(room.boundary.compactMap { floor.wall($0.wall)?.height })
    #expect(heights == [1.05, 2.7])
    // The house wall behind it is still a facade; the railing is not.
    let facades = floor.facades()
    let shared = try #require(room.boundary.first { floor.wall($0.wall)?.height == 2.7 })
    #expect(facades[shared.wall] == shared.side)
    #expect(room.boundary.count { facades[$0.wall] != nil } == 1)

    #expect(result(home.floors[0].setCeilingHeight(id, 0.9)))
    #expect(home.floors[0].wall(shared.wall)?.height == 2.7)
    #expect(result(home.floors[0].deleteRoom(id)))
    #expect(home.outdoorArea == 0)
    #expect(home.floors[0].walls.count == apartment().walls.count)
}

@Test func aHomeCanBeDrawnFromNothing() throws {
    var floor = Floor(name: "Ground Floor")
    _ = try floor.addRoom([[0, 0], [4, 0], [4, 3], [0, 3]], name: "A", type: .living, height: 2.6)
    // Drawn from the inner face of the next wall, as someone would who measured inside.
    _ = try floor.addRoom([[4.3, 0], [7, 0], [7, 3], [4.3, 3]], name: "B", type: .bedroom, height: 2.6)
    #expect(floor.walls.count == 7)
    #expect(abs(floor.area(of: floor.rooms[0]) - 12) < 1e-9)
    #expect(abs(floor.area(of: floor.rooms[1]) - 2.7 * 3) < 1e-9)
}
