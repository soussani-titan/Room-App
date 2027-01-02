import Foundation
import SDCatalog
import SDCore
import SDPlan2D
import Testing

@testable import SDDesign

struct FurnisherTests {
    private static func furnished(_ home: DemoHome, _ style: RoomStyle) async -> (Project, [FurnishedRoom]) {
        let project = home.makeProject()
        let wishes = FurnishingWishes(style)
        var rooms: [FurnishedRoom] = []
        for room in project.building.floors.flatMap(\.rooms) {
            rooms += await project.furnisher(for: room.id, wishes)?.proposals(1) ?? []
        }
        var result = project
        if let edit = project.furnishing(rooms, wishes, asDesign: nil) { result.apply(edit, at: .now) }
        return (result, rooms)
    }

    @Test func everythingNamedExists() {
        for type in RoomType.allCases {
            for want in Recipe(for: type, area: 40, eatsElsewhere: false).wants {
                for id in want.sizes.flatMap(\.ids) {
                    let item = Catalog.item(id)
                    #expect(item != nil, "\(id)")
                    #expect(item.flatMap(FurnishingRole.init) == want.role, "\(id)")
                }
            }
        }
        for palette in RoomPalette.all {
            for id in [palette.walls, palette.wallTiles] + [palette.accentWall].compactMap({ $0 }) {
                #expect(Coverings.item(id, for: .wall) != nil, "\(id)")
            }
            for id in [palette.floor, palette.floorTiles] {
                #expect(Coverings.item(id, for: .floor) != nil, "\(id)")
            }
        }
        #expect(Set(RoomPalette.all.map(\.id)).count == RoomPalette.all.count)
        #expect(RoomStyle.allCases.allSatisfy { $0.palettes.count >= 2 })
    }

    @Test(arguments: DemoHome.allCases)
    func aHomeIsFurnishedWithoutProblems(_ home: DemoHome) async {
        let (project, rooms) = await Self.furnished(home, .modern)
        let problems = DesignChecker.findings(in: project).filter { $0.severity == .problem }
        #expect(problems.isEmpty, "\(problems.map(\.title))")
        for room in project.building.floors.flatMap(\.rooms) {
            let roles = Set(rooms.first { $0.id == room.id }?.added.compactMap(FurnishingRole.init) ?? [])
            switch room.type {
            case .living: #expect(roles.isSuperset(of: [.sofa, .lowTable, .ceilingLight]), "\(room.name)")
            case .bedroom: #expect(roles.isSuperset(of: [.bed, .wardrobe]), "\(room.name)")
            case .kitchen: #expect(roles.contains(.kitchen), "\(room.name)")
            default: break
            }
        }
    }

