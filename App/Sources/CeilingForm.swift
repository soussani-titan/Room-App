import SDCore
import SDDesign
import SwiftUI

/// The lowered part of a ceiling: its form, sizes, walls and light.
struct CeilingForm: View {
    let lowered: LoweredCeiling?
    let floor: Floor
    let room: Room
    /// Chooses what the covering is for.
    @Binding var below: Bool
    let change: (LoweredCeiling?) -> Void
    @State private var request: LengthRequest?
    @Environment(\.units) private var units

    var body: some View {
        Section {
            Picker("Lowered Part", selection: form) {
                Text("None").tag(LoweredCeiling.Form?.none)
                Text("Along the Walls").tag(LoweredCeiling.Form?.some(.border))
                Text("In the Middle").tag(LoweredCeiling.Form?.some(.panel))
            }
            .sheet(item: $request) { LengthSheet(request: $0) }
            if let lowered {
                LengthRow(
                    title: "Lowered By", value: lowered.drop, range: drops, request: $request,
                    save: { value in update { $0.drop = value } })
                LengthRow(
                    title: lowered.form == .border ? "Width" : "Distance to the Walls", value: lowered.width,
                    range: LoweredCeiling.widths, request: $request,
                    save: { value in update { $0.width = value } })
                Picker("LED Strip", selection: strip) {
                    Text("None").tag(LoweredCeiling.Strip?.none)
                    Text("Warm White").tag(LoweredCeiling.Strip?.some(.warm))
                    Text("Neutral White").tag(LoweredCeiling.Strip?.some(.neutral))
                }
            }
        } footer: {
            if let shape { Text(note(shape)) }
        }
        if let lowered {
            if lowered.form == .border {
                Section("Walls") {
                    ForEach(sides, id: \.edges) { side in
                        Toggle(isOn: follows(side)) {
                            LabeledContent(
                                Floor.position(of: side).title, value: units.length(side.length))
                        }
                    }
                }
            }
            Picker("Part", selection: $below) {
                Text("Lowered Part").tag(true)
                Text("Rest").tag(false)
            }
            .pickerStyle(.segmented)
        }
    }

    private var sides: [RoomSide] { floor.sides(of: room, .finished) }
    private var shape: LoweredShape? { lowered.flatMap { floor.shape(of: $0, in: room) } }

    /// Nobody can stand below less than two metres.
    private var drops: ClosedRange<Double> {
        let (least, most) = (LoweredCeiling.drops.lowerBound, LoweredCeiling.drops.upperBound)
        return least...min(most, max(room.finishedHeight - 2, least + 0.05))
    }

    private func note(_ shape: LoweredShape) -> String {
        let height = String(localized: "\(units.length(shape.low)) are left below it.")
        guard let lowered, shape.width < lowered.width - 0.006 else { return height }
        return height + " "
            + String(localized: "There is only space for a width of \(units.smallLength(shape.width)).")
    }

    private func update(_ edit: (inout LoweredCeiling) -> Void) {
        guard var new = lowered else { return }
        edit(&new)
        change(new)
    }

    private var form: Binding<LoweredCeiling.Form?> {
        Binding {
            lowered?.form
        } set: { form in
            guard form != lowered?.form else { return }
            below = form != nil
            guard let form else { return change(nil) }
            if lowered == nil {
                // In a narrow room, a third stays for the part in between.
                let narrow = sides.map(\.length).min() ?? 3
                change(
                    LoweredCeiling(
                        form, drop: min(0.15, drops.upperBound),
                        width: min(0.5, (narrow / 3 * 20).rounded(.down) / 20)))
            } else {
                update { $0.form = form }
            }
        }
    }

    private var strip: Binding<LoweredCeiling.Strip?> {
        Binding {
            lowered?.strip
        } set: { strip in
            update { $0.strip = strip }
        }
    }

    private func follows(_ side: RoomSide) -> Binding<Bool> {
        Binding {
            lowered?.edges.map { edges in side.edges.contains { edges.contains($0) } } ?? true
        } set: { isOn in
            let others = sides.filter { $0 != side && follows($0).wrappedValue }
            let chosen = isOn ? others + [side] : others
            // One wall at least.
            guard !chosen.isEmpty else { return }
            update { $0.edges = chosen.count == sides.count ? nil : chosen.flatMap(\.edges) }
        }
    }
}
