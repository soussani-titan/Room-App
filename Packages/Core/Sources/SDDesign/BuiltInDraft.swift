import Foundation
import SDCatalog
import SDCore

/// A piece of furniture that is being built to measure, and the way back to what it was before.
public struct BuiltInDraft: Sendable, Equatable {
    /// A free stretch of wall.
    public struct Space: Sendable, Equatable, Identifiable {
        public let wall: Room.Edge
        /// From the left end, as seen from the front.
        public let range: ClosedRange<Double>
        /// Whether something solid stands at its ends.
        public let isClosed: (left: Bool, right: Bool)
        let start: PlanPoint
        let direction: PlanPoint

        public var length: Double { range.upperBound - range.lowerBound }
        public var isAlcove: Bool { isClosed.left && isClosed.right }
        public var id: String { "\(wall.wall)\(wall.side)\(Int(range.lowerBound * 100))" }
        public var middle: PlanPoint { start + direction * ((range.lowerBound + range.upperBound) / 2) }

        public static func == (a: Self, b: Self) -> Bool {
            a.wall == b.wall && a.range == b.range && a.isClosed == b.isClosed && a.start == b.start
        }

        /// What furniture can use: walls are never quite straight.
        var usable: ClosedRange<Double> {
            let low = range.lowerBound + (isClosed.left ? BuiltInDraft.tolerance : 0)
            return low...max(range.upperBound - (isClosed.right ? BuiltInDraft.tolerance : 0), low)
        }
    }

    /// Left free beside solid walls, and under the ceiling.
    public static let tolerance = 0.01

    public let floor: Floor
    public let room: Room
    public private(set) var item: PlacedItem
    private var history: [PlacedItem] = []
    private var topic: String?

    // MARK: Starting

    /// Something new where it fits best. Nil when no wall has space for it.
    public init?(_ kind: BuiltIn, _ floor: Floor, _ room: Room, among items: [PlacedItem] = []) {
        self.floor = floor
        self.room = room
        let usual = kind.usual
        let height = min(usual.height ?? .infinity, Self.ceiling(room))
        var best: (item: PlacedItem, cost: Double)?
        for space in Self.spaces(floor, room, [0, height, usual.depth]) where space.length >= 0.6 {
            let usable = space.usable.upperBound - space.usable.lowerBound
            // What is between two walls, or nearly as long as a wall, fills it from end to end.
            let fills = usable < usual.width * (space.isAlcove ? 1.4 : 1.15)
            let width = Self.mm(fills ? usable : usual.width)
            let size = SIMD3(width, height, usual.depth)
            let cabinet = kind.cabinet(size)
            var item = PlacedItem(
                catalogID: kind.catalogID, floor: floor.id, position: .zero, size: size,
                joinery: .cabinet(cabinet))
            item.size.z += cabinet.hasHandles ? Cabinet.handleDepth : 0
            for share in fills ? [0] : [0, 1, 0.5] {
                item.stand(in: space, from: space.usable.lowerBound + (usable - width) * share)
                let blocking = Kitchen.inTheWay(of: [item], among: items).count
                let cost =
                    Double(blocking) * 10 + abs(usual.width - width) - (fills ? 0.5 : 0)
                    + (share == 0.5 ? 0.3 : 0)
                if cost < best?.cost ?? .infinity { best = (item, cost) }
            }
        }
        guard let best else { return nil }
        item = best.item
        normalize()
    }

    /// Changes something that is there. Every cabinet of the catalog can be changed this way.
    public init?(changing item: PlacedItem, in floor: Floor) {
        guard Self.canChange(item), let room = floor.room(at: item.position) else { return nil }
        self.floor = floor
        self.room = room
        self.item = item
        if item.joinery == nil, case .cabinet(let cabinet) = item.shape {
            self.item.joinery = .cabinet(cabinet)
        }
        normalize()
    }

