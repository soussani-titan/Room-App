import SDCore
import SDDesign
import SDPlan2D
import SDRender
import SDUIKit
import SwiftUI

/// The rows from the front. Tapping a cabinet shows what can be done with it.
struct KitchenCabinets: View {
    let planning: KitchenPlanning
    let draft: KitchenDraft
    @Environment(\.units) private var units

    var body: some View {
        ForEach(draft.kitchen.runs.indices, id: \.self) { index in
            let run = draft.kitchen.runs[index]
            Section {
                KitchenRow(run, draft.kitchen.style, selection: selection(in: index))
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                if planning.selection?.run == index, let choices = planning.choices {
                    details(choices)
                }
            } header: {
                title(of: run)
            } footer: {
                if index == draft.kitchen.runs.count - 1, planning.selection == nil {
                    Text("Tap a cabinet to change it.")
                }
            }
        }
    }

    private func title(of run: Kitchen.Run) -> Text {
        switch run.place {
        case .wall(let edge): Text("Wall, \(Text(draft.title(of: edge)))")
        case .free: Text(draft.kitchen.wishes.extra == .island ? "Island" : "Peninsula")
        }
    }

    private func selection(in run: Int) -> Binding<KitchenRow.Position?> {
        Binding {
            planning.selection?.run == run ? planning.selection?.position : nil
        } set: {
            planning.selection = $0.map { .init(run: run, position: $0) }
        }
    }

    @ViewBuilder private func details(_ choices: KitchenDraft.Choices) -> some View {
        let unit = choices.unit
        if choices.kinds.count > 1 {
            Picker(
                "Type",
                selection: Binding(
                    get: { unit.kind },
                    set: { kind in
                        planning.perform { draft, selection in
                            if let selection { draft.set(kind, at: selection) }
                        }
                    })
            ) {
                ForEach(choices.kinds, id: \.self) { Text($0.title).tag($0) }
            }
        } else {
            LabeledContent("Type") { Text(unit.kind.title) }
        }
        if choices.widths.count > 1 {
            Picker(
                "Width",
                selection: Binding(
                    get: { unit.width },
                    set: { width in
                        planning.perform { draft, selection in
                            selection = selection.map { draft.resize($0, to: width) }
                        }
                    })
            ) {
                ForEach(choices.widths, id: \.self) { Text(units.smallLength($0)).tag($0) }
            }
        } else {
            LabeledContent("Width", value: units.smallLength(unit.width))
        }
        if choices.canMoveLeft || choices.canMoveRight || choices.canSplit {
            HStack {
                Button("Move Left", systemImage: "arrow.left") { move(-1) }.disabled(!choices.canMoveLeft)
                Button("Move Right", systemImage: "arrow.right") { move(1) }.disabled(!choices.canMoveRight)
                Spacer()
                Button("Split in Two", systemImage: "rectangle.split.2x1") {
                    planning.perform { draft, selection in
                        if let selection { draft.split(selection) }
                    }
                }
                .labelStyle(.titleAndIcon)
                .disabled(!choices.canSplit)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
        }
    }

    private func move(_ step: Int) {
        planning.perform { draft, selection in selection = selection.map { draft.move($0, by: step) } }
    }
}

/// Where the cabinets stand and what is in them. A change here plans the rows again.
struct KitchenLayout: View {
    let planning: KitchenPlanning
    let draft: KitchenDraft
    /// To choose from. Empty for a kitchen that is there already.
    let rooms: [Room]
    @Binding var room: Room.ID

    private var wishes: Kitchen.Wishes { draft.kitchen.wishes }

    var body: some View {
        Section {
            if rooms.count > 1 {
                Picker("Room", selection: $room) { ForEach(rooms) { Text($0.name).tag($0.id) } }
            }
            if let plan = draft.floor.keeping([draft.room.id]) {
                KitchenWalls(plan, items: planning.pieces, walls: walls) { wall in
                    planning.perform { draft, selection in
                        draft.toggle(wall)
                        selection = nil
                    }
                }
                .frame(height: 260)
            }
            if draft.state.walls != nil {
                Button("Choose the Best Walls for Me", systemImage: "wand.and.sparkles") {
                    planning.perform { draft, selection in
                        draft.choose(nil)
                        selection = nil
                    }
                }
            }
            Picker("Free-Standing Row", selection: wish(\.extra)) {
                ForEach(Kitchen.Wishes.Extra.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } header: {
            Text("Walls")
        } footer: {
            if draft.state.isEdited { Text("Changes on this page undo changes to single cabinets.") }
        }
        Section("Appliances") {
            Picker("Fridge", selection: wish(\.fridge)) { appliances }
            Picker("Dishwasher", selection: wish(\.dishwasher)) { appliances }
            Picker("Oven", selection: wish(\.oven)) {
                ForEach(Kitchen.Wishes.Oven.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Toggle("Washing Machine", isOn: wish(\.hasWasher))
            Toggle("Extractor Hood", isOn: wish(\.hasHood))
        }
        Section("Storage") {
            Toggle("Wall Cabinets", isOn: wish(\.hasWallUnits))
            Toggle("Tall Cabinet", isOn: wish(\.hasPantry))
        }
    }

    private var walls: [KitchenWalls.Wall] {
        let used = draft.usedWalls
        return planning.possibleWalls.compactMap { edge in
            draft.middle(of: edge).map {
                .init(edge: edge, middle: $0, isUsed: used.contains(edge), title: draft.title(of: edge))
            }
        }
    }

    private var appliances: some View {
        ForEach(Kitchen.Wishes.Appliance.allCases, id: \.self) { Text($0.title).tag($0) }
    }

    private func wish<Value: Sendable>(_ path: WritableKeyPath<Kitchen.Wishes, Value> & Sendable)
        -> Binding<Value>
    {
        Binding {
            wishes[keyPath: path]
        } set: { value in
            planning.perform { draft, selection in
                draft.change { $0.wishes[keyPath: path] = value }
                selection = nil
            }
        }
    }
}

extension KitchenDraft {
    fileprivate func title(of wall: Room.Edge) -> LocalizedStringKey {
        guard let side = floor.sides(of: room).first(where: { $0.edges.contains(wall) }) else {
            return "Wall"
        }
        return Floor.position(of: side).title
    }
}
