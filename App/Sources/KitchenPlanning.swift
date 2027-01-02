import Observation
import SDCore
import SDDesign

/// Plans a kitchen in the background. Changes made meanwhile wait and are then made together.
@MainActor
@Observable
final class KitchenPlanning {
    /// Nil until the first plan is there.
    private(set) var draft: KitchenDraft?
    private(set) var pieces: [PlacedItem] = []
    private(set) var possibleWalls: [Room.Edge] = []
    private(set) var choices: KitchenDraft.Choices?
    private(set) var isWorking = false
    var selection: KitchenDraft.Selection? {
        didSet { if selection != oldValue { refreshChoices() } }
    }

    typealias Change = @Sendable (inout KitchenDraft, inout KitchenDraft.Selection?) -> Void

    @ObservationIgnored private var changes: [Change] = []

    private struct Result: Sendable {
        var draft: KitchenDraft
        var selection: KitchenDraft.Selection?
        var pieces: [PlacedItem]
        var walls: [Room.Edge]
        var choices: KitchenDraft.Choices?
    }

    /// Starts over in a room, or with a kitchen that is there already.
    func start(_ floor: Floor, _ room: Room, changing kitchen: Kitchen?) async {
        changes = []
        selection = nil
        isWorking = true
        let result = await Task.detached(priority: .userInitiated) {
            Self.result(KitchenDraft(floor, room, changing: kitchen), nil)
        }.value
        guard !Task.isCancelled else { return }
        show(result)
        isWorking = false
        makeChanges()
    }

    func change(about topic: String? = nil, _ make: @escaping @Sendable (inout Kitchen) -> Void) {
        perform { draft, _ in draft.change(about: topic, make) }
    }

    func perform(_ change: @escaping Change) {
        changes.append(change)
        makeChanges()
    }

    private func makeChanges() {
        guard !isWorking, draft != nil, !changes.isEmpty else { return }
        isWorking = true
        Task {
            while let draft, !changes.isEmpty {
                let (next, selection) = (changes, selection)
                changes = []
                let result = await Task.detached(priority: .userInitiated) {
                    var (draft, selection) = (draft, selection)
                    for change in next { change(&draft, &selection) }
                    return Self.result(draft, selection)
                }.value
                show(result)
            }
            isWorking = false
        }
    }

    private nonisolated static func result(_ draft: KitchenDraft, _ selection: KitchenDraft.Selection?)
        -> Result
    {
        let choices = selection.flatMap(draft.choices)
        return Result(
            draft: draft, selection: choices == nil ? nil : selection,
            pieces: KitchenBuilder.pieces(of: draft.kitchen, in: draft.floor), walls: draft.possibleWalls,
            choices: choices)
    }

    private func show(_ result: Result) {
        draft = result.draft
        pieces = result.pieces
        possibleWalls = result.walls
        selection = result.selection
        choices = result.choices
    }

    private func refreshChoices() { choices = selection.flatMap { draft?.choices(for: $0) } }
}
