import SDCore
import SDDesign
import SDExport
import Testing

@testable import SDPhoto

@Suite struct TourTests {
    @Test(arguments: DemoHome.allCases) func cameraStaysInTheRoom(_ home: DemoHome) throws {
        let project = home.makeFurnishedProject()
        let rooms = project.building.floors.flatMap { floor in
            floor.rooms.filter { !$0.type.isOutdoor }.map { (floor: floor, room: $0) }
        }
        let tour = Tour(project, rooms)
        #expect(tour.shots.map(\.room) == rooms.map(\.room.id))
        #expect(tour.duration == Double(rooms.count) * 6)
        for (shot, place) in zip(tour.shots, rooms) {
            let outline = place.floor.outline(of: place.room)
            var last = shot.view(at: 0)
            for step in 1...60 {
                let view = shot.view(at: Double(step) / 60)
                #expect(PlanGeometry.contains(outline, [view.eye.x, view.eye.z]), "\(place.room.name)")
                // Never faster than someone strolls.
                let way = view.eye - last.eye
                #expect((way * way).sum().squareRoot() < 0.06, "\(place.room.name)")
                last = view
            }
        }
        // Most rooms are large enough to move in.
        #expect(tour.shots.count { $0.way != .zero } * 2 > tour.shots.count)
    }

    @Test func timeLeadsThroughTheShots() throws {
        let project = DemoHome.studio.makeFurnishedProject()
        let floor = project.building.floors[0]
        let tour = Tour(project, floor.rooms.map { (floor: floor, room: $0) }, secondsPerShot: 4)
        #expect(tour.view(at: -1)?.shot.room == floor.rooms[0].id)
        #expect(tour.view(at: 4.1)?.shot.room == floor.rooms[1].id)
        #expect(tour.view(at: 999)?.shot.room == floor.rooms.last?.id)
        #expect(Tour(project, []).view(at: 0) == nil)
    }
}
