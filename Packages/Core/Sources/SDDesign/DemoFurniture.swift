import SDCatalog
import SDCore

extension DemoHome {
    /// The demo home with furniture in it, so there is something to look at and move right away.
    public func makeFurnishedProject() -> Project {
        var project = makeProject()
        for floor in project.building.floors {
            for room in floor.rooms {
                if room.type == .kitchen, let plan = KitchenPlanner(floor, room).plan() {
                    let kitchen = plan.kitchen
                    project.apply(
                        .setKitchen(kitchen.id, kitchen, KitchenBuilder.pieces(of: kitchen, in: floor)),
                        at: project.createdAt)
                }
                for id in Self.furniture(for: room, area: floor.area(of: room)) {
                    if let kind = BuiltIn(catalogID: id) {
                        if let item = BuiltInDraft(kind, floor, room, among: project.items)?.item {
                            project.items.append(item)
                        }
                        continue
                    }
                    guard let item = Catalog.item(id) else {
                        assertionFailure(id)
                        continue
                    }
                    project.items.append(ItemSpots(floor, project.items).place(item, in: room))
                }
            }
        }
        return project
    }

    private static func furniture(for room: Room, area: Double) -> [String] {
        switch room.type {
        case .living:
            [
                "sofa-3", "tv-unit-long", "tv-stand-55", "rug-200", "coffee-table", "armchair",
                "bookcase", "plant-ficus", "curtains", "ceiling-light", "picture-wide",
            ]
        case .kitchen:
            [
                "dining-table-small", "dining-chair-wood", "dining-chair-wood", "pendant-dome-small",
            ]
        case .bedroom:
            [
                "bed-160", "built-wardrobe", "nightstand", "nightstand", "table-lamp", "curtains",
                "ceiling-light",
            ]
        case .kids: ["bed-90", "built-openCloset", "nightstand", "desk-120", "office-chair", "ceiling-light"]
        case .bathroom:
            ["bathtub", "vanity-60", "toilet", "washing-machine", "mirror-round", "ceiling-light"]
        case .toilet: ["toilet", "washbasin-small"]
        case .office: ["desk-160", "built-shelves", "office-chair", "ceiling-light"]
        case .hallway: area > 4 ? ["hall-cabinet", "ceiling-light"] : ["ceiling-light"]
        default: []
        }
    }
}
