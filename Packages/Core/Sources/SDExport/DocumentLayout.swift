import Foundation
import SDCatalog
import SDCore
import SDDesign
import SDPlan2D

/// One sheet of paper. Its drawing is in points, with zero at the top left.
public struct Page: Sendable, Equatable {
    public var title: String
    public var size: PlanPoint
    public var drawing = Drawing()
}

/// Lays a home out on paper.
public struct DocumentLayout {
    /// What is printed at the foot of every page besides the name of the home.
    public struct Imprint: Sendable {
        public var date: String
        public var version: String
        public init(date: String, version: String) {
            self.date = date
            self.version = version
        }
    }

    public static let disclaimer =
        "Dimensions are estimated from a LiDAR scan. Verify on site before ordering custom items."

    static let margin = 40.0
    /// Where the contents start and how far they stay from the lower edge.
    private static let (top, bottom) = (76.0, 62.0)
    /// Text on paper is read from closer by than on the phone.
    private static let weight = 0.7
    private static let pointsPerMetre = 72 / 0.0254

    private let project: Project
    private let plan: ExportPlan
    private let imprint: Imprint

    /// The pages of all chosen parts, numbered.
    public static func pages(of project: Project, _ plan: ExportPlan, _ imprint: Imprint) -> [Page] {
        let layout = DocumentLayout(project: plan.selected(from: project), plan: plan, imprint: imprint)
        let parts = plan.parts(for: layout.project).filter(\.isPages)
        var chapters = parts.filter { $0 != .cover }.map { (title($0), layout.pages(for: $0)) }
            .filter { !$0.1.isEmpty }
        // The cover is the first page, wherever it was dragged to.
        if parts.contains(.cover) {
            var number = 2
            let contents = chapters.map { chapter -> (String, Int) in
                defer { number += chapter.1.count }
                return (chapter.0, number)
            }
            chapters.insert(("Cover", [layout.cover(contents)]), at: 0)
        }
        var pages = chapters.flatMap(\.1)
        for index in pages.indices { layout.sign(&pages[index], index + 1, of: pages.count) }
        return pages
    }

    private static func title(_ part: ExportPlan.Part) -> String {
        switch part {
        case .plans: "Floor Plans"
        case .furnishedPlans: "Furnished Plans"
        case .elevations: "Walls, Room by Room"
        case .rooms: "Rooms"
        case .openings: "Doors and Windows"
        case .connections: "Electricity, Water and Heating"
        case .finishes: "Paint, Tiles and Flooring"
        case .furniture: "Furniture"
        case .shopping: "Shopping List"
        case .kitchens: "Kitchens"
        case .builtIns: "Built-In Furniture"
        case .check: "Space Check"
        default: ""
        }
    }

    private func pages(for part: ExportPlan.Part) -> [Page] {
        let building = project.building
        return switch part {
        case .plans: building.floors.map { planPage($0, items: []) }
        case .furnishedPlans: building.floors.map { planPage($0, items: project.items) }
        case .elevations:
            building.floors.flatMap { floor in floor.rooms.flatMap { elevations(of: $0, in: floor) } }
        case .rooms: table(Schedules.rooms(building, finished: plan.finished))
        case .openings: table(Schedules.openings(building))
        case .connections:
            connectionPages() + table(Schedules.connections(project, plan.units))
                + table(Schedules.connectionCounts(project))
        case .finishes: table(Schedules.finishes(project)) + table(Schedules.ceilings(project))
        case .furniture: table(Schedules.furniture(project))
        case .shopping: table(Schedules.shopping(project, plan.units)) + table(Schedules.costs(project))
        case .kitchens:
            project.kitchens.flatMap(fronts) + table(Schedules.cabinets(project))
        case .builtIns: project.builtIns.compactMap(builtInPage)
        case .check: checkPages()
        case .cover, .photos, .film, .images, .page, .usdz, .obj, .glb, .dxf, .svg, .workbook, .csv, .project:
            []
        }
    }

    // MARK: Paper

    private static func paper(_ plan: ExportPlan, isWide: Bool) -> PlanPoint {
        let size = plan.paper.size
        return isWide ? [size.y, size.x] : size
    }

    /// The side most pages use, for those where it doesn't matter.
    private var usualPaper: PlanPoint { Self.paper(plan, isWide: plan.orientation == .landscape) }