    public static func canChange(_ item: PlacedItem) -> Bool {
        guard case .cabinet = item.shape else { return false }
        // Parts of a kitchen have a planner of their own.
        return item.mount == .floor && !item.catalogID.hasPrefix("fitted-")
    }

    private mutating func normalize() { write(editor) }

    private static func mm(_ value: Double) -> Double { (value * 1000 + 1e-6).rounded(.down) / 1000 }
    private static func ceiling(_ room: Room) -> Double {
        mm(room.type.isOutdoor ? 2.4 : room.finishedHeight - tolerance)
    }

    // MARK: Spaces

    private static func spaces(_ floor: Floor, _ room: Room, _ size: SIMD3<Double>) -> [Space] {
        var style = Kitchen.Style()
        style.depth = size.z
        style.counterHeight = size.y
        let site = KitchenSite(floor, room, style)
        return site.walls(atLeast: 0.4).flatMap { line -> [Space] in
            guard case .wall(let edge) = line.place else { return [] }
            return line.stretches.filter { $0.upperBound - $0.lowerBound >= 0.4 }.map { range in
                Space(
                    wall: edge, range: range,
                    isClosed: (
                        site.isClosed(line, at: range.lowerBound), site.isClosed(line, at: range.upperBound)
                    ), start: line.start, direction: line.direction)
            }
        }
    }

    /// Where something of its height and depth can stand.
    public var spaces: [Space] { Self.spaces(floor, room, item.size) }

    /// The one it stands in now.
    public var space: Space? { spaces.first { place(in: $0) != nil } }

    /// Where its left side is in a space, if it stands there.
    private func place(in space: Space) -> Double? {
        let along = space.direction
        guard item.along.dot(along) > 0.9998 else { return nil }
        let back = item.position - item.front * (item.size.z / 2) - space.start
        let middle = along.dot(back)
        guard abs(along.cross(back)) < 0.05, space.range.contains(middle) else { return nil }
        return middle - item.size.x / 2
    }

    /// Moves it to a space, and fills that if it is narrower or `fills` is set.
    public mutating func move(to space: Space, fills: Bool = false) {
        remember()
        let usable = space.usable.upperBound - space.usable.lowerBound
        if fills || item.size.x > usable {
            var editor = editor
            editor.resize(to: [Self.mm(usable), editor.size.y, editor.size.z])
            write(editor)
        }
        item.stand(in: space, from: space.usable.lowerBound)
    }

    public var fillsSpace: Bool {
        guard let space else { return false }
        return item.size.x > space.usable.upperBound - space.usable.lowerBound - 0.0025
    }

    // MARK: Changes

    public var canUndo: Bool { !history.isEmpty }

    public mutating func undo() {
        if let last = history.popLast() { item = last }
        topic = nil
    }

    private mutating func remember(_ topic: String? = nil) {
        if topic == nil || topic != self.topic { history.append(item) }
        self.topic = topic
    }

    public var cabinet: Cabinet { editor.cabinet }

    public var editor: CabinetEditor {
        guard case .cabinet(let cabinet) = item.joinery else {
            return CabinetEditor(Cabinet([.init([.init(.open)])]), size: item.size)
        }
        let handles = cabinet.hasHandles ? Cabinet.handleDepth : 0
        return CabinetEditor(cabinet, size: [item.size.x, item.size.y, item.size.z - handles])
    }

    private mutating func write(_ editor: CabinetEditor) {
        // Its back stays at the wall.
        let back = item.position - item.front * (item.size.z / 2)
        item.joinery = .cabinet(editor.cabinet)
        item.size = editor.size
        item.size.z += editor.cabinet.hasHandles ? Cabinet.handleDepth : 0
        item.position = back + item.front * (item.size.z / 2)
        // Parts that the piece from the catalog doesn't have.
        let known = item.catalogItem?.finishes ?? [:]
        for slot in slots where known[slot] == nil && item.colors[slot] == nil {
            switch slot {
            case .handles, .legs, .metal: item.setFinish(Finish(.metal, 0x2A2B2D), of: slot)
            default: item.setFinish(item.finish(.body), of: slot)
            }
        }
    }

