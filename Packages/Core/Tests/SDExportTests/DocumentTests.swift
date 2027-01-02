import Foundation
import SDCatalog
import SDCore
import SDDesign
import SDPlan2D
import Testing

@testable import SDExport

private let home = DemoHome.apartment.makeFurnishedProject()
private let imprint = DocumentLayout.Imprint(date: "1 May 2026", version: "1.0")

/// Set EXPORT_SAMPLES to a folder to keep the files and open them elsewhere.
private func keep(_ name: String, _ data: () throws -> Data) throws {
    guard let folder = ProcessInfo.processInfo.environment["EXPORT_SAMPLES"] else { return }
    try data().write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
}

private func texts(_ page: Page) -> [Drawing.Text] {
    page.drawing.items.compactMap { if case .text(let text) = $0.shape { text } else { nil } }
}

@Test(arguments: ExportPlan.Paper.allCases, ExportPlan.Orientation.allCases)
func everythingStaysOnThePaper(paper: ExportPlan.Paper, orientation: ExportPlan.Orientation) throws {
    for demo in DemoHome.allCases {
        // Feet change the scales and the texts, not the layout, so one paper is enough for them.
        for units in paper == .letter && orientation == .automatic ? UnitSystem.allCases : [.metric] {
            var plan = ExportPlan(.book, units: units)
            plan.paper = paper
            plan.orientation = orientation
            let project = demo.makeFurnishedProject()
            let pages = DocumentLayout.pages(of: project, plan, imprint)
            #expect(pages.count > 6)
            for (index, page) in pages.enumerated() {
                let bounds = try #require(PlanGeometry.bounds(page.drawing.points))
                #expect(bounds.min.x >= 20 && bounds.min.y >= 20, "\(page.title)")
                #expect(
                    bounds.max.x <= page.size.x - 20 && bounds.max.y <= page.size.y - 20, "\(page.title)")
                let all = texts(page).map(\.string)
                #expect(all.contains(DocumentLayout.disclaimer))
                #expect(all.contains("\(index + 1) / \(pages.count)"))
                if units == .metric, orientation == .automatic, paper == .a4 {
                    try keep("\(demo)-\(index + 1).svg") {
                        Data(SVGWriter.svg(page.drawing, scale: 1, frame: (.zero, page.size)).utf8)
                    }
                }
            }
        }
    }
}

@Test func theContentsPointToTheRightPages() throws {
    let pages = DocumentLayout.pages(of: home, ExportPlan(.book), imprint)
    let cover = texts(pages[0])
    for (chapter, title) in [
        ("Floor Plans", "Ground Floor"), ("Furnished Plans", "Ground Floor, Furnished"), ("Rooms", "Rooms"),
        ("Walls, Room by Room", "Living Room, Walls"), ("Furniture", "Furniture"),
    ] {
        let page = try #require(pages.firstIndex { $0.title == title })
        let entry = try #require(cover.first { $0.string == chapter })
        #expect(cover.contains { $0.string == "\(page + 1)" && $0.position.y == entry.position.y })
    }
    #expect(cover.contains { $0.string == home.name })
}

@Test func plansKeepTheirScale() throws {
    let floor = home.building.floors[0]
    var plan = ExportPlan(.builder)
    let fit = DocumentLayout.fit(floor, plan)
    #expect(fit.isWide)
    #expect(fit.scale == 50)
    plan.scale = 100
    #expect(DocumentLayout.fit(floor, plan).scale == 100)
    plan.scale = 20
    #expect(DocumentLayout.fit(floor, plan).scale == 50)
    #expect(plan.advice(for: home).contains(.scaleTooLarge(floor: floor.name, used: 50)))

    // On paper at 1:100 a wall is a hundredth as long as in the home.
    plan.scale = 100
    plan.entries = [.init(part: .plans, isIncluded: true)]
    let page = DocumentLayout.pages(of: home, plan, imprint)[0]
    let walls = page.drawing.items.flatMap { item -> [PlanPoint] in
        if item.layer == .walls, case .polygon(let corners, _, _) = item.shape { corners } else { [] }
    }
    let real = floor.walls.flatMap { [$0.start, $0.end] }
    let drawn = try #require(PlanGeometry.bounds(walls))
    let extent = try #require(PlanGeometry.bounds(real))
    let width = (drawn.max.x - drawn.min.x) / 72 * 0.0254 * 100
    #expect(abs(width - (extent.max.x - extent.min.x)) < 0.5)
}

