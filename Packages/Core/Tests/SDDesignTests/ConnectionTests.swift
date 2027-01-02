import Foundation
import SDCatalog
import SDCore
import SDExport
import SDPlan2D
import Testing

@testable import SDDesign

/// A bathroom next to a hallway, 3 by 2.5 m.
private func bathroom() throws -> Floor {
    var floor = try FloorBuilder().build(
        name: "Ground Floor", elevation: 0,
        rooms: [
            .init("Bathroom", .bathroom, x: 0...3, y: 0...2.5), .init("Hall", .hallway, x: 0...3, y: 2.5...4),
        ])
    try floor.addOpening(.door, at: [0.8, 2.5], width: 0.8, height: 2.05)
    return floor
}

private func put(_ id: String, _ floor: Floor, _ position: PlanPoint, angle: Double = 0) throws -> PlacedItem
{
    var item = try #require(Catalog.item(id)).placed(on: floor.id, at: position)
    item.angle = angle
    return item
}

private func suggested(_ project: Project, _ wishes: ConnectionWishes = .init()) -> [ConnectionSuggestion] {
    project.building.floors.flatMap { ConnectionPlanner.suggestions(for: $0, project.items, wishes) }
}

struct ConnectionTests {
    @Test(arguments: DemoHome.allCases)
    func suggestionsAreOnWallsAndOutOfTheWay(home: DemoHome) {
        var project = home.makeFurnishedProject()
        let before = DesignChecker.findings(in: project)
        let new = suggested(project)
        #expect(new.count > 20)
        project.items += new.map(\.item)
        // Nothing on a window, behind a wardrobe, by the tub or on top of each other.
        let added = DesignChecker.findings(in: project).filter { !before.contains($0) }.map(\.title)
        #expect(added == [])
        for entry in ConnectionList(project.building, project.items).entries {
            #expect(entry.room != nil)
            #expect(entry.item.mount != .wall || entry.wall != nil, "\(entry.item.name) is not on a wall")
            #expect(entry.item.mount == .wall || entry.distances.count == 2)
        }
        // Asked again, there is nothing left to add.
        #expect(suggested(project) == [])
    }

    @Test func onlyWhatIsWished() {
        let project = DemoHome.apartment.makeFurnishedProject()
        var wishes = ConnectionWishes()
        wishes.topics = [.beds]
        wishes.heights.bedside = 0.7
        let new = suggested(project, wishes)
        #expect(!new.isEmpty)
        #expect(new.allSatisfy { $0.topic == .beds })
        let heights = new.filter { $0.item.connection == .socket }.map(\.item.middleHeight)
        #expect(heights.allSatisfy { abs($0 - 0.7) < 1e-9 })
    }

    @Test func sizesCountFromFinishedCorners() throws {
        var floor = try bathroom()
        for wall in floor.walls.indices { floor.walls[wall].buildUp = [.positive: 0.02, .negative: 0.02] }
        let room = floor.rooms[0]
        let side = try #require(floor.sides(of: room, .finished).first)
        var socket = try put("point-socket-1", floor, side.start + side.direction * 0.7)
        socket = ItemSnapper(Surroundings(floor, [])).snap(socket, hugsWalls: true, reach: 0).item
        let list = ConnectionList(Building(floors: [floor]), [socket])
        let entry = try #require(list.entries.first)
        #expect(entry.wall == "A")
        #expect(abs(try #require(entry.fromLeft) + (try #require(entry.fromRight)) - side.length) < 1e-9)
        #expect(abs(try #require(entry.fromLeft) - 0.7) < 0.051)
        #expect(abs(entry.item.middleHeight - 0.3) < 1e-9)
    }

