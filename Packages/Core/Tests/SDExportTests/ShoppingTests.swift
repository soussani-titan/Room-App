import Foundation
import SDCatalog
import SDCore
import SDDesign
import SDPlan2D
import Testing

@testable import SDExport

struct ShoppingTests {
    /// 4 by 5 m and 2.5 m high, without doors or windows.
    private func box() throws -> Project {
        var project = Project(name: "Box")
        project.building = Building(floors: [
            try FloorBuilder().build(
                name: "Ground Floor", elevation: 0, rooms: [.init("Living Room", .living, x: 0...4, y: 0...5)]
            )
        ])
        return project
    }

    private func line(_ project: Project, _ name: String) throws -> ShoppingList.Line {
        try #require(ShoppingList(project).lines.first { $0.name == name })
    }

    @Test func paintIsBoughtByTheLitre() throws {
        var project = try box()
        let room = project.building.floors[0].rooms[0]
        var surfaces = project.surfaces(of: room.id)
        surfaces.ceiling = Covering(.paint, 0xFAFAF7)
        project.apply(.setSurfaces(room.id, surfaces), at: .now)
        // 20 m² twice, 10 m² for each litre.
        let area = project.building.floors[0].area(of: room, .finished)
        var paint = try line(project, "Pure White")
        #expect(abs(paint.amount - area * 2 / 10) < 1e-9)
        #expect(paint.cost == nil)

        var shopping = Shopping()
        shopping.coats = 3
        shopping.coverage = 8
        shopping.set(.init(price: 30, pack: 2.5), for: paint.id)
        project.apply(.setShopping(shopping), at: .now)
        paint = try line(project, "Pure White")
        #expect(abs(paint.amount - area * 3 / 8) < 1e-9)
        // 7.2 litres are three cans.
        #expect(paint.packs == 3)
        #expect(paint.cost == 90)
    }

    @Test func tilesComeInBoxes() throws {
        var project = try box()
        let room = project.building.floors[0].rooms[0]
        var surfaces = project.surfaces(of: room.id)
        surfaces.floor = Covering(.tiles, 0xCBC9C4, pieces: .init(0.5, 0.5, joint: 0.003))
        project.apply(.setSurfaces(room.id, surfaces), at: .now)
        let area = project.building.floors[0].area(of: room, .finished)
        let tiles = try #require(ShoppingList(project).lines.first { $0.pieces != nil })
        #expect(abs(tiles.amount - area * 1.1) < 1e-9)
        #expect(tiles.pieces == Int((area * 1.1 / 0.25).rounded(.up)))
        // Along all walls, with a tenth for the corners.
        let around = project.building.floors[0].sides(of: room, .finished).reduce(0) { $0 + $1.length }
        #expect(abs(try line(project, "Skirting Boards").amount - around * 1.1) < 1e-9)

        var shopping = Shopping()
        shopping.set(.init(price: 20), for: tiles.id)
        project.apply(.setShopping(shopping), at: .now)
        #expect(abs(ShoppingList(project).total - area * 1.1 * 20) < 1e-6)
    }

    @Test(arguments: DemoHome.allCases)
    func everythingIsThereOnceAndRoomsAddUp(home: DemoHome) throws {
        var project = home.makeFurnishedProject()
        let list = ShoppingList(project)
        #expect(Set(list.lines.map(\.id)).count == list.lines.count)
        #expect(list.withoutPrice == list.lines.count)
        #expect(list.byRoom.isEmpty)
        let furniture = list.lines(.furniture).reduce(0) { $0 + $1.amount }
        let kitchens = Set(project.kitchens.map(\.id))
        let own = project.items.furniture.count { item in
            let isKitchen =
                item.group.map(kitchens.contains) == true && item.catalogItem?.category == .kitchen
            return !item.isHidden && !isKitchen
        }
        #expect(furniture == Double(own))
        #expect(list.lines(.kitchens).count == project.kitchens.count)

        var shopping = Shopping()
        for line in list.lines { shopping.set(.init(price: 7), for: line.id) }
        let first = try #require(list.lines.first)
        shopping.set(.init(price: 7, isThere: true), for: first.id)
        project.apply(.setShopping(shopping), at: .now)
        let priced = ShoppingList(project)
        #expect(priced.withoutPrice == 0)
        #expect(abs(priced.byRoom.reduce(0) { $0 + $1.cost } - priced.total) < 1e-6)
        #expect(abs(priced.total - priced.toPay - first.amount * 7) < 1e-6)
    }