/// Every kind of furniture to measure, from the narrowest to the widest, fits its page.
@Test(arguments: BuiltIn.allCases) func builtInFurnitureHasPages(_ kind: BuiltIn) throws {
    for (width, height) in [(0.4, 2.5), (2.4, 2.5), (5.8, 2.4), (1.6, 0.74)] {
        for units in UnitSystem.allCases {
            var project = home
            let floor = project.building.floors[0]
            let size = SIMD3(width, height, 0.6)
            project.items = [
                .init(
                    catalogID: kind.catalogID, floor: floor.id, position: home.items[0].position, size: size,
                    joinery: .cabinet(kind.cabinet(size)))
            ]
            #expect(project.builtIns.count == 1)
            var plan = ExportPlan(.custom, units: units)
            plan.entries = [.init(part: .builtIns, isIncluded: true)]
            let page = try #require(DocumentLayout.pages(of: project, plan, imprint).first)
            let bounds = try #require(PlanGeometry.bounds(page.drawing.points))
            #expect(bounds.min.x >= 20 && bounds.min.y >= 20, "\(width) \(height)")
            #expect(
                bounds.max.x <= page.size.x - 20 && bounds.max.y <= page.size.y - 20, "\(width) \(height)")
            #expect(
                texts(page).contains { $0.string == "Closed" }
                    == (kind.rawValue.lowercased().contains("wardrobe")))
            if units == .metric {
                try keep("built-\(kind)-\(width).svg") {
                    Data(SVGWriter.svg(page.drawing, scale: 1, frame: (.zero, page.size)).utf8)
                }
            }
        }
    }
}

@Test func emptyHomesHaveNothingToExport() {
    let empty = Project(name: "Empty")
    for preset in ExportPlan.Preset.allCases {
        #expect(DocumentLayout.pages(of: empty, ExportPlan(preset), imprint).isEmpty)
        #expect(ExportPlan(preset).advice(for: empty).isEmpty)
    }
    let bare = DemoHome.apartment.makeProject()
    #expect(!ExportPlan(.book).parts(for: bare).contains(.furniture))
    #expect(ExportPlan(.book).parts(for: home).contains(.furniture))
}

@Test func onlyChosenRoomsAreExported() throws {
    let floor = home.building.floors[0]
    let room = try #require(floor.rooms.first { $0.name == "Bedroom" })
    var plan = ExportPlan(.book)
    plan.rooms = [room.id]
    let cut = plan.selected(from: home)
    #expect(cut.building.roomCount == 1)
    #expect(!cut.items.isEmpty && cut.items.count < home.items.count)
    #expect(Schedules.rooms(cut.building).sections.flatMap(\.rows).count == 1)
    #expect(plan.withoutPlaces == ExportPlan(.book))
}

@Test func choicesSurviveLaterVersions() throws {
    var plan = ExportPlan(.shopping, units: .imperial)
    plan.scale = 96
    plan.entries.move(from: 0, to: 2)
    let data = try JSONEncoder().encode(plan)
    #expect(try JSONDecoder().decode(ExportPlan.self, from: data) == plan)
    // As if it was saved before a part existed.
    plan.entries.removeAll { $0.part == .glb }
    let old = try JSONDecoder().decode(ExportPlan.self, from: JSONEncoder().encode(plan))
    #expect(old.entries.last == .init(part: .glb, isIncluded: false))
}

@Test func photosShowTheFullestRooms() throws {
    let home = DemoHome.apartment.makeFurnishedProject()
    var plan = ExportPlan(.preview)
    #expect(plan.parts(for: home) == [.photos, .film, .images, .page])
    let main = plan.photographed(in: home).map(\.room)
    #expect(main.count == 3)
    #expect(main.contains { $0.name == "Living Room" })
    #expect(!main.contains { $0.name == "Entry" })

    plan.photographsAll = true
    let indoors = home.building.floors.flatMap(\.rooms).filter { !$0.type.isOutdoor }
    #expect(plan.photographed(in: home).map(\.room.id) == indoors.map(\.id))
    plan.rooms = [main[0].id]
    #expect(plan.photographed(in: home).map(\.room.id) == [main[0].id])

    // Choices saved before there were photos.
    let data = try JSONEncoder().encode(plan)
    var saved = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    saved["photographsAll"] = nil
    let old = try JSONDecoder().decode(ExportPlan.self, from: JSONSerialization.data(withJSONObject: saved))
    #expect(!old.photographsAll)
}