    /// - Parameter foot: space for something below.
    private static func room(on paper: PlanPoint, foot: Double = 0) -> PlanPoint {
        paper - PlanPoint(x: 2 * margin, y: top + bottom + foot)
    }

    private static func scales(_ units: UnitSystem) -> [Int] {
        units == .metric ? [20, 25, 50, 75, 100, 150, 200, 250, 500, 1000] : [24, 48, 96, 192, 384, 768]
    }

    private static func bounds(of floor: Floor) -> (min: PlanPoint, max: PlanPoint) {
        let corners = WallFootprint.all(in: floor, finished: true).values.flatMap {
            [$0.start.negative, $0.start.positive, $0.end.negative, $0.end.positive]
        }
        return PlanGeometry.bounds(corners) ?? (.zero, .zero)
    }

    /// How a floor fits the paper: 50 for 1:50, and whether the paper lies on its side.
    static func fit(_ floor: Floor, _ plan: ExportPlan, foot: Double = 0) -> (scale: Int, isWide: Bool) {
        let bounds = bounds(of: floor)
        let size = bounds.max - bounds.min
        func smallest(_ isWide: Bool) -> Double {
            let space = room(on: paper(plan, isWide: isWide), foot: foot)
            return max(size.x / space.x, size.y / space.y) * pointsPerMetre
        }
        let (upright, wide) = (smallest(false), smallest(true))
        let isWide =
            switch plan.orientation {
            case .automatic: wide < upright
            case .portrait: false
            case .landscape: true
            }
        let needed = isWide ? wide : upright
        let usual = scales(plan.units)
        let largest = usual.first { Double($0) >= needed } ?? Int(needed.rounded(.up))
        return (max(largest, plan.scale ?? 0), isWide)
    }

    /// - Parameter inset: space at the right end of the title.
    private func page(
        _ title: String, _ size: PlanPoint, note: String = "", inset: Double = 0
    ) -> Page {
        var page = Page(title: title, size: size)
        write(title, at: [Self.margin, 46], size: 18, isBold: true, on: &page)
        if !note.isEmpty {
            write(
                note, at: [size.x - Self.margin - inset, 48], size: 9, ink: .secondary,
                alignment: .trailing, on: &page)
        }
        page.drawing.add(
            .labels, .line([Self.margin, 62], [size.x - Self.margin, 62], .init(.faint, 0.5)))
        return page
    }

    private func write(
        _ text: String, at point: PlanPoint, size: Double, ink: Drawing.Ink = .label, isBold: Bool = false,
        alignment: Drawing.Alignment = .leading, on page: inout Page
    ) {
        var text = Drawing.Text(text, at: point, size: size, ink: ink, isBold: isBold)
        text.alignment = alignment
        page.drawing.add(.labels, .text(text))
    }

    private func sign(_ page: inout Page, _ number: Int, of count: Int) {
        let (left, right, y) = (Self.margin, page.size.x - Self.margin, page.size.y - 40)
        page.drawing.add(.labels, .line([left, y - 10], [right, y - 10], .init(.faint, 0.5)))
        let design = project.hasVariants ? project.design(project.activeDesign).map { ", \($0.name)" } : nil
        let line = "\(project.name)\(design ?? ""), \(imprint.date), SpaceDraft \(imprint.version)"
        write(
            Self.cut(line, to: right - left - 60, size: 8), at: [left, y], size: 8, ink: .secondary, on: &page
        )
        write(
            "\(number) / \(count)", at: [right, y], size: 8, ink: .secondary, alignment: .trailing, on: &page)
        write(Self.disclaimer, at: [left, y + 11], size: 8, ink: .secondary, on: &page)
    }

    /// Shortens text to what surely fits.
    private static func cut(_ text: String, to width: Double, size: Double) -> String {
        guard FloorPlan.width(of: text, size: size) > width else { return text }
        let count = max(Int(width / (size * 0.58)) - 1, 1)
        return text.prefix(count).trimmingCharacters(in: .whitespaces) + "…"
    }

    // MARK: Plans