    @Test func findsWhatCannotBe() throws {
        let floor = try bathroom()
        let tub = try put("bathtub", floor, [1.5, 0.45])
        let face = try #require(
            Surroundings(floor, []).faces.first { $0.room == floor.rooms[0].id && $0.normal.y > 0.9 })
        func at(_ id: String, _ place: PlanPoint) throws -> PlacedItem {
            let item = try put(id, floor, place)
            return ItemSnapper(Surroundings(floor, [])).snap(item, hugsWalls: true, reach: 0).item
        }
        func kinds(_ items: [PlacedItem]) -> [Finding] {
            DesignChecker.findings(on: floor, items).filter { $0.kind == .connection }
        }
        let high = try at("point-socket-1", [1.5, face.start.y])
        #expect(kinds([tub, high]).count == 1)
        #expect(kinds([high]) == [])
        // Water belongs there.
        #expect(kinds([tub, try at("point-water-cold", [1.5, face.start.y])]) == [])
        #expect(kinds([high, try at("point-network-1", [1.53, face.start.y])]).count == 1)
        #expect(kinds([try at("point-switch-1", [0.8, 2.4])]).count == 1)
    }

    /// Furniture stands in front of sockets, and nobody counts them as furniture.
    @Test func connectionsAreNoFurniture() throws {
        var project = DemoHome.apartment.makeFurnishedProject()
        let before = (Schedules.furniture(project), DesignChecker.findings(in: project))
        let floor = project.building.floors[0]
        let sofa = try #require(Catalog.item("sofa-2"))
        let spot = ItemSpots(floor, project.items).place(sofa, in: floor.rooms[0])
        project.items += suggested(project).map(\.item)
        #expect(Schedules.furniture(project) == before.0)
        let again = ItemSpots(floor, project.items).place(sofa, in: floor.rooms[0])
        #expect(again.position == spot.position)
        #expect(Schedules.connections(project, .metric).sections.count == floor.rooms.count)
    }

    @Test func wallsTakeThemAlong() throws {
        let floor = try bathroom()
        let face = try #require(
            Surroundings(floor, []).faces.first { $0.room == floor.rooms[0].id && $0.normal.x < -0.9 })
        var socket = try put("point-socket-2", floor, face.point(at: 1))
        socket = ItemSnapper(Surroundings(floor, [])).snap(socket, hugsWalls: true, reach: 0).item
        var wider = floor
        for wall in wider.walls.indices {
            if wider.walls[wall].start.x > 2.9 { wider.walls[wall].start.x += 0.2 }
            if wider.walls[wall].end.x > 2.9 { wider.walls[wall].end.x += 0.2 }
        }
        let moved = ItemFollower.follow([socket], from: .init(floors: [floor]), to: .init(floors: [wider]))
        #expect(abs(try #require(moved.first).position.x - socket.position.x - 0.2) < 1e-6)
    }

    /// Typed on the card: how far from the corner its middle is.
    @Test func exactPlaces() throws {
        let floor = try bathroom()
        let building = Building(floors: [floor])
        for face in Surroundings(floor, []).faces.filter({ $0.room == floor.rooms[0].id }) {
            var socket = try put("point-socket-2", floor, face.point(at: 1))
            socket = ItemSnapper(Surroundings(floor, [])).snap(socket, hugsWalls: true, reach: 0).item
            let entry = try #require(ConnectionList(building, [socket]).entries.first)
            let length = try #require(entry.fromLeft) + (try #require(entry.fromRight))
            let moved = try #require(ConnectionList(building, [entry.moved(fromLeft: 0.4)]).entries.first)
            #expect(abs(try #require(moved.fromLeft) - 0.4) < 1e-6)
            let other = try #require(ConnectionList(building, [entry.moved(fromRight: 0.5)]).entries.first)
            #expect(abs(try #require(other.fromRight) - 0.5) < 1e-6)
            // Seen from the room, left is left.
            #expect((moved.item.position - other.item.position).dot(socket.along) < 0)
            // Never into the corner.
            let last = entry.moved(fromLeft: 20)
            let end = try #require(ConnectionList(building, [last]).entries.first?.fromLeft)
            #expect(abs(end - (length - socket.size.x / 2)) < 1e-6)
        }
    }

    @Test func heatingFillsTheRoom() throws {
        let item = try #require(Catalog.item("point-floor-heating"))
        for home in DemoHome.allCases {
            for floor in home.makeFurnishedProject().building.floors {
                for room in floor.rooms {
                    let heating = try #require(FloorHeating.fitted(item, in: room, of: floor))
                    let outline = floor.outline(of: room, .finished)
                    #expect(
                        heating.footprint.allSatisfy { PlanGeometry.contains(outline, $0) }, "\(room.name)")
                    let share = heating.size.x * heating.size.z / abs(PlanGeometry.signedArea(outline))
                    #expect(share > 0.4, "\(room.name): \(share)")
                }
            }
        }
    }

    /// Set CONNECTIONS to a folder to look at the pages.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CONNECTIONS"] != nil))
    func drawPages() throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["CONNECTIONS"]!)
        var project = DemoHome.apartment.makeFurnishedProject()
        project.items += suggested(project).map(\.item)
        var plan = ExportPlan(.custom)
        for index in plan.entries.indices {
            plan.entries[index].isIncluded = [.connections, .elevations].contains(plan.entries[index].part)
        }
        let pages = DocumentLayout.pages(of: project, plan, .init(date: "2 January 2027", version: "0.6.0"))
        for (index, page) in pages.enumerated() {
            try SVGWriter.svg(page.drawing, scale: 1, frame: (.zero, page.size)).write(
                to: folder.appending(path: String(format: "%02d.svg", index)), atomically: true,
                encoding: .utf8)
        }
    }
}
