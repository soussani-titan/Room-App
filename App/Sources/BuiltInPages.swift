import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// The compartments from the front. Tapping one shows what can be done with it.
struct BuiltInInside: View {
    @Binding var draft: BuiltInDraft
    @Binding var selection: Cabinet.Cell?
    @Environment(\.units) private var units
    @State private var request: LengthRequest?

    var body: some View {
        let editor = draft.editor
        Group {
            Section {
                CabinetFront(editor.cabinet, size: editor.size, selection: $selection)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                if let cell = selection, let row = editor.row(at: cell) {
                    compartment(cell, row, editor)
                }
            } footer: {
                if selection == nil { Text("Tap a compartment to change it.") }
            }
            if let cell = selection, editor.contains(cell) {
                Section("Column \(cell.column + 1)") { column(cell.column, editor) }
            }
            Section {
                Stepper(
                    "Columns: \(editor.cabinet.columns.count)",
                    value: Binding(
                        get: { draft.cabinet.columns.count },
                        set: { count in draft.edit { $0.setColumns(count) } }),
                    in: 1...editor.mostColumns)
                Picker("Doors", selection: doors) {
                    Text("None").tag(Cabinet.Doors?.none)
                    ForEach(Cabinet.Doors.allCases, id: \.self) {
                        Text($0.title).tag(Cabinet.Doors?.some($0))
                    }
                }
            } footer: {
                if editor.cabinet.columns.contains(where: { $0.width > CabinetEditor.widest }) {
                    Text("Shelves wider than \(units.smallLength(CabinetEditor.widest)) bend under load.")
                }
            }
        }
        .sheet(item: $request) { LengthSheet(request: $0) }
    }

    private var doors: Binding<Cabinet.Doors?> {
        Binding {
            draft.cabinet.doors
        } set: { doors in
            draft.edit { $0.setDoors(doors) }
        }
    }

