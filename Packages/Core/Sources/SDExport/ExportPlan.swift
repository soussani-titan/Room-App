import Foundation
import SDCatalog
import SDCore

/// What goes into an export, and how it looks.
public struct ExportPlan: Codable, Sendable, Equatable {
    /// Who it is for. Decides what is suggested.
    public enum Preset: String, Codable, Sendable, CaseIterable, Identifiable {
        case book, builder, installers, joiner, shopping, preview, model, custom
        public var id: Self { self }

        /// In the order of the document. The rest can be added.
        var parts: [Part] {
            switch self {
            case .book:
                [
                    .cover, .plans, .furnishedPlans, .rooms, .elevations, .openings, .connections, .finishes,
                    .furniture, .kitchens, .builtIns, .shopping,
                ]
            case .builder:
                [
                    .cover, .plans, .connections, .elevations, .rooms, .openings, .finishes, .kitchens,
                    .builtIns,
                ]
            case .installers: [.cover, .connections, .elevations, .plans]
            case .joiner: [.cover, .kitchens, .builtIns, .plans, .elevations]
            case .shopping: [.shopping, .furnishedPlans, .workbook]
            case .preview: [.photos, .film, .images, .page]
            case .model: [.usdz, .obj, .dxf]
            case .custom: []
            }
        }
    }

    public enum Part: String, Codable, Sendable, CaseIterable, Identifiable {
        // Pages of one document.
        case cover, plans, furnishedPlans, rooms, elevations, openings, connections, finishes, furniture,
            shopping, kitchens, builtIns, check
        // Files of their own.
        case photos, film, images, page, usdz, obj, glb, dxf, svg, workbook, csv, project
        public var id: Self { self }

        public var isPages: Bool {
            switch self {
            case .cover, .plans, .furnishedPlans, .rooms, .elevations, .openings, .connections, .finishes,
                .furniture, .shopping, .kitchens, .builtIns, .check:
                true
            case .photos, .film, .images, .page, .usdz, .obj, .glb, .dxf, .svg, .workbook, .csv, .project:
                false
            }
        }

        var needsFurniture: Bool { self == .furnishedPlans || self == .furniture || self == .check }
    }

    public struct Entry: Codable, Sendable, Equatable, Identifiable {
        public var part: Part
        public var isIncluded: Bool
        public var id: Part { part }

        public init(part: Part, isIncluded: Bool) {
            self.part = part
            self.isIncluded = isIncluded
        }
    }

    public enum Paper: String, Codable, Sendable, CaseIterable {
        case a4, a3, letter

        /// Upright, in points.
        public var size: PlanPoint {
            switch self {
            case .a4: [595.28, 841.89]
            case .a3: [841.89, 1190.55]
            case .letter: [612, 792]
            }
        }
    }

    public enum Orientation: String, Codable, Sendable, CaseIterable {
        /// Whatever shows a plan larger.
        case automatic
        case portrait, landscape
    }

    public var preset: Preset
    /// Every part, in the order of the document.
    public var entries: [Entry]
    public var paper: Paper
    public var orientation = Orientation.automatic
    /// 50 for 1:50. Nil for the largest usual scale that fits.
    public var scale: Int?
    public var units: UnitSystem
    public var showsDimensions = true
    /// Sizes after plaster, tiles and screed.
    public var finished = false
    /// Nil for all.
    public var floors: Set<Floor.ID>?
    /// Nil for all.
    public var rooms: Set<Room.ID>?
    /// The longer side of pictures, in pixels.
    public var imageSize = 3000
    /// Photos of every room, not only of the ones with the most in them.
    public var photographsAll = false

    public init(_ preset: Preset, units: UnitSystem = .metric) {
        self.preset = preset
        self.units = units
        paper = units == .metric ? .a4 : .letter
        let parts = preset.parts
        entries =
            parts.map { Entry(part: $0, isIncluded: true) }
            + Part.allCases.filter { !parts.contains($0) }.map { Entry(part: $0, isIncluded: false) }
    }

    /// The same choices for another home: everything but its floors and rooms.
    public var withoutPlaces: ExportPlan {
        var plan = self
        plan.floors = nil
        plan.rooms = nil
        return plan
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        preset = try values.decode(Preset.self, forKey: .preset)
        paper = try values.decode(Paper.self, forKey: .paper)
        orientation = try values.decode(Orientation.self, forKey: .orientation)
        scale = try values.decodeIfPresent(Int.self, forKey: .scale)
        units = try values.decode(UnitSystem.self, forKey: .units)
        showsDimensions = try values.decode(Bool.self, forKey: .showsDimensions)
        finished = try values.decode(Bool.self, forKey: .finished)
        floors = try values.decodeIfPresent(Set<Floor.ID>.self, forKey: .floors)
        rooms = try values.decodeIfPresent(Set<Room.ID>.self, forKey: .rooms)
        imageSize = try values.decode(Int.self, forKey: .imageSize)
        photographsAll = try values.decodeIfPresent(Bool.self, forKey: .photographsAll) ?? false
        // Parts that came with a later version are there, but not chosen.
        let saved = try values.decode([Entry].self, forKey: .entries)
        entries =
            saved
            + Part.allCases.filter { part in !saved.contains { $0.part == part } }.map {
                Entry(part: $0, isIncluded: false)
            }
    }