    private func planPage(
        _ floor: Floor, items: [PlacedItem], title: String? = nil, _ findings: [Finding] = [],
        numbers: [PlacedItem.ID: Int]? = nil, foot: Double = 0
    ) -> Page {
        let (scale, isWide) = Self.fit(floor, plan, foot: foot)
        let size = Self.paper(plan, isWide: isWide)
        // Lines across the furniture would hide it, and the plain plan has the sizes.
        let showsDimensions = plan.showsDimensions && items.isEmpty
        var notes = [Self.title(of: scale, plan.units)]
        if showsDimensions { notes.append(plan.finished ? "finished sizes" : "sizes as scanned") }
        if showsDimensions, !plan.finished, !floor.measurements.isEmpty { notes.append("✓ by hand") }
        var page = page(
            title ?? (items.isEmpty ? floor.name : "\(floor.name), Furnished"), size,
            note: notes.joined(separator: ", "), inset: project.building.site == nil ? 0 : 36)
        if let site = project.building.site {
            page.drawing.add(
                .northArrow(site.north, radius: 11), at: [size.x - Self.margin - 14, 42], scale: 1)
        }
        let room = Self.room(on: size, foot: foot)
        let points = Self.pointsPerMetre / Double(scale)
        let bounds = Self.bounds(of: floor)
        let extent = (bounds.max - bounds.min) * points
        let corner = PlanPoint(
            x: Self.margin + (room.x - extent.x) / 2, y: Self.top + (room.y - extent.y) / 2)
        draw(
            floor, items, points, at: corner - bounds.min * points, showsDimensions: showsDimensions,
            numbers: numbers, on: &page)
        page.drawing.add(
            findings.drawing(on: floor.id, numbers: true), at: corner - bounds.min * points, scale: points,
            weight: Self.weight)
        drawScale(points, endingAt: [size.x - Self.margin, size.y - 29], on: &page)
        return page
    }

    /// Plans with a symbol and a number for everything to install, and what the symbols mean.
    private func connectionPages() -> [Page] {
        let list = ConnectionList(project.building, project.items)
        return project.building.floors.compactMap { floor -> Page? in
            let numbers = list.numbers(on: floor.id)
            guard !numbers.isEmpty else { return nil }
            let used = Set(project.items.filter { $0.floor == floor.id && !$0.isHidden }.map(\.catalogID))
            let legend = Catalog.items.filter { $0.isConnection && used.contains($0.id) }
            let columns = 4
            let rows = (legend.count + columns - 1) / columns
            let foot = Double(rows) * 15 + 14
            var page = planPage(
                floor, items: project.items, title: "\(floor.name), Connections", numbers: numbers, foot: foot
            )
            page.title = Self.title(.connections)
            let width = (page.size.x - 2 * Self.margin) / Double(columns)
            let top = page.size.y - Self.bottom - foot + 14
            for (index, item) in legend.enumerated() {
                let x = Self.margin + Double(index / rows) * width
                let y = top + Double(index % rows) * 15
                page.drawing.add(
                    ConnectionPlan.sample(of: item, scale: 80), at: [x + 9, y], scale: 56, weight: Self.weight
                )
                write(Self.cut(item.name, to: width - 26, size: 8), at: [x + 22, y], size: 8, on: &page)
            }
            return page
        }
    }

    /// Plans with numbers where space is short, then what the numbers mean.
    private func checkPages() -> [Page] {
        // Room by room, so the numbers in the list count up.
        let all = DesignChecker.findings(in: project)
        let rooms = project.building.floors.flatMap(\.rooms).map { Optional($0.id) } + [nil]
        let findings = rooms.flatMap { room in all.filter { $0.room == room } }
        guard !findings.isEmpty else {
            var page = page(Self.title(.check), usualPaper)
            write(
                "Everything fits, every door opens, and there is enough space everywhere.",
                at: [Self.margin, Self.top + 8], size: 10, on: &page)
            return [page]
        }
        let floors = project.building.floors.filter { floor in findings.contains { $0.floor == floor.id } }
        let plans = floors.map { floor in
            var page = planPage(floor, items: project.items, title: "\(floor.name), Space", findings)
            page.title = Self.title(.check)
            return page
        }
        return plans + table(Schedules.check(findings, project, plan.units))
    }

