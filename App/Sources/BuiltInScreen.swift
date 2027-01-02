import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// Furniture that is built to measure: what is in it, where it fits and how it looks.
struct BuiltInScreen: View {
    enum Start {
        case new(BuiltIn)
        case change(PlacedItem)
    }

    let session: ProjectSession
    let floor: Floor
    let start: Start
    @State var room: Room.ID
    /// Called with what is in the home now.
    let onDone: (PlacedItem) -> Void

    @Environment(\.dismiss) private var dismiss
    /// Nil when nothing fits into the room.
    @State private var draft: BuiltInDraft?
    @State private var selection: Cabinet.Cell?
    @State private var page = Page.inside
    @State private var asksToDiscard = false
    /// Furniture that stands where it goes. Not nil while asking what to do with it.
    @State private var inTheWay: [PlacedItem]?

    private enum Page { case inside, fit, look }

    private var isNew: Bool { if case .new = start { true } else { false } }
    private var others: [PlacedItem] {
        session.project.items.filter { $0.floor == floor.id && $0.id != draft?.item.id }
    }

    var body: some View {
        NavigationStack {
            List {
                if let current = Binding($draft) {
                    switch page {
                    case .inside: BuiltInInside(draft: current, selection: $selection)
                    case .fit:
                        roomPicker
                        BuiltInFit(draft: current, others: others)
                    case .look: BuiltInLook(draft: current)
                    }
                } else {
                    roomPicker
                    ContentUnavailableView(
                        "No Space Here", systemImage: "ruler",
                        description: Text("No wall of this room has enough space for it."))
                }
            }
            .listSectionSpacing(.compact)
            .id(page)  // Every page starts at its top.
            .safeAreaInset(edge: .top, spacing: 0) { if let draft { header(draft) } }
            .navigationTitle(draft?.item.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .onChange(of: room, initial: true) { begin() }
        .onChange(of: draft?.cabinet) {
            if let cell = selection, draft?.editor.contains(cell) != true { selection = nil }
        }
        .interactiveDismissDisabled(draft?.canUndo == true)
        .asksAboutFurniture(inTheWay: $inTheWay, save: save)
    }

    private func begin() {
        selection = nil
        switch start {
        case .new(let kind):
            guard let room = floor.rooms.first(where: { $0.id == room }) else { return }
            draft = BuiltInDraft(kind, floor, room, among: others)
        case .change(let item): if draft == nil { draft = BuiltInDraft(changing: item, in: floor) }
        }
    }

    @ViewBuilder private var roomPicker: some View {
        if isNew, floor.rooms.count > 1 {
            Section {
                Picker("Room", selection: $room) { ForEach(floor.rooms) { Text($0.name).tag($0.id) } }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { if draft?.canUndo == true { asksToDiscard = true } else { dismiss() } }
                .confirmationDialog("Discard your changes?", isPresented: $asksToDiscard) {
                    Button("Discard Changes", role: .destructive) { dismiss() }
                }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Undo", systemImage: "arrow.uturn.backward") { draft?.undo() }
                .disabled(draft?.canUndo != true)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(isNew ? "Add" : "Update", action: finish).disabled(draft == nil)
        }
    }

    // MARK: Preview

    private func header(_ draft: BuiltInDraft) -> some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                DesignPicture(
                    [draft.item], angle: draft.item.angle, turn: 0.45, lift: 0.25,
                    title: "Picture of the furniture")
                if draft.cabinet.doors != nil {
                    let isOpen = draft.cabinet.isShownOpen == true
                    Button(
                        isOpen ? "Show Doors" : "Look Inside",
                        systemImage: isOpen ? "door.left.hand.closed" : "eye"
                    ) {
                        self.draft?.edit { $0.change { $0.isShownOpen = isOpen ? nil : true } }
                    }
                    .buttonStyle(.glass)
                }
            }
            .frame(height: 200)
            Picker("Page", selection: $page) {
                Text("Inside").tag(Page.inside)
                Text("Size and Place").tag(Page.fit)
                Text("Look").tag(Page.look)
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal)
        .padding(.bottom, 10)
        .background(.bar)
    }

    // MARK: Saving

    private func finish() {
        guard let item = draft?.item else { return }
        // What was in its way before is there on purpose.
        let before = session.items([item.id])
        let accepted = Set(Kitchen.inTheWay(of: before, among: others).map(\.id))
        let blocking = Kitchen.inTheWay(of: [item], among: others).filter { !accepted.contains($0.id) }
        if blocking.isEmpty { save(removing: []) } else { inTheWay = blocking }
    }

    private func save(removing items: [PlacedItem]) {
        guard let item = draft?.item else { return }
        session.apply(.changeItems([item], removed: items.map(\.id)))
        onDone(item)
        dismiss()
    }
}
