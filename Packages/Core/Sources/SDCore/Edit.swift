import Foundation

/// Every change a user can make. Edits are saved one by one as they happen, so a crash
/// loses nothing, and replaying them gives the same result.
public enum Edit: Codable, Sendable, Equatable {
    case renameProject(String)
    case renameRoom(Room.ID, String)
    case setRoomType(Room.ID, RoomType)
    /// A new scan or an undo.
    case replaceBuilding(Building)
    /// Any change to one floor. Holds the result, so replaying it later can't turn out differently.
    case replaceFloor(Floor)
    /// Adds, changes and removes furniture of the design being shown.
    case changeItems([PlacedItem], removed: [PlacedItem.ID])
    /// Builds a kitchen in place of an earlier version of it. Without a plan, it is removed.
    case setKitchen(Kitchen.ID, Kitchen?, [PlacedItem])
    /// Covers the surfaces of a room. Nil leaves them as they are.
    case setSurfaces(Room.ID, RoomSurfaces?)
    case replaceDesigns([Design], active: Design.ID)
    /// Shows another design.
    case showDesign(Design.ID)
    /// Prices and notes. Not part of what undo brings back.
    case setShopping(Shopping?)
}

extension Project {
    /// Applies an edit. Edits that refer to something missing change only the revision.
    public mutating func apply(_ edit: Edit, at date: Date) {
        switch edit {
        case .renameProject(let name):
            self.name = name
        case .renameRoom(let id, let name):
            updateRoom(id) { $0.name = name }
        case .setRoomType(let id, let type):
            updateRoom(id) { $0.type = type }
        case .replaceBuilding(let building):
            self.building = building
        case .replaceFloor(let floor):
            if let index = building.floors.firstIndex(where: { $0.id == floor.id }) {
                building.floors[index] = floor
            }
        case .changeItems(let changed, let removed):
            let removed = Set(removed)
            var items = self.items.filter { !removed.contains($0.id) }
            for item in changed {
                if let index = items.firstIndex(where: { $0.id == item.id }) {
                    items[index] = item
                } else {
                    items.append(item)
                }
            }
            self.items = items
        case .setKitchen(let id, let kitchen, let pieces):
            guard let index = designs.firstIndex(where: { $0.id == activeDesign }) else { break }
            designs[index].items = designs[index].items.filter { $0.group != id } + pieces
            let others = (designs[index].kitchens ?? []).filter { $0.id != id }
            let all = others + (kitchen.map { [$0] } ?? [])
            designs[index].kitchens = all.isEmpty ? nil : all
        case .setSurfaces(let room, let surfaces):
            guard let index = designs.firstIndex(where: { $0.id == activeDesign }) else { break }
            var all = designs[index].surfaces ?? []
            let place = all.firstIndex { $0.id == room }
            if let surfaces, !surfaces.isPlain {
                if let place { all[place] = surfaces } else { all.append(surfaces) }
            } else if let place {
                all.remove(at: place)
            }
            designs[index].surfaces = all.isEmpty ? nil : all
        case .replaceDesigns(let designs, let active):
            guard let first = designs.first else { break }
            self.designs = designs
            activeDesign = designs.contains { $0.id == active } ? active : first.id
        case .showDesign(let id):
            if designs.contains(where: { $0.id == id }) { activeDesign = id }
        case .setShopping(let shopping):
            self.shopping = shopping
        }
        revision += 1
        modifiedAt = date
    }

    private mutating func updateRoom(_ id: Room.ID, _ change: (inout Room) -> Void) {
        for floor in building.floors.indices {
            if let room = building.floors[floor].rooms.firstIndex(where: { $0.id == id }) {
                change(&building.floors[floor].rooms[room])
                return
            }
        }
    }
}