    private func draw(
        _ floor: Floor, _ items: [PlacedItem], _ points: Double, at origin: PlanPoint,
        showsDimensions: Bool, numbers: [PlacedItem.ID: Int]? = nil, on page: inout Page
    ) {
        var options = FloorPlan.Options(
            scale: points / Self.weight, units: plan.units, finished: plan.finished,
            showsDimensions: showsDimensions)
        options.items = items
        // They have a plan of their own.
        options.showsConnections = numbers != nil
        options.numbers = numbers ?? [:]
        options.lowered = floor.loweredShapes(project.surfaces)
        options.wells = StairWell.all(in: project.building, project.items)
        page.drawing.add(
            FloorPlan.drawing(of: floor, options), at: origin, scale: points, weight: Self.weight)
    }

    private static func title(of scale: Int, _ units: UnitSystem) -> String {
        let inches = [24: "½", 48: "¼", 96: "⅛"]
        if units == .imperial, let inch = inches[scale] { return "\(inch)″ = 1′ (1:\(scale))" }
        return "1:\(scale)"
    }

    /// A ruler to check a print with.
    private func drawScale(_ points: Double, endingAt end: PlanPoint, on page: inout Page) {
        let unit = plan.units == .metric ? 1 : 0.3048 * (points > 40 ? 1 : 5)
        let name = plan.units == .metric ? "m" : "ft"
        let count = max(1, min(5, Int(150 / (unit * points))))
        let length = Double(count) * (plan.units == .metric ? unit : unit / 0.3048)
        let place = PlanPoint(x: end.x - 26 - Double(count) * unit * points, y: end.y)
        for step in 0..<count {
            let x = place.x + Double(step) * unit * points
            let end = x + unit * points
            page.drawing.add(
                .labels,
                .polygon(
                    [[x, place.y - 2], [end, place.y - 2], [end, place.y + 2], [x, place.y + 2]],
                    fill: step.isMultiple(of: 2) ? .wall : .opening, stroke: .init(.wall, 0.5)))
        }
        write(
            "\(Int(length.rounded())) \(name)", at: end, size: 8, ink: .secondary, alignment: .trailing,
            on: &page)
    }

    // MARK: Walls

    private func elevations(of room: Room, in floor: Floor) -> [Page] {
        let sides = floor.lettered(room, plan.finished ? .finished : .raw)
        guard !sides.isEmpty else { return [] }
        let (leading, trailing) = WallElevation.margins
        let around = (leading + trailing) * Self.weight
        let size = usualPaper
        let space = Self.room(on: size)
        let longest = sides.map(\.side.length).max() ?? 1
        let needed = max(
            longest * Self.pointsPerMetre / (space.x - around.x),
            room.ceilingHeight * Self.pointsPerMetre / (space.y - around.y - 20))
        // Larger than 1:50 only makes short walls look like long ones.
        let usual = Self.scales(plan.units).filter { $0 >= 40 }
        let fitting = usual.first { Double($0) >= needed } ?? Int(needed.rounded(.up))
        let scale = max(fitting, plan.scale ?? 0)
        let points = Self.pointsPerMetre / Double(scale)

        func newPage() -> Page {
            page("\(room.name), Walls", size, note: Self.title(of: scale, plan.units))
        }
        var pages = [newPage()]
        let height = drawKey(room, in: floor, sides, on: &pages[0])
        var (x, y, row) = (Self.margin, Self.top + height + 14, 0.0)
        let lowered = floor.loweredShapes(project.surfaces).first { $0.room == room.id }
        let numbers = ConnectionList(project.building, project.items).numbers(on: floor.id)
        for (letter, side) in sides {
            var options = WallElevation.Options(
                scale: points / Self.weight, units: plan.units, finished: plan.finished)
            options.lowered = lowered
            options.connections = project.items.filter { $0.floor == floor.id }
            options.numbers = numbers
            guard let edge = side.edges.first(where: { floor.wall($0.wall) != nil }),
                let drawing = WallElevation.drawing(of: edge, in: floor, options)
            else { continue }
            let extent = PlanPoint(x: side.length, y: room.ceilingHeight) * points + around + [0, 18]
            if x > Self.margin, x + extent.x > size.x - Self.margin {
                (x, y, row) = (Self.margin, y + row + 10, 0)
            }
            if y + extent.y > size.y - Self.bottom {
                pages.append(newPage())
                (x, y, row) = (Self.margin, Self.top, 0)
            }
            write("Wall \(letter)", at: [x, y + 6], size: 10, isBold: true, on: &pages[pages.count - 1])
            let origin: PlanPoint = [
                x + leading.x * Self.weight, y + 18 + leading.y * Self.weight + room.ceilingHeight * points,
            ]
            pages[pages.count - 1].drawing.add(drawing, at: origin, scale: points, weight: Self.weight)
            x += extent.x + 10
            row = max(row, extent.y)
        }
        return pages
    }

