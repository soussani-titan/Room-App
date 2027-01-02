import Foundation
import SDCore

/// Several ways to furnish one home. All of them share its walls.
extension Project {
    public var hasVariants: Bool { designs.count > 1 }

    public func design(_ id: Design.ID) -> Design? { designs.first { $0.id == id } }

    /// A name for a new design that no other one has.
    public func unusedDesignName(_ name: String) -> String {
        let taken = Set(designs.map(\.name))
        if !taken.contains(name) { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !taken.contains($0) } ?? name
    }

    /// "Design 2", or the next number that is free.
    public var nextDesignName: String {
        let names = Set(designs.map(\.name))
        let numbers = designs.count + 1...2 * designs.count + 1
        return numbers.lazy.map { "Design \($0)" }.first { !names.contains($0) } ?? "Design"
    }

    /// Adds a design after the one it copies, and shows it.
    /// - Parameter source: nil for one without furniture, paint or kitchens.
    public func addingDesign(copying source: Design.ID?, named name: String) -> Edit {
        var new = Design(name: name)
        let place = designs.firstIndex { $0.id == source }
        if let place {
            // The pieces keep their identity, so two designs can be compared piece by piece.
            new.items = designs[place].items
            new.kitchens = designs[place].kitchens
            new.surfaces = designs[place].surfaces
        }
        var all = designs
        all.insert(new, at: place.map { $0 + 1 } ?? all.count)
        return .replaceDesigns(all, active: new.id)
    }

    public func renamingDesign(_ id: Design.ID, to name: String) -> Edit? {
        guard let place = designs.firstIndex(where: { $0.id == id }), designs[place].name != name else {
            return nil
        }
        var all = designs
        all[place].name = name
        return .replaceDesigns(all, active: activeDesign)
    }

    /// Nil for the last one: a home always has a design.
    public func deletingDesign(_ id: Design.ID) -> Edit? {
        guard hasVariants, let place = designs.firstIndex(where: { $0.id == id }) else { return nil }
        var all = designs
        all.remove(at: place)
        return .replaceDesigns(all, active: id == activeDesign ? all[max(place - 1, 0)].id : activeDesign)
    }

    /// Takes furniture out of every design, for example with the room it stood in.
    public func deletingItems(where isGone: (PlacedItem) -> Bool) -> Edit? {
        guard designs.contains(where: { $0.items.contains(where: isGone) }) else { return nil }
        if !designs.contains(where: { $0.id != activeDesign && $0.items.contains(where: isGone) }) {
            return .changeItems([], removed: items.filter(isGone).map(\.id))
        }
        var all = designs
        for index in all.indices { all[index].items.removeAll(where: isGone) }
        return .replaceDesigns(all, active: activeDesign)
    }
}