    @ViewBuilder private func compartment(
        _ cell: Cabinet.Cell, _ row: Cabinet.Row, _ editor: CabinetEditor
    ) -> some View {
        Picker(
            "Compartment",
            selection: Binding(
                get: { row.fill }, set: { fill in draft.edit { $0.setFill(fill, at: cell) } })
        ) {
            ForEach(editor.fills(for: cell), id: \.self) { Text($0.title).tag($0) }
        }
        if editor.canRemove(cell) {
            length("Height", row.height, editor.heights(of: cell)) { height in
                draft.edit { $0.setHeight(height, of: cell) }
            }
        } else {
            LabeledContent("Height", value: units.smallLength(row.height))
        }
        HStack {
            Button("Add a Board", systemImage: "rectangle.split.1x2") { draft.edit { $0.divide(cell) } }
                .disabled(!editor.canDivide(cell))
            Spacer()
            Button("Remove", systemImage: "minus.circle", role: .destructive) {
                selection = nil
                draft.edit { $0.remove(cell) }
            }
            .disabled(!editor.canRemove(cell))
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder private func column(_ column: Int, _ editor: CabinetEditor) -> some View {
        let width = editor.cabinet.columns[column].width
        if editor.cabinet.columns.count > 1 {
            length("Width", width, editor.widths(of: column)) { width in
                draft.edit { $0.setWidth(width, of: column) }
            }
        } else {
            LabeledContent("Width", value: units.smallLength(width))
        }
        Menu("Arrange for", systemImage: "square.split.1x2") {
            ForEach(BuiltIn.Inside.allCases, id: \.self) { inside in
                Button {
                    selection = nil
                    draft.edit { $0.setRows(inside.rows($0.innerHeight), of: column) }
                } label: {
                    Text(inside.title)
                }
            }
        }
    }

    private func length(
        _ title: LocalizedStringKey, _ value: Double, _ range: ClosedRange<Double>,
        save: @escaping (Double) -> Void
    ) -> some View {
        LengthRow(title: title, value: value, range: range, request: $request, save: save)
    }
}

/// A length to tap and change.
private struct LengthRow: View {
    let title: LocalizedStringKey
    let value: Double
    let range: ClosedRange<Double>
    @Binding var request: LengthRequest?
    let save: (Double) -> Void
    @Environment(\.units) private var units

    var body: some View {
        Button {
            request = .init(
                title: title,
                message:
                    "From \(units.smallLength(range.lowerBound)) to \(units.smallLength(range.upperBound)).",
                current: value, scale: .small, save: save)
        } label: {
            LabeledContent(title, value: units.smallLength(value))
        }
        .tint(.primary)
    }
}

/// Where it stands, and how big it is.
struct BuiltInFit: View {
    @Binding var draft: BuiltInDraft
    let others: [PlacedItem]
    @Environment(\.units) private var units
    @State private var request: LengthRequest?

    var body: some View {
        let (spaces, now, limits, editor) = (draft.spaces, draft.space, draft.limits, draft.editor)
        Group {
            Section {
                if let plan = draft.floor.keeping([draft.room.id]) {
                    WallSpots(
                        plan,
                        items: others.filter { draft.room.id == draft.floor.room(at: $0.position)?.id } + [
                            draft.item
                        ],
                        spots: spaces.map { spot($0, isUsed: $0 == now) }
                    ) { spot in
                        if let space = spaces.first(where: { self.spot($0, isUsed: false).id == spot.id }) {
                            draft.move(to: space)
                        }
                    }
                    .frame(height: 260)
                }
                if let now {
                    Button("Fill This Wall From End to End", systemImage: "arrow.left.and.right") {
                        draft.move(to: now, fills: true)
                    }
                    .disabled(draft.fillsSpace)
                }
                Button("Build Up to the Ceiling", systemImage: "arrow.up.to.line") {
                    draft.setHeight(limits.height.upperBound)
                }
                .disabled(editor.size.y > limits.height.upperBound - 0.001)
            } header: {
                Text("Place")
            } footer: {
                if now?.isAlcove == true {
                    Text(
                        "It stands between two walls. \(units.smallLength(BuiltInDraft.tolerance)) stay free on each side, because walls are never quite straight."
                    )
                }
            }
            Section {
                row("Width", editor.size.x, limits.width) { draft.setWidth($0) }
                row("Height", editor.size.y, limits.height) { draft.setHeight($0) }
                row("Depth", editor.size.z, limits.depth) { draft.setDepth($0) }
            } header: {
                Text("Size")
            } footer: {
                Text(
                    "Measure the wall at the bottom, in the middle and at the top before you order anything.")
            }
        }
        .sheet(item: $request) { LengthSheet(request: $0) }
    }

    private func spot(_ space: BuiltInDraft.Space, isUsed: Bool) -> WallSpots.Spot {
        .init(
            space.wall, middle: space.middle, isUsed: isUsed,
            title: draft.floor.title(of: space.wall, in: draft.room))
    }

    private func row(
        _ title: LocalizedStringKey, _ value: Double, _ range: ClosedRange<Double>,
        save: @escaping (Double) -> Void
    ) -> some View {
        LengthRow(title: title, value: value, range: range, request: $request, save: save)
    }
}

/// Colours, feet and handles.
struct BuiltInLook: View {
    @Binding var draft: BuiltInDraft

    var body: some View {
        let cabinet = draft.cabinet
        Section {
            Picker("Stands on", selection: part(\.base)) {
                ForEach([Cabinet.Base.plinth, .legs, .castors, .none], id: \.self) { Text($0.title).tag($0) }
            }
            if draft.slots.contains(.front), cabinet.doors != .sliding {
                Picker("Handles", selection: part(\.handle)) {
                    ForEach([Cabinet.Handle.bar, .knob, .none], id: \.self) { Text($0.title).tag($0) }
                }
            }
            Toggle("Separate Top", isOn: part(\.hasTop))
            Toggle("Back Panel", isOn: part(\.hasBack))
        }
        ForEach(draft.slots.filter(\.isPaintable), id: \.self) { slot in
            Section {
                FinishSwatches(choices: choices(for: slot), now: draft.item.finish(slot)) { finish, isMixed in
                    draft.paint(slot, finish, about: isMixed ? slot.rawValue : nil)
                }
            } header: {
                Text(slot.title)
            }
        }
    }

    private func choices(for slot: Slot) -> [FinishChoice] {
        switch slot {
        case .handles, .metal: FinishChoice.metals
        case .legs: FinishChoice.metals + FinishChoice.fronts
        case .top: FinishChoice.tops
        default: FinishChoice.fronts
        }
    }

    private func part<Value>(_ path: WritableKeyPath<Cabinet, Value>) -> Binding<Value> {
        Binding {
            draft.cabinet[keyPath: path]
        } set: { value in
            draft.edit { $0.change { $0[keyPath: path] = value } }
        }
    }
}