    /// What no one would do, although it fits.
    @Test func aLivingRoomMakesSense() async throws {
        for home in DemoHome.allCases {
            let project = home.makeProject()
            let floor = project.building.floors[0]
            let room = try #require(floor.rooms.first { $0.type == .living })
            let ideas = await project.furnisher(for: room.id, FurnishingWishes(.modern))?.proposals() ?? []
            #expect(ideas.count > 1)
            for idea in ideas {
                let sofa = try #require(idea.added.first { FurnishingRole($0) == .sofa })
                for item in idea.added {
                    let way = item.position - sofa.position
                    switch FurnishingRole(item) {
                    case .screen: #expect(way.dot(sofa.front) > 1, "\(home): the screen is behind the sofa")
                    case .chair:
                        #expect(
                            idea.added.contains {
                                FurnishingRole($0) == .diningTable
                                    && ($0.position - item.position).length < 1.6
                            })
                    case .pendant:
                        #expect(
                            idea.added.contains {
                                FurnishingRole($0) == .diningTable
                                    && ($0.position - item.position).length < 0.01
                            })
                    case .diningTable:
                        let rug = idea.added.first { FurnishingRole($0) == .rug }
                        #expect(rug?.overlaps(item) != true, "\(home): the table is on the rug")
                    default: break
                    }
                }
            }
        }
    }

    /// The lamp used to hang in the middle of the room.
    @Test func aPendantHangsOverTheTable() throws {
        let floor = DemoHome.studio.makeProject().building.floors[0]
        let room = try #require(floor.rooms.first)
        let table = ItemSpots(floor, []).place(try #require(Catalog.item("dining-table-4")), in: room)
        let lamp = ItemSpots(floor, [table]).place(try #require(Catalog.item("pendant-dome")), in: room)
        #expect((lamp.position - table.position).length < 0.01)
    }

    @Test func theSameQuestionHasTheSameAnswer() async throws {
        let project = DemoHome.apartment.makeProject()
        let room = try #require(
            project.building.floors[0].rooms.first { $0.type == .kids || $0.type == .bedroom })
        func look() async -> [[String]] {
            (await project.furnisher(for: room.id, FurnishingWishes(.japandi))?.proposals() ?? []).map {
                idea in
                idea.added.map { "\($0.catalogID) \($0.position) \($0.angle)" }
            }
        }
        let first = await look()
        #expect(!first.isEmpty)
        #expect(await look() == first)
    }

    @Test func whatIsThereStaysAndIsNotAddedTwice() async throws {
        let project = DemoHome.apartment.makeFurnishedProject()
        let room = try #require(project.building.floors[0].rooms.first { $0.type == .living })
        var wishes = FurnishingWishes(.classic)
        let adding = try #require(await project.furnisher(for: room.id, wishes)?.proposals().first)
        #expect(adding.removed.isEmpty)
        #expect(!adding.added.contains { [.sofa, .screen, .rug].contains(FurnishingRole($0)) })

        wishes.keepsFurniture = false
        let anew = try #require(await project.furnisher(for: room.id, wishes)?.proposals())
        #expect(anew.count > 1)
        #expect(anew[0].added.contains { FurnishingRole($0) == .sofa })
        let gone = project.items.filter { anew[0].removed.contains($0.id) }
        #expect(gone.contains { FurnishingRole($0) == .sofa })
        #expect(gone.allSatisfy(Furnisher.isLoose))
    }

    @Test func aNewDesignLeavesTheOldOneAlone() async throws {
        var project = DemoHome.studio.makeFurnishedProject()
        let before = project.items
        let room = try #require(project.building.floors[0].rooms.first)
        var wishes = FurnishingWishes(.industrial)
        wishes.hasFurniture = false
        let rooms = try #require(await project.furnisher(for: room.id, wishes)?.proposals())
        let edit = try #require(project.furnishing(rooms, wishes, asDesign: "Industrial"))
        let old = project.activeDesign
        project.apply(edit, at: .now)
        #expect(project.designs.count == 2)
        #expect(project.design(old)?.items == before)
        #expect(project.items.map(\.id) == before.map(\.id))
        #expect(project.items != before)
        #expect(project.surfaces.contains { $0.id == room.id })
    }

    @Test func aKitchenTakesTheColorsOfThePalette() async throws {
        var project = DemoHome.apartment.makeFurnishedProject()
        let kitchen = try #require(project.kitchens.first)
        var wishes = FurnishingWishes(.industrial)
        wishes.hasFurniture = false
        let rooms = try #require(await project.furnisher(for: kitchen.room, wishes)?.proposals())
        project.apply(try #require(project.furnishing(rooms, wishes, asDesign: nil)), at: .now)
        let palette = try #require(RoomPalette.item(wishes.palette))
        #expect(project.kitchens[0].style.fronts.tint == palette.kitchen)
        let fronts = project.items.filter {
            $0.group == kitchen.id && $0.finish(.front).tint == palette.kitchen
        }
        #expect(fronts.count > 2)
    }

    /// Set FURNISHED to a folder to look at the plans.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FURNISHED"] != nil))
    func drawPlans() async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["FURNISHED"]!)
        for home in DemoHome.allCases {
            let project = home.makeProject()
            for floor in project.building.floors {
                for room in floor.rooms {
                    for style in [RoomStyle.scandinavian, .classic] {
                        let clock = ContinuousClock()
                        let start = clock.now
                        let all =
                            await project.furnisher(for: room.id, FurnishingWishes(style))?.proposals() ?? []
                        let time = clock.now - start
                        print(
                            home, room.name, style, time, all.map { ($0.score * 100).rounded() / 100 },
                            all.first?.findings.map { "\($0.severity) \($0.title)" } ?? [])
                        for (index, plan) in all.enumerated() {
                            let alone = try #require(floor.keeping([room.id]))
                            var options = FloorPlan.Options(scale: 60, showsDimensions: index == 0)
                            options.items = plan.added
                            let bounds = try #require(
                                PlanGeometry.bounds(alone.walls.flatMap { [$0.start, $0.end] }))
                            let svg = SVGWriter.svg(
                                FloorPlan.drawing(of: alone, options), scale: 60,
                                frame: (bounds.min - [0.4, 0.4], bounds.max + [0.4, 0.4]))
                            try Data(svg.utf8).write(
                                to: folder.appending(path: "\(home)-\(room.name)-\(style)-\(index).svg"))
                        }
                    }
                }
            }
        }
    }
}
