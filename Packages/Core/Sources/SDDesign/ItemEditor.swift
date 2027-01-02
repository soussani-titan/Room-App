import Foundation
import SDCatalog
import SDCore

/// Selecting and moving furniture, the same way on the plan, in 3D and in AR.
///
/// Holds no views and no storage. A drag changes only `changed`; the items to save come back
/// when the finger lifts.
public struct ItemEditor: Sendable {
    public private(set) var selection: Set<PlacedItem.ID> = []
    /// Taps add to the selection instead of replacing it.
    public var selectsMore = false
    /// Items that look different while a drag goes on.
    public private(set) var changed: [PlacedItem] = []
    public private(set) var guides: [ItemSnapper.Guide] = []
    /// Counts snaps, for haptics.
    public private(set) var snaps = 0
    /// Free space between walls and furniture.
    public var gap = 0.0
    /// Distances to walls are multiples of this.
    public var grid = 0.05
    private var drag: Drag?
    private var isSnapped = false

    private struct Drag: Sendable {
        enum Kind: Sendable {
            case move(from: PlanPoint)
            /// The finger's direction from the middle, and what angles are multiples of.
            case turn(from: Double, around: PlanPoint, base: Double)
        }
        let kind: Kind
        let items: [PlacedItem]
        /// The one under the finger, which snaps. The others keep their places around it.
        let lead: PlacedItem
        let hugsWalls: Bool
        let snapper: ItemSnapper
    }

    /// Angles are multiples of this.
    public static let turnStep = Double.pi / 12

    public init() {}

    public var isDragging: Bool { drag != nil }

    // MARK: Selecting

    public mutating func select(_ ids: Set<PlacedItem.ID>) {
        cancel()
        selection = ids
        if ids.isEmpty { selectsMore = false }
    }

    /// Selects what was tapped, with its whole group. Nil when nothing was.
    public mutating func tap(_ id: PlacedItem.ID?, in items: [PlacedItem]) {
        guard let id, let item = items.first(where: { $0.id == id }) else { return select([]) }
        let tapped = Set(
            items.filter { $0.id == id || item.group != nil && $0.group == item.group }.map(\.id))
        guard selectsMore else { return select(tapped) }
        cancel()
        selection = selection.contains(id) ? selection.subtracting(tapped) : selection.union(tapped)
    }

    /// Lets go of what no longer exists, for example after undo.
    public mutating func refresh(for items: [PlacedItem]) {
        cancel()
        selection.formIntersection(items.map(\.id))
        if selection.isEmpty { selectsMore = false }
    }

