import SDCatalog
import SDCore
import SDPlan2D

/// A kitchen while it is being planned: what is on screen, and the way back to what was before.
///
/// Planning takes a moment, so an app makes its changes to a copy in the background.
public struct KitchenDraft: Sendable, Equatable {
    public struct State: Sendable, Equatable {
        /// Without rows when nothing fits.
        public fileprivate(set) var kitchen: Kitchen
        public fileprivate(set) var missing: [KitchenPlanner.Missing] = []
        /// Chosen by the user. Nil leaves the choice to the planner.
        public fileprivate(set) var walls: [Room.Edge]?
        /// Single cabinets were changed since the rows were planned.
        public fileprivate(set) var isEdited = false
        fileprivate var variant = 0
        fileprivate var shown: [KitchenPlanner.Plan] = []
    }

    public let floor: Floor
    public let room: Room
    public private(set) var state: State
    /// The home changed since this kitchen was planned, and it had to be planned again.
    public private(set) var isOutdated = false
    private var history: [State] = []
    /// What the last change was about, if the next one may be about the same.
    private var topic: String?

    /// Starts a new kitchen, or changes one. Only a new one needs planning.
    public init(_ floor: Floor, _ room: Room, changing kitchen: Kitchen? = nil) {
        self.floor = floor
        self.room = room
        guard let kitchen else {
            state = State(kitchen: Kitchen(floor: floor.id, room: room.id))
            plan()
            return
        }
        // Later changes stay on these walls.
        state = State(kitchen: kitchen, walls: kitchen.walls, isEdited: true)
        if !KitchenSite(floor, room, kitchen.style).fits(kitchen) {
            isOutdated = true
            plan()
        }
    }

    public var kitchen: Kitchen { state.kitchen }
    public var isEmpty: Bool { kitchen.runs.isEmpty }
    public var canUndo: Bool { !history.isEmpty }
    /// Walls of the room with space for cabinets.
    public var possibleWalls: [Room.Edge] { KitchenPlanner(floor, room).walls(kitchen.style) }
    public var usedWalls: [Room.Edge] { state.walls ?? kitchen.walls }

    // MARK: Changes

    public mutating func undo() {
        if let last = history.popLast() { state = last }
        topic = nil
    }

    private mutating func remember(_ topic: String? = nil) {
        if topic == nil || topic != self.topic { history.append(state) }
        self.topic = topic
    }

    /// Changes wishes or looks. Rows are planned again only if the change can affect them.
    /// - Parameter topic: changes in a row with the same one are undone together.
    public mutating func change(about topic: String? = nil, _ make: (inout Kitchen) -> Void) {
        var kitchen = state.kitchen
        make(&kitchen)
        guard kitchen != state.kitchen else { return }
        remember(topic)
        let old = state.kitchen
        state.kitchen = kitchen
        if kitchen.wishes != old.wishes {
            state.variant = 0
            plan()
        } else if kitchen.style.sizes != old.style.sizes {
            plan()
        } else {
            // Other layouts get the new looks as well.
            for index in state.shown.indices { state.shown[index].kitchen.style = kitchen.style }
        }
    }

    public mutating func toggle(_ wall: Room.Edge) {
        var walls = usedWalls
        if let index = walls.firstIndex(of: wall) { walls.remove(at: index) } else { walls.append(wall) }
        choose(walls.isEmpty ? nil : walls)
    }

    /// - Parameter walls: nil lets the planner choose.
    public mutating func choose(_ walls: [Room.Edge]?) {
        guard walls != state.walls else { return }
        remember()
        state.walls = walls
        state.variant = 0
        plan()
    }

    /// Shows a different plan for the same wishes, and starts over after the last one.
    public mutating func showAnother() {
        let planner = KitchenPlanner(floor, room)
        let base = kitchen.withoutRuns
        guard
            let next = planner.another(than: state.shown, base, walls: usedWalls)
                ?? planner.plan(base, walls: state.walls),
            next.kitchen.runs != kitchen.runs
        else { return }
        remember()
        show(next)
    }

    mutating func edit(_ kitchen: Kitchen?) {
        guard let kitchen, kitchen != state.kitchen else { return }
        remember()
        state.kitchen = kitchen
        state.isEdited = true
    }

    private mutating func plan() {
        state.shown = []
        let planner = KitchenPlanner(floor, room)
        let base = kitchen.withoutRuns
        var plan = planner.plan(base, walls: state.walls, variant: state.variant)
        plan?.variant = state.variant
        if let plan {
            show(plan)
        } else {
            state.kitchen = base
            state.missing = KitchenPlanner.Missing.allCases.filter { [.sink, .hob].contains($0) }
            state.isEdited = false
        }
    }

    private mutating func show(_ plan: KitchenPlanner.Plan) {
        if plan.variant == 0 { state.shown = [] }
        state.kitchen = plan.kitchen
        state.missing = plan.missing
        state.variant = plan.variant
        state.shown.append(plan)
        state.isEdited = false
    }
}

// MARK: - Single units

extension KitchenDraft {
    public struct Selection: Sendable, Equatable {
        public var run: Int
        public var position: KitchenElevation.Position