extension [ExportPlan.Entry] {
    fileprivate mutating func move(from: Int, to: Int) { insert(remove(at: from), at: to) }
}

@Test func wallAreaLeavesOutOpenings() throws {
    let floor = Floor.rectangle(width: 4, depth: 3)
    let room = floor.rooms[0]
    let whole = Schedules.wallArea(of: room, in: floor, .raw)
    #expect(abs(whole - 2 * (4 + 3) * room.ceilingHeight) < 1e-6)
    var open = floor
    open.walls[0].openings = [Opening(kind: .window, center: 1.5, width: 1.2, height: 1, sill: 0.9)]
    #expect(abs(Schedules.wallArea(of: room, in: open, .raw) - (whole - 1.2)) < 1e-6)
}

extension Floor {
    /// A single room, measured inside.
    fileprivate static func rectangle(width: Double, depth: Double) -> Floor {
        let corners: [PlanPoint] = [[0, 0], [width, 0], [width, depth], [0, depth]]
        let walls = corners.indices.map {
            Wall(start: corners[$0], end: corners[($0 + 1) % 4], thickness: 0, height: 2.5)
        }
        let room = Room(
            name: "Room", type: .other, boundary: walls.map { .init(wall: $0.id, side: .positive) },
            ceilingHeight: 2.5)
        return Floor(name: "Ground Floor", walls: walls, rooms: [room])
    }
}

@Test func listsCountEverything() throws {
    let furniture = Schedules.furniture(home)
    let count = furniture.sections.flatMap(\.rows).reduce(0) { total, row in
        if case .count(let count) = row[1] { total + count } else { total }
    }
    #expect(count == home.items.count { !$0.isHidden })
    #expect(furniture.total?[1] == .count(count))
    let openings = Schedules.openings(home.building).sections.flatMap(\.rows)
    #expect(openings.count == home.building.floors.flatMap(\.walls).flatMap(\.openings).count)
    for row in furniture.sections.flatMap(\.rows) { #expect(row.count == furniture.columns.count) }
}

@Test func csvQuotesWhatItMust() {
    let table = Table(
        title: "Test", columns: [.init("Name"), .init("Width", .length), .init("Area", .area)],
        sections: [
            .init(title: "Living, \"big\"", rows: [[.text("=1+1"), .length(1.5), .area(10)]]),
            .init(title: "Küche", rows: [[.text("Two\nlines"), .none, .none]]),
        ])
    #expect(
        CSVWriter.csv(table, units: .metric)
            == "\u{feff}Room,Name,Width (m),Area (m²)\r\n\"Living, \"\"big\"\"\",'=1+1,1.500,10.00\r\n"
            + "Küche,\"Two\nlines\",,\r\n")
    #expect(CSVWriter.csv(table, units: .imperial).contains(",4.921,107.64\r\n"))
}

@Test func workbooksHaveASheetPerList() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).xlsx")
    defer { try? FileManager.default.removeItem(at: url) }
    let tables = [
        Schedules.rooms(home.building), Schedules.furniture(home), Schedules.openings(home.building),
    ]
    try XLSXWriter.write(tables, units: .metric, to: url)
    try keep("lists.xlsx") { try Data(contentsOf: url) }
    let zip = try ZipReader(url: url)
    #expect(zip.entries.contains { $0.name == "xl/worksheets/sheet3.xml" })
    #expect(!zip.entries.contains { $0.name == "xl/worksheets/sheet4.xml" })
}

@Test func everyFileIsWritten() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    var house = DemoHome.house.makeFurnishedProject()
    house.name = "Anna: \"Home\" 1/2"
    let plan = ExportPlan(.custom)
    var names: [String] = []
    for part in ExportPlan.Part.allCases {
        names += try ExportFiles.write(part, of: house, plan, to: folder).map(\.lastPathComponent)
    }
    #expect(Set(names).count == names.count)
    let written = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    #expect(Set(written) == Set(names))
    let base = "Anna- -Home- 1-2"
    for ending in [
        ".html", ".usdz", ".glb", " OBJ.zip", ".xlsx", " Rooms.csv", " Ground Floor.dxf", " Ground Floor.svg",
    ] {
        #expect(names.contains(base + ending), "\(ending)")
    }
}