    /// A small plan that says which wall is which. Returns how high it is.
    private func drawKey(
        _ room: Room, in floor: Floor, _ sides: [(letter: String, side: RoomSide)], on page: inout Page
    ) -> Double {
        guard let small = floor.keeping([room.id]) else { return 0 }
        // The room's name is above already, and would be in the way of the letters.
        var plain = small
        plain.rooms[0].name = ""
        // Which way a door opens depends on the rooms that were left out.
        for wall in plain.walls.indices {
            for opening in plain.walls[wall].openings.indices {
                let door = plain.walls[wall].openings[opening]
                guard door.kind == .door, door.swing == nil else { continue }
                plain.walls[wall].openings[opening].swing = floor.swing(
                    of: door, in: plain.walls[wall])
            }
        }
        var options = FloorPlan.Options(scale: 1, units: plan.units, showsDimensions: false)
        options.finished = plan.finished
        let drawing = FloorPlan.drawing(of: plain, options)
        // With the doors that open out of the room.
        let bounds = PlanGeometry.bounds(drawing.points) ?? (.zero, .zero)
        let extent = bounds.max - bounds.min
        let points = min(150 / max(extent.x, 0.1), 130 / max(extent.y, 0.1))
        let origin = PlanPoint(x: Self.margin, y: Self.top) - bounds.min * points
        page.drawing.add(drawing, at: origin, scale: points, weight: Self.weight)
        for (letter, side) in sides {
            let middle = (side.start + side.end) / 2
            let text = Drawing.Text(
                letter, at: origin + middle * points, offset: side.inward * 9, size: 9, ink: .measured,
                isBold: true)
            page.drawing.add(.marks, .text(text))
        }
        let surface: SurfaceState = plan.finished ? .finished : .raw
        let units = plan.units
        let facts = [
            ("Floor area", units.area(floor.area(of: room, surface))),
            ("Ceiling height", units.length(plan.finished ? room.finishedHeight : room.ceilingHeight)),
            ("Wall area", units.area(Schedules.wallArea(of: room, in: floor, surface))),
        ]
        let left = Self.margin + extent.x * points + 24
        for (index, fact) in facts.enumerated() {
            let y = Self.top + 8 + Double(index) * 15
            write(fact.0, at: [left, y], size: 9, ink: .secondary, on: &page)
            write(fact.1, at: [left + 90, y], size: 9, on: &page)
        }
        return max(extent.y * points, 46)
    }

    // MARK: Kitchens

    /// Every row of a kitchen from the front.
    private func fronts(of kitchen: Kitchen) -> [Page] {
        guard let floor = project.building.floors.first(where: { $0.id == kitchen.floor }),
            let room = floor.rooms.first(where: { $0.id == kitchen.room })
        else { return [] }
        let (leading, trailing) = KitchenElevation.margins
        let around = (leading + trailing) * Self.weight
        let size = usualPaper
        let space = Self.room(on: size)
        let extents = kitchen.runs.map { KitchenElevation.size($0, kitchen.style) }
        let needed = max(
            (extents.map(\.x).max() ?? 1) * Self.pointsPerMetre / (space.x - around.x),
            kitchen.style.tallHeight * Self.pointsPerMetre / (space.y - around.y - 20))
        let usual = Self.scales(plan.units).filter { $0 >= 20 }
        let scale = max(usual.first { Double($0) >= needed } ?? Int(needed.rounded(.up)), 20)
        let points = Self.pointsPerMetre / Double(scale)
        func newPage() -> Page {
            page("\(room.name), Cabinets", size, note: Self.title(of: scale, plan.units))
        }
        var pages = [newPage()]
        var y = Self.top
        for (index, run) in kitchen.runs.enumerated() {
            let height = extents[index].y * points + around.y + 18
            if y > Self.top, y + height > size.y - Self.bottom {
                pages.append(newPage())
                y = Self.top
            }
            write(
                run.isFree ? "Row \(index + 1), standing free" : "Row \(index + 1)",
                at: [Self.margin, y + 6],
                size: 10, isBold: true, on: &pages[pages.count - 1])
            let drawing = KitchenElevation.drawing(
                run, kitchen.style, .init(scale: points / Self.weight, units: plan.units))
            pages[pages.count - 1].drawing.add(
                drawing,
                at: [
                    Self.margin + leading.x * Self.weight,
                    y + 18 + leading.y * Self.weight + extents[index].y * points,
                ], scale: points, weight: Self.weight)
            y += height + 12
        }
        return pages
    }