    // MARK: What this home has

    public static func isAvailable(_ part: Part, for project: Project) -> Bool {
        if part == .project { return true }
        guard project.building.roomCount > 0 else { return false }
        if part == .openings {
            return project.building.floors.contains { $0.walls.contains { !$0.openings.isEmpty } }
        }
        if part == .finishes {
            return !Schedules.finishes(project).isEmpty || !Schedules.ceilings(project).isEmpty
        }
        if part == .connections { return project.items.contains { $0.isConnection && !$0.isHidden } }
        if part == .shopping { return !ShoppingList(project).lines.isEmpty }
        if part == .kitchens { return !project.kitchens.isEmpty }
        if part == .builtIns { return !project.builtIns.isEmpty }
        return !part.needsFurniture || project.items.furniture.contains { !$0.isHidden }
    }

    /// The chosen parts that this home has something for.
    public func parts(for project: Project) -> [Part] {
        entries.filter { $0.isIncluded && Self.isAvailable($0.part, for: project) }.map(\.part)
    }

    /// The home with only the chosen floors and rooms.
    public func selected(from project: Project) -> Project {
        var project = project
        project.building.floors = project.building.floors.compactMap { floor in
            if let floors, !floors.contains(floor.id) { return nil }
            guard let rooms else { return floor.rooms.isEmpty ? nil : floor }
            return floor.keeping(rooms)
        }
        let kept = Dictionary(
            project.building.floors.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let keepsAll = rooms == nil
        project.items.removeAll { item in
            guard let floor = kept[item.floor] else { return true }
            return !keepsAll && floor.room(at: item.position) == nil
        }
        return project
    }

    /// The rooms to take photos of: the three with the most furniture, or all of them.
    public func photographed(in project: Project) -> [(floor: Floor, room: Room)] {
        let project = selected(from: project)
        let furniture = project.items.furniture.filter { !$0.isHidden }
        let rooms = project.building.floors.flatMap { floor in
            floor.rooms.filter { !$0.type.isOutdoor }.map { room in
                let outline = floor.outline(of: room)
                let count = furniture.count {
                    $0.floor == floor.id && PlanGeometry.contains(outline, $0.position)
                }
                return (floor: floor, room: room, count: count)
            }
        }
        if photographsAll { return rooms.map { ($0.floor, $0.room) } }
        let best = Set(rooms.sorted { $0.count > $1.count }.prefix(3).map(\.room.id))
        return rooms.filter { best.contains($0.room.id) }.map { ($0.floor, $0.room) }
    }

    // MARK: Advice

    /// Something worth knowing before exporting.
    public enum Advice: Sendable, Equatable {
        case nothingMeasured
        /// Furniture outside every room.
        case lostItems(Int)
        case hiddenItems(Int)
        case unknownItems(Int)
        /// A floor that only fits the paper at a smaller scale.
        case scaleTooLarge(floor: String, used: Int)
        /// Things on the shopping list without a price.
        case withoutPrice(Int)
    }

    public func advice(for project: Project) -> [Advice] {
        let project = selected(from: project)
        let parts = parts(for: project)
        var advice: [Advice] = []
        let isForWork = parts.contains { [.plans, .elevations, .dxf].contains($0) }
        if isForWork, project.building.floors.allSatisfy(\.measurements.isEmpty) {
            advice.append(.nothingMeasured)
        }
        if let scale, parts.contains(where: { $0 == .plans || $0 == .furnishedPlans }) {
            for floor in project.building.floors {
                let used = DocumentLayout.fit(floor, self).scale
                if used > scale { advice.append(.scaleTooLarge(floor: floor.name, used: used)) }
            }
        }
        if parts.contains(.shopping) {
            let list = ShoppingList(project)
            if list.withoutPrice > 0 { advice.append(.withoutPrice(list.withoutPrice)) }
        }
        guard parts.contains(where: { $0.needsFurniture || $0 == .usdz || $0 == .workbook }) else {
            return advice
        }
        let lost = project.items.count { item in
            guard let floor = project.building.floors.first(where: { $0.id == item.floor }) else {
                return true
            }
            return !item.isHidden && floor.room(at: item.position) == nil
        }
        if lost > 0 { advice.append(.lostItems(lost)) }
        let hidden = project.items.count(where: \.isHidden)
        if hidden > 0 { advice.append(.hiddenItems(hidden)) }
        let unknown = project.items.count { !$0.isHidden && $0.catalogItem == nil }
        if unknown > 0 { advice.append(.unknownItems(unknown)) }
        return advice
    }
}
