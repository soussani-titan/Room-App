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
                if let surfaces = Self.surfaces(for: room, in: floor) {
                    project.apply(.setSurfaces(room.id, surfaces), at: project.createdAt)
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

    private static func surfaces(for room: Room, in floor: Floor) -> RoomSurfaces? {
        func named(_ id: String, _ place: Coverings.Place) -> Covering? {
            let covering = Coverings.item(id, for: place)?.covering
            assert(covering != nil, id)
            return covering
        }
        var surfaces = RoomSurfaces(id: room.id)
        /// The longest wall looks different.
        func accent(_ id: String) {
            guard
                let edge = room.boundary.max(by: {
                    (floor.wall($0.wall)?.length ?? 0) < (floor.wall($1.wall)?.length ?? 0)
                })
            else { return }
            surfaces.set(WallCovering(named(id, .wall)), of: [edge])
        }
        switch room.type {
        case .living, .office, .hallway:
            surfaces.walls = WallCovering(named("paint-Warm White", .wall))
            surfaces.floor = named("wood-Light Oak Planks", .floor)
            if room.type == .living { accent("paint-Sage") }
        case .bedroom:
            surfaces.walls = WallCovering(named("paint-Linen", .wall))
            surfaces.floor = named("wood-Light Oak Planks", .floor)
            accent("wallpaper-Leaves")
        case .kids:
            surfaces.walls = WallCovering(
                named("paint-Warm White", .wall), lower: named("paint-Mist Blue", .wall))
            surfaces.floor = named("wood-Light Oak Planks", .floor)
        case .kitchen:
            surfaces.floor = named("tiles-Light Gray 60 × 60", .floor)
        case .bathroom, .toilet, .laundry:
            surfaces.walls = WallCovering(
                named("paint-Pure White", .wall), lower: named("tiles-White 60 × 30", .wall),
                height: room.type == .bathroom ? 2.1 : 1.2)
            surfaces.floor = named("tiles-Terrazzo", .floor)
        default: return nil
        }
        return surfaces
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
