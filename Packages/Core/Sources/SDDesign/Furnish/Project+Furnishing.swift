import SDCatalog
import SDCore

extension Project {
    /// What to furnish a room with. Do this in the background, a large room takes a moment.
    public func furnisher(for room: Room.ID, _ wishes: FurnishingWishes) -> Furnisher? {
        guard let floor = building.floors.first(where: { $0.rooms.contains { $0.id == room } }),
            let here = floor.rooms.first(where: { $0.id == room })
        else { return nil }
        let eatsElsewhere = building.floors.contains { other in
            other.rooms.contains { $0.type == .kitchen && $0.id != room && other.area(of: $0, .finished) > 9 }
        }
        return Furnisher(
            floor, here, items, wishes, wells: StairWell.all(in: building, items),
            eatsElsewhere: eatsElsewhere)
    }

    /// The design with rooms furnished and coloured.
    /// - Parameter name: of a new design that shows it, which leaves this one as it is. Nil changes this one.
    public func furnishing(_ rooms: [FurnishedRoom], _ wishes: FurnishingWishes, asDesign name: String?)
        -> Edit?
    {
        guard let place = designs.firstIndex(where: { $0.id == activeDesign }) else { return nil }
        var design = name.map { Design(name: $0) } ?? designs[place]
        design.items = designs[place].items
        design.kitchens = designs[place].kitchens
        design.surfaces = designs[place].surfaces
        for room in rooms {
            let gone = Set(room.removed)
            design.items.removeAll { gone.contains($0.id) }
            design.items += room.added
            if let kitchen = room.kitchen { design.kitchens = (design.kitchens ?? []) + [kitchen] }
            if wishes.hasColors, let palette = RoomPalette.item(wishes.palette) {
                design.apply(palette, to: room.id, in: building)
            }
        }
        guard design != designs[place] else { return nil }
        var all = designs
        if name == nil { all[place] = design } else { all.insert(design, at: place + 1) }
        return .replaceDesigns(all, active: design.id)
    }
}

extension Design {
    /// Colours a room: its surfaces, its furniture and its kitchen.
    mutating func apply(_ palette: RoomPalette, to id: Room.ID, in building: Building) {
        guard let floor = building.floors.first(where: { $0.rooms.contains { $0.id == id } }),
            let room = floor.rooms.first(where: { $0.id == id })
        else { return }
        let longest = floor.sides(of: room, .finished).filter { side in
            side.edges.allSatisfy { floor.wall($0.wall)?.kind == .solid }
        }.max { $0.length < $1.length }
        var all = surfaces ?? []
        let old = all.first { $0.id == id }
        let new = palette.surfaces(for: room, longest: longest?.edges.first, keeping: old)
        all.removeAll { $0.id == id }
        if let new, !new.isPlain { all.append(new) }
        surfaces = all

        var looks: [Kitchen.ID: (old: Kitchen.Style, new: Kitchen.Style)] = [:]
        kitchens = kitchens?.map { kitchen in
            guard kitchen.room == id else { return kitchen }
            var new = kitchen
            new.style = palette.applied(to: kitchen.style)
            looks[kitchen.id] = (kitchen.style, new.style)
            return new
        }
        for index in items.indices {
            guard items[index].floor == floor.id, floor.room(at: items[index].position)?.id == id else {
                continue
            }
            if let look = items[index].group.flatMap({ looks[$0] }) {
                items[index].change(look.old, to: look.new)
            } else {
                items[index] = palette.applied(to: items[index])
            }
        }
    }
}

extension PlacedItem {
    /// Gives a piece of a kitchen the new look, wherever it has the old one.
    fileprivate mutating func change(_ old: Kitchen.Style, to new: Kitchen.Style) {
        let pairs = [(old.fronts, new.fronts), (old.worktop, new.worktop), (old.handles, new.handles)]
        for slot in catalogItem?.finishes.keys.sorted(by: { $0.rawValue < $1.rawValue }) ?? [] {
            let now = finish(slot)
            if let pair = pairs.first(where: { $0.0 == now }), pair.0 != pair.1 {
                setFinish(pair.1, of: slot)
            }
        }
    }
}
