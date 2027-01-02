import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// What a door, a window or a passage looks like.
struct OpeningScreen: View {
    let session: ProjectSession
    let floor: Floor
    let opening: Opening
    @Environment(\.dismiss) private var dismiss
    @State private var style: Opening.Style
    @State private var andOthers = false
    /// Shown again when a frame or a sill board that was taken away comes back.
    @State private var casing: Finish
    @State private var sill: Finish

    init(session: ProjectSession, floor: Floor, opening: Opening) {
        self.session = session
        self.floor = floor
        self.opening = opening
        let style = opening.shownStyle
        _style = State(initialValue: style)
        _casing = State(initialValue: style.casing ?? Finish(.lacquer, 0xF4F2EE))
        _sill = State(initialValue: style.sill ?? Finish(.stone, 0xECEAE5))
    }

    private var styled: Opening {
        var opening = opening
        opening.style = style
        return opening
    }

    var body: some View {
        NavigationStack {
            Form {
                switch opening.kind {
                case .door: door
                case .window: window
                case .passage: EmptyView()
                }
                if opening.kind != .window { frame }
                if opening.kind != .passage {
                    Section("Handles") { swatches(FinishChoice.metals, \.handles) }
                }
                others
                if style != opening.standardStyle {
                    Button("Original Look") { style = opening.standardStyle }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                OpeningPicture(styled, hingeOnLeft: hingeOnLeft)
                    .frame(height: 230)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(.bar)
                    .accessibilityElement()
                    .accessibilityLabel(Text(opening.kind.title))
                    .accessibilityIdentifier("opening-picture")
            }
            .navigationTitle("Style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: save) }
            }
        }
        .interactiveDismissDisabled(style != opening.shownStyle)
    }

    /// Seen from the room it opens to.
    private var hingeOnLeft: Bool {
        guard opening.kind == .door, let wall = floor.wall(containing: opening.id) else { return true }
        var other = opening
        other.style = style
        let swing = floor.swing(of: other, in: wall)
        return swing.hingeAtStart == (swing.opensTo == .positive)
    }

    private func save() {
        session.edit(floor.id, orSay: "") {
            $0.setStyle(style, of: opening.id, andOthers: andOthers)
            return true
        }
        dismiss()
    }

    // MARK: Doors

    @ViewBuilder private var door: some View {
        Section("Door") {
            ScrollView(.horizontal) {
                HStack(spacing: 4) { ForEach(Opening.Style.Leaf.allCases, id: \.self, content: leaf) }
            }
            .scrollIndicators(.hidden)
            Picker("Opens", selection: $style.motion) {
                ForEach(Opening.Style.Motion.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
        Section("Color") { swatches(FinishChoice.fronts, \.color) }
    }

    private func leaf(_ leaf: Opening.Style.Leaf) -> some View {
        var sample = opening
        sample.style = opening.standardStyle
        sample.style?.leaf = leaf
        let isChosen = style.leaf == leaf
        return Button {
            style.leaf = leaf
        } label: {
            VStack(spacing: 4) {
                OpeningPicture(sample, side: 220).frame(width: 64, height: 104)
                Text(leaf.title).font(.caption2).lineLimit(1)
            }
            .padding(6)
            .background(isChosen ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: shape)
            .overlay { if isChosen { shape.strokeBorder(.tint, lineWidth: 2) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(leaf.title))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var shape: RoundedRectangle { .init(cornerRadius: 12) }

    // MARK: Windows

    @ViewBuilder private var window: some View {
        Section("Window") {
            Stepper("Parts: \(style.sashes)", value: $style.sashes, in: 1...6)
            Picker("Glazing Bars", selection: $style.bars) {
                ForEach(Opening.Style.Bars.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
        Section("Color") { swatches(FinishChoice.fronts, \.color) }
        Section {
            Toggle("Sill Board Inside", isOn: shows(\.sill, $sill))
            if style.sill != nil { swatches(FinishChoice.tops, $sill, \.sill) }
        }
    }

    // MARK: Parts

    private var frame: some View {
        Section {
            Toggle("Frame", isOn: shows(\.casing, $casing))
            if style.casing != nil { swatches(FinishChoice.fronts, $casing, \.casing) }
        }
    }

    @ViewBuilder private var others: some View {
        let count = floor.openings(like: opening.id).count - 1
        if count > 0 {
            Section {
                Toggle(isOn: $andOthers) { Text(othersTitle) }
            } footer: {
                switch opening.kind {
                case .door: Text("Changes \(count) more. Each keeps the way it opens.")
                case .window: Text("Changes \(count) more. Each keeps its number of parts.")
                case .passage: Text("Changes \(count) more.")
                }
            }
        }
    }

    private var othersTitle: LocalizedStringResource {
        switch opening.kind {
        case .door:
            let wall = floor.wall(containing: opening.id).map { floor.roomsBeside($0.id) }
            let isInside = wall?.positive != nil && wall?.negative != nil
            return isInside ? "Use for All Inside Doors" : "Use for All Outside Doors"
        case .window: return "Use for All Windows"
        case .passage: return "Use for All Passages"
        }
    }

    private func swatches(
        _ choices: [FinishChoice], _ path: WritableKeyPath<Opening.Style, Finish> & Sendable
    ) -> some View {
        FinishSwatches(choices: choices, now: style[keyPath: path]) { finish, _ in
            style[keyPath: path] = finish
        }
    }

    private func swatches(
        _ choices: [FinishChoice], _ kept: Binding<Finish>,
        _ path: WritableKeyPath<Opening.Style, Finish?> & Sendable
    ) -> some View {
        FinishSwatches(choices: choices, now: kept.wrappedValue) { finish, _ in
            kept.wrappedValue = finish
            style[keyPath: path] = finish
        }
    }

    private func shows(
        _ path: WritableKeyPath<Opening.Style, Finish?> & Sendable, _ kept: Binding<Finish>
    ) -> Binding<Bool> {
        Binding {
            style[keyPath: path] != nil
        } set: { isOn in
            style[keyPath: path] = isOn ? kept.wrappedValue : nil
        }
    }
}

extension Opening.Style.Leaf {
    var title: LocalizedStringResource {
        switch self {
        case .flat: "Flat"
        case .grooved: "Grooved"
        case .panels: "Panels"
        case .glassAbove: "Half Glass"
        case .glass: "Glass"
        case .grid: "Glass With Bars"
        }
    }
}

extension Opening.Style.Motion {
    var title: LocalizedStringResource {
        switch self {
        case .hinged: "On Hinges"
        case .double: "Two Leaves"
        case .sliding: "Sliding"
        }
    }
}

extension Opening.Style.Bars {
    var title: LocalizedStringResource {
        switch self {
        case .none: "None"
        case .cross: "Cross"
        case .grid: "Grid"
        }
    }
}

/// Curtains and blinds to hang at a window, in its size.
struct WindowDressing: View {
    let session: ProjectSession
    let floor: Floor
    let window: Opening.ID

    var body: some View {
        let spots = ItemSpots(floor, session.project.items)
        let hanging = spots.dressings(at: window)
        Menu {
            ForEach(Catalog.items.filter(\.hangsAtWindows)) { item in
                Toggle(item.name, isOn: hangs(item, among: hanging, spots))
            }
        } label: {
            HStack {
                Text("Curtains and Blinds").foregroundStyle(.primary)
                Spacer()
                Text(
                    hanging.isEmpty ? String(localized: "None") : hanging.map(\.name).joined(separator: ", ")
                )
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .padding(.vertical, 7)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func hangs(
        _ item: CatalogItem, among hanging: [PlacedItem], _ spots: ItemSpots
    ) -> Binding<Bool> {
        let own = hanging.filter { $0.catalogID == item.id }
        return Binding {
            !own.isEmpty
        } set: { isOn in
            guard isOn else {
                session.delete(own)
                return
            }
            guard let new = spots.dressing(item, for: window) else { return }
            // One pair of curtains, but there can be a blind behind it.
            let old = hanging.filter { $0.catalogItem?.shape == item.shape }
            session.apply(.changeItems([new], removed: old.map(\.id)))
        }
    }
}
