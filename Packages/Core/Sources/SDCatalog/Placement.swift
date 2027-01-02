import SDCore

// How items behave when they are placed.

extension CatalogItem {
    /// Sits inside other furniture at a height of its own, like an oven in its housing.
    public var isBuiltIn: Bool {
        switch shape {
        case .hob, .oven, .insetSink: true
        default: false
        }
    }

    /// Lies flat, so everything else can stand on it.
    public var isRug: Bool { if case .rug = shape { true } else { false } }

    /// Small things can stand on top.
    public var carries: Bool {
        switch shape {
        case .table, .cabinet, .worktop, .dishwasher, .washer, .ottoman, .bench(hasBack: false), .box,
            .fridge, .pet(.aquarium), .gadget(.chestFreezer), .cooker:
            true
        case .own: category == .tables || category == .storage
        default: false
        }
    }

    /// Belongs in front of a window.
    public var isForWindows: Bool {
        switch shape {
        case .curtain, .blind: true
        case .radiator: mount == .wall && size.x > size.y
        default: false
        }
    }

    /// A curtain or a blind, which takes the size of its window.
    public var hangsAtWindows: Bool {
        switch shape {
        case .curtain, .blind: true
        default: false
        }
    }

    /// Usually stands with its back to a wall.
    public var prefersWall: Bool {
        guard mount == .floor || isBuiltIn else { return mount == .wall }
        switch shape {
        case .table(let table): return table.drawers > 0 || keywords.contains("console")
        case .rug, .chair, .officeChair, .stool, .pouf, .ottoman, .parasol, .lounger, .grill, .connection,
            .highChair, .sport(.poolTable), .sport(.tableTennis), .sport(.swing), .ornament(.fireBowl),
            .ornament(.basket):
            return false
        default: return category != .outdoor || size.x > 1
        }
    }

    /// A new item with its usual size and height, still without a good place.
    public func placed(on floor: Floor.ID, at position: PlanPoint) -> PlacedItem {
        PlacedItem(catalogID: id, floor: floor, position: position, elevation: elevation, size: size)
    }
}

extension PlacedItem {
    /// Nil when it comes from a newer version of the catalog.
    public var catalogItem: CatalogItem? { Catalog.item(catalogID) }
    public var mount: CatalogItem.Mount { catalogItem?.mount ?? .floor }
    public var name: String { catalogItem?.name ?? "Unknown Item" }
    public var shape: Shape {
        switch joinery {
        case .cabinet(let cabinet): .cabinet(cabinet)
        case .worktop(let worktop): .worktop(worktop)
        case .stairs(let stairs): .stairs(stairs)
        case nil: catalogItem?.shape ?? .box
        }
    }

    public func finish(_ slot: Slot) -> Finish {
        var finish = catalogItem?.finishes[slot] ?? Finish(.lacquer, 0xc8c8c8)
        if let tint = colors[slot] { finish.tint = tint }
        if let material = materials?[slot] { finish.material = material }
        return finish
    }

    public mutating func setFinish(_ finish: Finish, of slot: Slot) {
        colors[slot] = finish.tint
        materials = (materials ?? [:]).merging([slot: finish.material]) { $1 }
    }
}