    /// Parts that have a colour to choose.
    public var slots: [Slot] {
        let cabinet = cabinet
        let fills = cabinet.columns.flatMap { $0.rows.map(\.fill) }
        var slots: [Slot] = [.body]
        if cabinet.doors != nil || fills.contains(where: \.hasFront) { slots.append(.front) }
        if cabinet.hasTop { slots.append(.top) }
        if cabinet.base == .legs || cabinet.base == .castors || cabinet.baseHeight != nil {
            slots.append(.legs)
        }
        if cabinet.hasHandles { slots.append(.handles) }
        if fills.contains(.rail) { slots.append(.metal) }
        return slots
    }

    /// Changes what it is made of.
    public mutating func edit(_ make: (inout CabinetEditor) -> Void) {
        var changed = editor
        make(&changed)
        guard changed != editor else { return }
        remember()
        write(changed)
    }

    /// - Parameter topic: changes in a row with the same one are undone together.
    public mutating func paint(_ slot: Slot, _ finish: Finish, about topic: String? = nil) {
        guard item.finish(slot) != finish else { return }
        remember(topic)
        item.setFinish(finish, of: slot)
    }

    /// Sizes it can have where it stands: width, height and depth.
    public var limits: (width: ClosedRange<Double>, height: ClosedRange<Double>, depth: ClosedRange<Double>) {
        let widest = space.map { $0.usable.upperBound - $0.usable.lowerBound } ?? 6
        return (0.3...max(Self.mm(widest), 0.3), 0.3...max(Self.ceiling(room), 0.3), 0.15...1)
    }

    public mutating func setWidth(_ width: Double) {
        let range = limits.width
        let (space, left) = (space, space.flatMap(place))
        let old = item.size.x
        remember()
        var editor = editor
        editor.resize(to: [min(max(width, range.lowerBound), range.upperBound), editor.size.y, editor.size.z])
        write(editor)
        guard let space, let left else { return }
        // It stays at the end at which it stood.
        let usable = space.usable
        let new = item.size.x
        let goal: Double
        if left - usable.lowerBound < 0.03 {
            goal = usable.lowerBound
        } else if usable.upperBound - left - old < 0.03 {
            goal = usable.upperBound - new
        } else {
            goal = left + (old - new) / 2
        }
        item.stand(in: space, from: min(max(goal, usable.lowerBound), usable.upperBound - new))
    }

    public mutating func setHeight(_ height: Double) {
        let range = limits.height
        edit {
            $0.resize(to: [
                $0.size.x, min(max(height, range.lowerBound), range.upperBound), $0.size.z,
            ])
        }
    }

    /// - Parameter depth: without handles.
    public mutating func setDepth(_ depth: Double) {
        let range = limits.depth
        edit {
            $0.resize(to: [
                $0.size.x, $0.size.y, min(max(depth, range.lowerBound), range.upperBound),
            ])
        }
    }
}

extension PlacedItem {
    /// Puts its back against a wall.
    fileprivate mutating func stand(in space: BuiltInDraft.Space, from left: Double) {
        let normal = space.direction.perpendicular
        angle = atan2(-normal.x, normal.y)
        position = space.start + space.direction * (left + size.x / 2) + normal * (size.z / 2)
    }
}

extension BuiltIn {
    /// The room it suits best.
    public func room(in floor: Floor) -> Room? {
        let suited = Catalog.item(catalogID)?.rooms ?? []
        let inside = floor.rooms.filter { !$0.type.isOutdoor }
        func largest(_ rooms: [Room]) -> Room? { rooms.max { floor.area(of: $0) < floor.area(of: $1) } }
        return largest(inside.filter { suited.contains($0.type) }) ?? largest(inside) ?? floor.rooms.first
    }
}
