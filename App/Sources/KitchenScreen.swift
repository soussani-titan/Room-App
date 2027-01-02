import SDCatalog
import SDCore
import SDDesign
import SDPlan2D
import SDRender
import SDUIKit
import SwiftUI

/// Planning a fitted kitchen: the app fills the walls, and every cabinet can be changed.
struct KitchenScreen: View {
    let session: ProjectSession
    let floor: Floor
    /// Where a new kitchen goes at first.
    @State var room: Room.ID
    /// The one to change. Nil plans a new one.
    let kitchen: Kitchen?
    /// Called with what was added to the home.
    let onDone: ([PlacedItem]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var planning = KitchenPlanning()
    @State private var page = Page.cabinets
    @State private var asksToDiscard = false
    /// Furniture that stands where cabinets go. Not nil while asking what to do with it.
    @State private var inTheWay: [PlacedItem]?

    private enum Page { case cabinets, layout, look }

    var body: some View {
        NavigationStack {
            Group {
                if let draft = planning.draft {
                    List {
                        notes(draft)
                        switch page {
                        case .cabinets: KitchenCabinets(planning: planning, draft: draft)
                        case .layout:
                            KitchenLayout(
                                planning: planning, draft: draft, rooms: kitchen == nil ? floor.rooms : [],
                                room: $room)
                        case .look: KitchenLook(planning: planning, style: draft.kitchen.style)
                        }
                    }
                    .listSectionSpacing(.compact)
                    .id(page)  // Every page starts at its top.
                    .safeAreaInset(edge: .top, spacing: 0) { header(draft) }
                } else {
                    ProgressView("Planning the Kitchen")
                }
            }
            .navigationTitle("Kitchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .task(id: room) {
            guard let room = floor.rooms.first(where: { $0.id == room }) else { return }
            await planning.start(floor, room, changing: kitchen)
        }
        .interactiveDismissDisabled(planning.draft?.canUndo == true)
        .asksAboutFurniture(inTheWay: $inTheWay, save: save)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if planning.draft?.canUndo == true { asksToDiscard = true } else { dismiss() }
            }
            .confirmationDialog("Discard your changes?", isPresented: $asksToDiscard) {
                Button("Discard Changes", role: .destructive) { dismiss() }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Undo", systemImage: "arrow.uturn.backward") {
                planning.perform { draft, _ in draft.undo() }
            }
            .disabled(planning.draft?.canUndo != true)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(kitchen == nil ? "Add" : "Update", action: finish)
                .disabled(planning.isWorking || planning.draft?.isEmpty != false)
        }
    }

    // MARK: Preview

    private func header(_ draft: KitchenDraft) -> some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                if let view = draft.kitchen.view(in: draft.floor) {
                    DesignPicture(
                        planning.pieces, angle: view.angle, turn: view.isFromLeft ? -0.5 : 0.5, lift: 0.42,
                        title: "Picture of the kitchen")
                } else {
                    ContentUnavailableView("No Space for a Kitchen", systemImage: "cooktop")
                }
                Button("Another Layout", systemImage: "shuffle") {
                    planning.perform { draft, selection in
                        draft.showAnother()
                        selection = nil
                    }
                }
                .buttonStyle(.glass)
                .disabled(planning.isWorking || draft.isEmpty)
            }
            .frame(height: 210)
            Picker("Page", selection: $page) {
                Text("Cabinets").tag(Page.cabinets)
                Text("Layout").tag(Page.layout)
                Text("Look").tag(Page.look)
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal)
        .padding(.bottom, 10)
        .background(.bar)
    }

    @ViewBuilder private func notes(_ draft: KitchenDraft) -> some View {
        let missing = draft.state.missing
        if draft.isOutdated || !missing.isEmpty || draft.isEmpty {
            Section {
                if draft.isOutdated, !draft.canUndo {
                    Label(
                        "The room has changed, so the kitchen was planned again.", systemImage: "info.circle")
                }
                if draft.isEmpty {
                    Label(
                        "No cabinets fit here. Choose other walls, or make the cabinets less deep.",
                        systemImage: "exclamationmark.triangle")
                } else if !missing.isEmpty {
                    Label(
                        "No space for: \(missing.map(\.name).formatted(.list(type: .and))).",
                        systemImage: "exclamationmark.triangle")
                }
            }
            .font(.footnote)
        }
    }

    // MARK: Saving

    private func finish() {
        let others = session.project.items.filter { $0.floor == floor.id }
        let blocking = Kitchen.inTheWay(of: planning.pieces, among: others)
        if blocking.isEmpty { save(removing: []) } else { inTheWay = blocking }
    }

    private func save(removing items: [PlacedItem]) {
        guard let kitchen = planning.draft?.kitchen else { return }
        let pieces = planning.pieces
        session.apply([
            .changeItems([], removed: items.map(\.id)), .setKitchen(kitchen.id, kitchen, pieces),
        ])
        onDone(pieces)
        dismiss()
    }
}