    /// A price belongs to the thing, wherever it stands and in whatever colour.
    @Test func pricesFollow() throws {
        var project = DemoHome.apartment.makeFurnishedProject()
        let sofa = try #require(project.items.first { $0.catalogID.hasPrefix("sofa") })
        func own() throws -> ShoppingList.Line {
            try #require(ShoppingList(project).lines.first { $0.name == sofa.name })
        }
        var shopping = Shopping()
        shopping.set(.init(price: 499, link: "https://www.example.com/sofa"), for: try own().id)
        project.apply(.setShopping(shopping), at: .now)
        var moved = sofa
        moved.position += [0.3, 0.2]
        moved.colors[.cushions] = Tint(0x336699)
        project.apply(.changeItems([moved], removed: []), at: .now)
        #expect(try own().cost == 499)
        // Undo and older versions bring back furniture, not prices.
        #expect(project.copy(named: "Copy").shopping == project.shopping)
        let data = try JSONEncoder().encode(project)
        #expect(try JSONDecoder().decode(Project.self, from: data).shopping == shopping)
    }

    @Test func pricesAsPeopleTypeThem() {
        for (text, value) in [
            ("1299", 1299), ("12,5", 12.5), ("12.50", 12.5), ("1.299,50", 1299.5), ("1,299.50", 1299.5),
            ("0", 0),
            (",5", 0.5), ("3.", 3), ("1’299.00", 1299),
        ] {
            #expect(ShoppingList.parse(text) == value, "\(text)")
        }
        #expect(ShoppingList.parse("1,299", isPrice: true) == 1299)
        #expect(ShoppingList.parse("1.299", isPrice: true) == 1299)
        #expect(ShoppingList.parse("1.299,5", isPrice: true) == 1299.5)
        #expect(ShoppingList.parse("0.125", isPrice: true) == 0.125)
        #expect(ShoppingList.parse("2.131") == 2.131)
        #expect(ShoppingList.Unit.piece.text(1, .metric) == "1 pc")
        #expect(ShoppingList.Unit.piece.text(3, .metric) == "3 pcs")
        #expect(ShoppingList.parse("") == nil)
        #expect(ShoppingList.parse(".") == nil)
    }

    @Test func tablesForPaperAndSpreadsheets() throws {
        var project = DemoHome.apartment.makeFurnishedProject()
        let list = ShoppingList(project)
        let sofa = try #require(list.lines.first { $0.name.contains("Sofa") })
        var shopping = Shopping()
        shopping.currency = "CHF"
        shopping.set(
            .init(price: 1_299.5, link: "https://www.example.com/a/b?c=1", text: "in green"), for: sofa.id)
        project.apply(.setShopping(shopping), at: .now)
        let table = Schedules.shopping(project, .metric)
        let row = try #require(table.sections.flatMap(\.rows).first { $0[0] == .text(sofa.title(.metric)) })
        #expect(row[3] == .money(1_299.5))
        #expect(Table.string(row[6], .metric) == "example.com")
        let csv = CSVWriter.csv(table, units: .metric)
        #expect(csv.contains("Cost (CHF)"))
        #expect(csv.contains("1299.50"))
        #expect(csv.contains("https://www.example.com/a/b?c=1"))
        #expect(!Schedules.costs(project).isEmpty)
        // By the square foot, the price is for a square foot.
        let floor = try #require(list.lines.first { $0.unit == .squareMetre })
        shopping.set(.init(price: 10.7639), for: floor.id)
        project.apply(.setShopping(shopping), at: .now)
        let priced = try #require(ShoppingList(project).lines.first { $0.id == floor.id })
        #expect(abs(try #require(priced.price(.imperial)) - 1) < 1e-3)
    }

    /// Set SHOPPING to a folder to look at the pages.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SHOPPING"] != nil))
    func drawPages() throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["SHOPPING"]!)
        var project = DemoHome.apartment.makeFurnishedProject()
        let floor = project.building.floors[0]
        let points = ConnectionPlanner.suggestions(for: floor, project.items, .init()).map(\.item)
        project.items += points
        var shopping = Shopping()
        for (index, line) in ShoppingList(project).lines.enumerated() where index % 5 != 0 {
            let pack: Double? = line.unit == .litre ? 2.5 : line.unit == .squareMetre ? 1.44 : nil
            shopping.set(
                .init(
                    price: Double(index * 7 % 40) * 9.5 + 4.9, pack: pack,
                    link: index % 3 == 0 ? "https://www.example.com/things/\(index)" : nil,
                    text: index % 4 == 0 ? "ask for the other colour" : nil, isThere: index % 7 == 0),
                for: line.id)
        }
        project.apply(.setShopping(shopping), at: .now)
        var plan = ExportPlan(.custom)
        for index in plan.entries.indices {
            plan.entries[index].isIncluded = plan.entries[index].part == .shopping
        }
        let pages = DocumentLayout.pages(of: project, plan, .init(date: "2 January 2027", version: "0.6.0"))
        for (index, page) in pages.enumerated() {
            try SVGWriter.svg(page.drawing, scale: 1, frame: (.zero, page.size)).write(
                to: folder.appending(path: String(format: "%02d.svg", index)), atomically: true,
                encoding: .utf8)
        }
    }
}
