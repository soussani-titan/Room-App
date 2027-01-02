import Foundation

/// A piece of furniture in the home.
public struct PlacedItem: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    /// What it is. The catalog of an older app version may not know it.
    public var catalogID: String
    public var floor: Floor.ID
    /// The middle of its base.
    public var position: PlanPoint
    /// Height of its lower edge above the finished floor.
    public var elevation: Double
    /// Radians, turning from +x towards +y. At zero the front faces +y, down the plan.
    public var angle: Double
    /// Width, height and depth in metres.
    public var size: SIMD3<Double>
    /// Colours that differ from the catalog's.
    public var colors: [Slot: Tint]
    /// Materials that differ from the catalog's.
    public var materials: [Slot: Finish.Material]?
    /// What was built to measure, instead of the catalog's shape.
    public var joinery: Joinery?
    /// Left and right swapped, for example the long seat of a corner sofa.
    public var isMirrored: Bool
    public var isLocked: Bool
    public var isHidden: Bool
    /// Items with the same group are selected together.
    public var group: UUID?

    public init(
        id: UUID = UUID(), catalogID: String, floor: Floor.ID, position: PlanPoint, elevation: Double = 0,
        angle: Double = 0, size: SIMD3<Double>, colors: [Slot: Tint] = [:], isMirrored: Bool = false,
        isLocked: Bool = false, isHidden: Bool = false, group: UUID? = nil, joinery: Joinery? = nil
    ) {
        self.id = id
        self.catalogID = catalogID
        self.floor = floor
        self.position = position
        self.elevation = elevation
        self.angle = angle
        self.size = size
        self.colors = colors
        self.isMirrored = isMirrored
        self.isLocked = isLocked
        self.isHidden = isHidden
        self.group = group
        self.joinery = joinery
    }

    /// The way the front faces.
    public var front: PlanPoint { [-sin(angle), cos(angle)] }
    /// The way the item's own x axis points.
    public var along: PlanPoint { [cos(angle), sin(angle)] }

    /// Its base on the plan: back, then front, going around.
    public var footprint: [PlanPoint] {
        let (x, y) = (along * (size.x / 2), front * (size.z / 2))
        return [position - x - y, position + x - y, position + x + y, position - x + y]
    }

    /// Half of how far it reaches along a direction.
    public func reach(along direction: PlanPoint) -> Double {
        abs(along.dot(direction)) * size.x / 2 + abs(front.dot(direction)) * size.z / 2
    }

    /// Heights it takes up, above the finished floor.
    public var heights: ClosedRange<Double> { elevation...elevation + max(size.y, 0) }

    public func contains(_ point: PlanPoint, margin: Double = 0) -> Bool {
        let offset = point - position
        return abs(along.dot(offset)) <= size.x / 2 + margin && abs(front.dot(offset)) <= size.z / 2 + margin
    }

    /// True when the bases overlap by more than `tolerance`.
    public func overlaps(_ other: PlacedItem, tolerance: Double = 1e-3) -> Bool {
        let offset = other.position - position
        return [along, front, other.along, other.front].allSatisfy {
            abs($0.dot(offset)) < reach(along: $0) + other.reach(along: $0) - tolerance
        }
    }
}

/// One way to furnish the home.
public struct Design: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var name: String
    public var items: [PlacedItem]
    /// Plans of the kitchens whose pieces are among the items, so they can be changed later.
    public var kitchens: [Kitchen]?
    /// Paint, tiles and floors of the rooms that have any.
    public var surfaces: [RoomSurfaces]?

    public init(id: UUID = UUID(), name: String, items: [PlacedItem] = []) {
        self.id = id
        self.name = name
        self.items = items
    }
}

extension Project {
    /// Everything undo can bring back.
    public struct Content: Sendable, Equatable {
        public var building: Building
        public var designs: [Design]
        public var activeDesign: Design.ID
    }

    public var content: Content {
        get { Content(building: building, designs: designs, activeDesign: activeDesign) }
        set {
            building = newValue.building
            designs = newValue.designs
            activeDesign = newValue.activeDesign
        }
    }

    /// The furniture of the design being shown.
    public var items: [PlacedItem] {
        get { designs.first { $0.id == activeDesign }?.items ?? [] }
        set {
            if let index = designs.firstIndex(where: { $0.id == activeDesign }) {
                designs[index].items = newValue
            }
        }
    }

    /// Plans of the kitchens in the design being shown, as long as something of them is left.
    public var kitchens: [Kitchen] {
        guard let design = designs.first(where: { $0.id == activeDesign }) else { return [] }
        let groups = Set(design.items.compactMap(\.group))
        return (design.kitchens ?? []).filter { groups.contains($0.id) }
    }

    /// Furniture built to measure that isn't part of a kitchen.
    public var builtIns: [PlacedItem] {
        let kitchens = Set(kitchens.map(\.id))
        return items.filter { item in
            guard case .cabinet = item.joinery else { return false }
            return !item.isHidden && !(item.group.map(kitchens.contains) ?? false)
        }
    }

    /// Surfaces of the rooms in the design being shown.
    public var surfaces: [RoomSurfaces] { designs.first { $0.id == activeDesign }?.surfaces ?? [] }

    public func surfaces(of room: Room.ID) -> RoomSurfaces {
        surfaces.first { $0.id == room } ?? RoomSurfaces(id: room)
    }

    /// The smallest edits that turn this project's content into `target`.
    public func edits(reaching target: Content) -> [Edit] {
        var edits: [Edit] = []
        if building != target.building {
            let changed = target.building.floors.filter { !building.floors.contains($0) }
            var patched = building
            for floor in changed {
                if let index = patched.floors.firstIndex(where: { $0.id == floor.id }) {
                    patched.floors[index] = floor
                }
            }
            edits =
                patched == target.building
                ? changed.map { .replaceFloor($0) } : [.replaceBuilding(target.building)]
        }
        guard designs != target.designs || activeDesign != target.activeDesign else { return edits }
        if designs == target.designs { return edits + [.showDesign(target.activeDesign)] }
        let wanted = target.designs.first { $0.id == activeDesign }?.items ?? []
        let kept = Set(wanted.map(\.id))
        let now = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let change = Edit.changeItems(
            wanted.filter { now[$0.id] != $0 }, removed: items.map(\.id).filter { !kept.contains($0) })
        let wantedSurfaces = target.designs.first { $0.id == activeDesign }?.surfaces ?? []
        var small = wanted == items ? [] : [change]
        for room in Set(surfaces.map(\.id) + wantedSurfaces.map(\.id)).sorted(by: { "\($0)" < "\($1)" }) {
            let new = wantedSurfaces.first { $0.id == room }
            if new != surfaces.first(where: { $0.id == room }) { small.append(.setSurfaces(room, new)) }
        }
        var copy = self
        for edit in small { copy.apply(edit, at: modifiedAt) }
        let isEnough = copy.designs == target.designs && activeDesign == target.activeDesign
        edits += isEnough ? small : [.replaceDesigns(target.designs, active: target.activeDesign)]
        return edits
    }
}

extension Floor {
    /// The room around a point.
    public func room(at point: PlanPoint) -> Room? {
        rooms.first { PlanGeometry.contains(outline(of: $0, .centerline), point) }
    }
}