    /// One piece that is built to measure: what is in it, and how it looks when its doors are shut.
    private func builtInPage(_ item: PlacedItem) -> Page? {
        guard case .cabinet(let cabinet) = item.joinery,
            let room = project.building.floors.first(where: { $0.id == item.floor })?.room(at: item.position)
        else { return nil }
        let views = cabinet.doors == nil ? [false] : [false, true]
        let (leading, trailing) = CabinetElevation.margins
        let around = (leading + trailing) * Self.weight
        let size = usualPaper
        let space = Self.room(on: size)
        // Beside each other if they are narrow, and otherwise below each other.
        let isBeside = Double(views.count) * item.size.x < space.x / space.y * item.size.y * 1.6
        let (across, down) = isBeside ? (views.count, 1) : (1, views.count)
        let header = 40.0
        let needed = max(
            item.size.x * Self.pointsPerMetre / (space.x / Double(across) - around.x),
            item.size.y * Self.pointsPerMetre / ((space.y - header) / Double(down) - around.y - 20))
        // Joiners also use scales between those of plans.
        let usual = plan.units == .metric ? [20, 25, 30, 40, 50] : Self.scales(plan.units)
        let scale = max(usual.first { Double($0) >= needed } ?? Int(needed.rounded(.up)), 20)
        let points = Self.pointsPerMetre / Double(scale)
        var page = page("\(room.name), \(item.name)", size, note: Self.title(of: scale, plan.units))
        let depth = item.size.z - (item.joinery?.handleDepth ?? 0)
        let sizes = [item.size.x, item.size.y, depth].map(plan.units.smallLength)
        write(
            "Width \(sizes[0]), height \(sizes[1]), depth \(sizes[2]) without handles",
            at: [Self.margin, Self.top + 6], size: 10, on: &page)
        for (index, isClosed) in views.enumerated() {
            let x = Self.margin + (isBeside ? Double(index) * space.x / 2 : 0)
            let y =
                Self.top + header
                + (isBeside ? 0 : Double(index) * (item.size.y * points + around.y + 30))
            if views.count > 1 {
                write(isClosed ? "Closed" : "Inside", at: [x, y], size: 10, isBold: true, on: &page)
            }
            let drawing = CabinetElevation.drawing(
                cabinet, width: item.size.x, height: item.size.y,
                .init(scale: points / Self.weight, units: plan.units, isClosed: isClosed))
            page.drawing.add(
                drawing,
                at: [
                    x + leading.x * Self.weight,
                    y + 12 + leading.y * Self.weight + item.size.y * points,
                ], scale: points, weight: Self.weight)
        }
        return page
    }

    // MARK: Tables