    /// All items as they look now.
    public func shown(_ items: [PlacedItem]) -> [PlacedItem] {
        guard !changed.isEmpty else { return items }
        let new = Dictionary(changed.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        return items.map { new[$0.id] ?? $0 }
    }

    // MARK: Dragging

    /// Starts moving the selection if the item under the finger belongs to it.
    public mutating func beginMove(
        _ id: PlacedItem.ID, at point: PlanPoint, in floor: Floor, _ items: [PlacedItem]
    )
        -> Bool
    {
        guard selection.contains(id) else { return false }
        return begin(id, in: floor, items) { _ in .move(from: point) }
    }

    /// Starts turning the selection around its middle.
    public mutating func beginTurn(towards angle: Double, in floor: Floor, _ items: [PlacedItem]) -> Bool {
        guard let id = items.first(where: { selection.contains($0.id) && !$0.isLocked })?.id else {
            return false
        }
        return begin(id, in: floor, items) { moving in
            let bounds = PlanGeometry.bounds(moving.flatMap(\.footprint)) ?? (.zero, .zero)
            let middle = moving.count == 1 ? moving[0].position : (bounds.min + bounds.max) / 2
            let wall = Surroundings(floor, []).nearestFace(to: middle)
            return .turn(from: angle, around: middle, base: wall?.angle ?? 0)
        }
    }

    private mutating func begin(
        _ id: PlacedItem.ID, in floor: Floor, _ items: [PlacedItem], _ kind: ([PlacedItem]) -> Drag.Kind
    ) -> Bool {
        cancel()
        let own = items.filter { $0.floor == floor.id }
        var ids = Set(own.filter { selection.contains($0.id) && !$0.isLocked }.map(\.id))
        ids.formUnion(own.standing(on: ids))
        guard ids.contains(id), let lead = own.first(where: { $0.id == id }) else { return false }
        let moving = own.filter { ids.contains($0.id) }
        let around = Surroundings(floor, own, without: ids)
        var snapper = ItemSnapper(around)
        snapper.gap = gap
        snapper.grid = grid
        let isAlone = moving.allSatisfy { $0.id == id || $0.mount == .surface }
        drag = Drag(
            kind: kind(moving), items: moving, lead: lead,
            hugsWalls: isAlone && WallContacts(of: lead, in: around).hasBack, snapper: snapper)
        isSnapped = false
        return true
    }

    /// - Parameter reach: how far things jump into place, in metres.
    public mutating func move(to point: PlanPoint, reach: Double) {
        guard let drag, case .move(let from) = drag.kind else { return }
        var lead = drag.lead
        lead.position += point - from
        let result = drag.snapper.snap(lead, hugsWalls: drag.hugsWalls, reach: reach)
        carry(drag, to: result.item)
        guides = result.guides
        note(result.isSnapped)
    }

    /// - Parameter isFree: lets the selection have any angle, apart from a slight pull to right angles.
    public mutating func turn(towards angle: Double, isFree: Bool = false) {
        guard let drag, case .turn(let from, let middle, let base) = drag.kind else { return }
        // A picture can't turn away from its wall.
        guard drag.lead.mount != .wall else { return }
        var target = drag.lead.angle + angle - from
        let step = isFree ? Double.pi / 2 : Self.turnStep
        let round = base + ((target - base) / step).rounded() * step
        let snaps = !isFree || abs(round - target) < 0.07
        if snaps { target = round }
        let turned = target - drag.lead.angle
        var lead = drag.lead
        lead.angle = target.remainder(dividingBy: 2 * .pi)
        lead.position = middle + PlanFrame.turn(lead.position - middle, by: turned)
        if drag.items.allSatisfy({ $0.id == lead.id || $0.mount == .surface }) {
            lead = drag.snapper.pushedOut(lead)
        }
        let before = changed.first { $0.id == lead.id }?.angle ?? drag.lead.angle
        carry(drag, to: lead)
        if snaps, abs((before - lead.angle).remainder(dividingBy: 2 * .pi)) > 1e-6 { self.snaps += 1 }
    }

    /// Moves everything the way the lead moved.
    private mutating func carry(_ drag: Drag, to lead: PlacedItem) {
        let angle = lead.angle - drag.lead.angle
        changed = drag.items.map { item in
            guard item.id != lead.id else { return lead }
            var item = item
            item.position = lead.position + PlanFrame.turn(item.position - drag.lead.position, by: angle)
            item.angle = (item.angle + angle).remainder(dividingBy: 2 * .pi)
            return item
        }
    }

    private mutating func note(_ snapped: Bool) {
        if snapped, !isSnapped { snaps += 1 }
        isSnapped = snapped
    }

    /// Returns the items to save.
    public mutating func end() -> [PlacedItem] {
        defer { cancel() }
        guard let drag else { return [] }
        return zip(drag.items, changed).filter { $0 != $1 }.map(\.1)
    }

    public mutating func cancel() {
        drag = nil
        changed = []
        guides = []
    }
}

extension [PlacedItem] {
    /// The item under a finger on the plan. What is on top wins.
    /// - Parameter reach: how far off a finger may be, in metres.
    public func item(at point: PlanPoint, on floor: Floor.ID, reach: Double = 0) -> PlacedItem? {
        let shown = filter { $0.floor == floor && !$0.isHidden }
        return shown.filter { $0.contains(point) }.max { $0.heights.upperBound < $1.heights.upperBound }
            ?? shown.filter { $0.contains(point, margin: reach) }
            .min { ($0.position - point).length < ($1.position - point).length }
    }
}
