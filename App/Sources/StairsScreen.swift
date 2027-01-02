import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// Stairs to the floor above: their shape, their steps and where they are.
struct StairsScreen: View {
    let session: ProjectSession
    let floor: Floor
    /// What is being changed. Nil for new stairs.
    let old: PlacedItem?
    @State var room: Room.ID
    /// Called with what is in the home now.
    let onDone: (PlacedItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var item: PlacedItem?
    @State private var fits = true
    @State private var isSearching = false
    /// The user has chosen something, so the best stairs aren't looked for any more.
    @State private var wanted: Wish?
    @State private var view = Preview.model

    private enum Preview { case model, plan }

    private struct Wish: Equatable {
        var stairs: Stairs
        /// Stays where it is instead of going where it fits best.
        var keepsPlace: Bool
    }
    private struct Request: Equatable {
        let room: Room.ID
        let wish: Wish?
    }

    private var stairs: Stairs? { wanted?.stairs ?? item?.stairs }
    private var planner: StairPlanner? {
        StairPlanner(session.project.building, session.project.items, in: room, replacing: old?.id)
    }

    var body: some View {
        NavigationStack {
            List {
                if let stairs {
                    if old == nil, floor.rooms.count > 1 {
                        Section {
                            Picker("Room", selection: $room) {
                                ForEach(floor.rooms) { Text($0.name).tag($0.id) }
                            }
                        }
                    }
                    place
                    shape(stairs)
                    steps(stairs)
                } else if !isSearching {
                    ContentUnavailableView(
                        "No Floor Above", systemImage: "stairs",
                        description: Text(
                            "Stairs need a floor to lead to. Add or scan the floor above first."))
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .navigationTitle("Stairs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(old == nil ? "Add" : "Update", action: save).disabled(item == nil || isSearching)
                }
            }
        }
        .task(id: Request(room: room, wish: wanted)) { await update() }
    }

    // MARK: Preview

    private var header: some View {
        VStack(spacing: 10) {
            Group {
                if let item {
                    switch view {
                    case .model:
                        DesignPicture(
                            [item], angle: item.angle, turn: turn(item), lift: 0.4,
                            title: "Picture of the stairs")
                    case .plan:
                        FurnishedPlan(
                            floor, session.project.items.filter { $0.id != item.id } + [item], room: room
                        )
                        .accessibilityIdentifier("stairs-plan")
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: 220)
            .opacity(isSearching ? 0.5 : 1)
            Picker("View", selection: $view) {
                Text("3D").tag(Preview.model)
                Text("Plan").tag(Preview.plan)
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal)
        .padding(.bottom, 10)
        .background(.bar)
    }

    /// Stands where the steps are seen and not the tall side.
    private func turn(_ item: PlacedItem) -> Double {
        let isOnLeft = item.isMirrored != (item.stairs?.form == .half)
        return isOnLeft ? -0.6 : 0.6
    }

    // MARK: Choices

    private func shape(_ stairs: Stairs) -> some View {
        Section {
            Picker("Shape", selection: binding(\.form, stairs)) {
                Text("Straight").tag(Stairs.Form.straight)
                Text("L-Shaped").tag(Stairs.Form.quarter)
                Text("U-Shaped").tag(Stairs.Form.half)
            }
            .pickerStyle(.segmented)
            Stepper(value: binding(\.width, stairs), in: Stairs.widths, step: 0.05) {
                LabeledContent("Width", value: units.smallLength(stairs.width))
            }
            Toggle("Open Steps", isOn: binding(\.isOpen, stairs))
            Picker("Railing", selection: binding(\.railing, stairs)) {
                Text("None").tag(Stairs.Railing.none)
                Text("One Side").tag(Stairs.Railing.oneSide)
                Text("Both Sides").tag(Stairs.Railing.bothSides)
            }
        }
    }

    private func steps(_ stairs: Stairs) -> some View {
        Section {
            Stepper(value: risers(stairs), in: Stairs.possibleRisers(stairs.rise)) {
                LabeledContent("Steps", value: "\(stairs.risers) × \(units.smallLength(stairs.step))")
            }
            Stepper(value: binding(\.tread, stairs), in: Stairs.treads, step: 0.01) {
                LabeledContent("Step Depth", value: units.smallLength(stairs.tread))
            }
            if stairs.form != .straight, stairs.risers > 4 {
                Stepper(value: binding(\.lower, stairs), in: 1...stairs.risers - 3) {
                    LabeledContent("Steps Below the Landing", value: "\(stairs.lower)")
                }
            }
            ForEach(stairs.concerns, id: \.self) { concern in
                Label(concern.text(units), systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        } footer: {
            Text(
                "\(units.length(stairs.rise)) from floor to floor. The floor above is opened where people need space for their heads. A builder has to check the structure."
            )
        }
    }

    private var place: some View {
        Section {
            if fits {
                Label("They fit here, on both floors.", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            } else {
                Label(
                    wanted?.keepsPlace == true
                        ? "They don't fit where they are now."
                        : "No place in this room works on both floors.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
                Text(
                    "Try another shape or fewer steps, or add them and move them yourself. Space Check says what is in the way."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            if old != nil, let stairs {
                Button("Find the Best Place", systemImage: "wand.and.sparkles") {
                    wanted = Wish(stairs: stairs, keepsPlace: false)
                }
                .disabled(isSearching)
            }
        }
    }

    private func binding<Value>(_ path: WritableKeyPath<Stairs, Value>, _ stairs: Stairs) -> Binding<Value> {
        Binding {
            stairs[keyPath: path]
        } set: { value in
            var stairs = self.stairs ?? stairs
            stairs[keyPath: path] = value
            wanted = Wish(stairs: stairs, keepsPlace: old != nil)
        }
    }

    /// Steps of another height want another depth.
    private func risers(_ stairs: Stairs) -> Binding<Int> {
        Binding {
            stairs.risers
        } set: { count in
            let now = self.stairs ?? stairs
            wanted = Wish(
                stairs: Stairs(
                    now.form, width: now.width, rise: now.rise, risers: count, isOpen: now.isOpen,
                    railing: now.railing), keepsPlace: old != nil)
        }
    }

    // MARK: Places

    private func update() async {
        isSearching = true
        defer { isSearching = false }
        // Steppers can be tapped quickly.
        if item != nil { try? await Task.sleep(for: .milliseconds(150)) }
        guard !Task.isCancelled, let planner else {
            if !Task.isCancelled { item = nil }
            return
        }
        let (wish, old) = (wanted, old)
        let found = await Task.detached(priority: .userInitiated) { () -> (item: PlacedItem, fits: Bool) in
            func measured(_ stairs: Stairs) -> Stairs {
                var stairs = stairs
                stairs.rise = planner.rise
                return stairs
            }
            if let old, let now = wish?.stairs ?? old.stairs, wish?.keepsPlace != false {
                let changed = planner.change(old, to: measured(now))
                return (changed, planner.fits(changed))
            }
            guard let wish else {
                if let best = planner.best() { return (best, true) }
                return (planner.anywhere(Stairs(rise: planner.rise)), false)
            }
            let stairs = measured(wish.stairs)
            if let place = planner.place(for: stairs) { return (place, true) }
            return (planner.anywhere(stairs), false)
        }.value
        guard !Task.isCancelled else { return }
        item =
            old.map { old in
                // The same thing with another shape keeps its colours.
                var changed = old
                (changed.position, changed.angle, changed.size) = (
                    found.item.position, found.item.angle, found.item.size
                )
                (changed.isMirrored, changed.joinery) = (found.item.isMirrored, found.item.joinery)
                return changed
            } ?? found.item
        fits = found.fits
    }

    private func save() {
        guard let item else { return }
        session.change([item])
        onDone(item)
        dismiss()
    }
}