    private func table(_ table: Table) -> [Page] {
        guard !table.isEmpty else { return [] }
        // Names, prices, notes and links need the width.
        let isWide = table.title == Self.title(.shopping) && plan.orientation == .automatic
        let size = isWide ? Self.paper(plan, isWide: true) : usualPaper
        let width = size.x - 2 * Self.margin
        let shares = table.columns.reduce(0) { $0 + $1.width }
        var columns: [(x: Double, width: Double)] = []
        var x = Self.margin
        for column in table.columns {
            let own = column.width / shares * width
            columns.append((x, own))
            x += own
        }
        var pages: [Page] = []
        var y = 0.0
        func row(_ cells: [Table.Cell], isBold: Bool = false, ink: Drawing.Ink = .label) {
            for (index, cell) in cells.enumerated() {
                let isText = table.columns[index].kind == .text
                // Away from the number that ends where this begins.
                let inset = isText && index > 0 && table.columns[index - 1].kind != .text ? 8.0 : 0
                let text = Self.cut(
                    Table.string(cell, plan.units), to: columns[index].width - 6 - inset,
                    size: isBold ? 9.5 : 9)
                guard !text.isEmpty else { continue }
                write(
                    text, at: [columns[index].x + (isText ? inset : columns[index].width), y + 8], size: 9,
                    ink: ink, isBold: isBold, alignment: isText ? .leading : .trailing,
                    on: &pages[pages.count - 1])
            }
            y += 16
        }
        func line(_ ink: Drawing.Ink = .faint) {
            pages[pages.count - 1].drawing.add(
                .labels, .line([Self.margin, y], [Self.margin + width, y], .init(ink, 0.5)))
        }
        let note =
            switch table.title {
            case "Rooms" where plan.finished: "finished sizes"
            case Self.title(.connections): "to the middle, from finished floors and corners"
            default: ""
            }
        func newPage() {
            pages.append(
                page(table.title, size, note: note)
            )
            y = Self.top
            row(table.columns.map { .text($0.title) }, ink: .secondary)
            line()
            y += 2
        }
        /// Starts a new page when `height` no longer fits.
        func need(_ height: Double) { if y + height > size.y - Self.bottom { newPage() } }

        newPage()
        for section in table.sections where !section.rows.isEmpty {
            if let title = section.title {
                need(54)  // Never a heading alone at the foot of a page.
                y += 8
                write(
                    Self.cut(title, to: width, size: 10), at: [Self.margin, y + 8], size: 10, isBold: true,
                    on: &pages[pages.count - 1])
                y += 18
            }
            for cells in section.rows {
                need(16)
                row(cells)
            }
        }
        if let total = table.total {
            need(26)
            y += 6
            line(.line)
            y += 3
            row(total, isBold: true)
        }
        return pages
    }

    // MARK: Cover

    private func cover(_ contents: [(title: String, page: Int)]) -> Page {
        let size = usualPaper
        var page = Page(title: "Cover", size: size)
        let width = size.x - 2 * Self.margin
        write(
            Self.cut(project.name, to: width, size: 28), at: [Self.margin, 76], size: 28, isBold: true,
            on: &page)
        let building = project.building
        var facts = [plan.units.area(building.area)]
        facts.append(building.roomCount == 1 ? "1 room" : "\(building.roomCount) rooms")
        if building.floors.count > 1 { facts.append("\(building.floors.count) floors") }
        let count = project.items.furniture.count { !$0.isHidden }
        if count > 0 { facts.append(count == 1 ? "1 piece of furniture" : "\(count) pieces of furniture") }
        write(facts.joined(separator: ", "), at: [Self.margin, 104], size: 12, ink: .secondary, on: &page)
        write(imprint.date, at: [Self.margin, 122], size: 12, ink: .secondary, on: &page)

        // The contents stand below the picture, in as many columns as they need.
        let columns = contents.count > 8 || size.x > size.y ? 2 : 1
        let rows = (contents.count + columns - 1) / columns
        let listHeight = contents.isEmpty ? 0 : Double(rows) * 16 + 20
        let low = size.y - Self.bottom - listHeight
        for (index, entry) in contents.enumerated() {
            let own = (width - Double(columns - 1) * 30) / Double(columns)
            let x = Self.margin + Double(index / rows) * (own + 30)
            let y = low + 20 + Double(index % rows) * 16
            write(Self.cut(entry.title, to: own - 30, size: 10), at: [x, y], size: 10, on: &page)
            write(
                "\(entry.page)", at: [x + own, y], size: 10, ink: .secondary, alignment: .trailing, on: &page)
        }

        if let floor = building.floors.max(by: { area($0) < area($1) }) {
            let bounds = Self.bounds(of: floor)
            let extent = bounds.max - bounds.min
            let space = PlanPoint(x: width, y: low - 150)
            let points = min(space.x / max(extent.x, 0.1), space.y / max(extent.y, 0.1), 80)
            let corner =
                PlanPoint(x: Self.margin, y: 144) + (space - extent * points) / 2 - bounds.min * points
            draw(floor, project.items, points, at: corner, showsDimensions: false, on: &page)
        }
        return page
    }

    private func area(_ floor: Floor) -> Double { floor.rooms.reduce(0) { $0 + floor.area(of: $1) } }
}