        public init(run: Int, position: KitchenElevation.Position) {
            self.run = run
            self.position = position
        }

        fileprivate var spot: (isUpper: Bool, index: Int) { (position.isUpper, position.index) }
    }

    /// What can be done with a unit.
    public struct Choices: Sendable, Equatable {
        public var unit: Kitchen.Unit
        public var kinds: [Kitchen.Unit.Kind] = []
        public var widths: [Double] = []
        public var canMoveLeft = false
        public var canMoveRight = false
        public var canSplit = false
    }

    private var editor: KitchenEditor { KitchenEditor(floor, room) }

    /// Nil when the unit isn't there any more.
    public func choices(for selection: Selection) -> Choices? {
        guard kitchen.runs.indices.contains(selection.run) else { return nil }
        let (run, index) = (selection.run, selection.position.index)
        let units = selection.position.isUpper ? kitchen.runs[run].upper : kitchen.runs[run].lower
        guard units.indices.contains(index), units[index].kind != .gap else { return nil }
        var choices = Choices(unit: units[index])
        choices.kinds = editor.kinds(for: selection.spot, run: run, in: kitchen)
        guard !selection.position.isUpper else { return choices }
        choices.widths = editor.widths(for: index, run: run, in: kitchen)
        choices.canMoveLeft = editor.moving(index, by: -1, run: run, in: kitchen) != nil
        choices.canMoveRight = editor.moving(index, by: 1, run: run, in: kitchen) != nil
        choices.canSplit = editor.splitting(index, run: run, in: kitchen) != nil
        return choices
    }

    /// - Returns: where the unit is now.
    public mutating func move(_ selection: Selection, by step: Int) -> Selection {
        guard !selection.position.isUpper,
            let changed = editor.moving(selection.position.index, by: step, run: selection.run, in: kitchen)
        else { return selection }
        edit(changed)
        var selection = selection
        selection.position.index += step
        return selection
    }

    /// - Returns: where the unit is now.
    public mutating func resize(_ selection: Selection, to width: Double) -> Selection {
        let (run, index) = (selection.run, selection.position.index)
        guard !selection.position.isUpper,
            let changed = editor.resizing(index, to: width, run: run, in: kitchen)
        else { return selection }
        // The one before it may have made room for it altogether.
        let isShifted =
            changed.runs[run].lower.count < kitchen.runs[run].lower.count
            && Array(changed.runs[run].lower.prefix(index)) != Array(kitchen.runs[run].lower.prefix(index))
        edit(changed)
        var selection = selection
        if isShifted { selection.position.index -= 1 }
        return selection
    }

    public mutating func set(_ kind: Kitchen.Unit.Kind, at selection: Selection) {
        edit(editor.setting(kind, at: selection.spot, run: selection.run, in: kitchen))
    }

    public mutating func split(_ selection: Selection) {
        guard !selection.position.isUpper else { return }
        edit(editor.splitting(selection.position.index, run: selection.run, in: kitchen))
    }

    /// The middle of a wall, as far as a row can use it.
    public func middle(of wall: Room.Edge) -> PlanPoint? {
        guard let line = KitchenSite(floor, room, kitchen.style).line(.wall(wall)) else { return nil }
        return line.point((line.range.lowerBound + line.range.upperBound) / 2)
    }
}

extension Kitchen {
    fileprivate var withoutRuns: Kitchen {
        var kitchen = self
        kitchen.runs = []
        return kitchen
    }

    /// Those that rows stand along, each once.
    var walls: [Room.Edge] {
        runs.reduce(into: []) { walls, run in
            if case .wall(let edge) = run.place, !walls.contains(edge) { walls.append(edge) }
        }
    }

    /// Furniture that stands where its pieces go. Rugs and locked things are left alone.
    public static func inTheWay(of pieces: [PlacedItem], among items: [PlacedItem]) -> [PlacedItem] {
        let own = Set(pieces.compactMap(\.group))
        let ids = Set(pieces.map(\.id))
        return items.filter { item in
            guard !item.isLocked, !ids.contains(item.id), item.catalogItem?.isRug != true,
                item.group.map(own.contains) != true
            else { return false }
            return pieces.contains {
                $0.floor == item.floor && $0.overlaps(item, tolerance: 0.02)
                    && $0.heights.overlaps(item.heights)
            }
        }
    }
}

extension Kitchen.Style {
    /// Everything that decides what fits where.
    fileprivate var sizes: [Double] {
        [counterHeight, worktopThickness, overhang, depth, plinth, clearance, wallHeight, wallDepth, seating]
    }
}

extension KitchenSite {
    /// Whether every row still stands on free wall.
    func fits(_ kitchen: Kitchen) -> Bool {
        let outline = floor.outline(of: room, .finished)
        return kitchen.runs.allSatisfy { run in
            guard let line = line(run.place) else { return false }
            let (low, high) = (run.start, run.start + run.length)
            if line.isFree {
                return [low, high].allSatisfy {
                    PlanGeometry.contains(outline, line.point($0) + line.normal * (style.depth / 2))
                }
            }
            return line.stretches.contains { $0.lowerBound < low + 0.02 && $0.upperBound > high - 0.02 }
        }
    }
}
