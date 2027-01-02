import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

extension ShapeStyle where Self == Color {
    /// Behind text on the camera picture. Blurring live video is slow.
    static var overCamera: Color { Color(.systemBackground).opacity(0.9) }
}

/// Details of the selected furniture, and what can be done with it.
struct ItemCard: View {
    let session: ProjectSession
    @Binding var editor: ItemEditor
    /// Opens the editor for what is made of parts.
    let onEdit: (Parts) -> Void
    /// Looks with the camera whether it fits in the real room. Nil where that isn't possible.
    var onCheckFit: ((PlacedItem) -> Void)?
    var isOverCamera = false
    @Environment(\.units) private var units
    @State private var request: LengthRequest?
    @State private var painting: PlacedItem?
    @State private var replaced: PlacedItem?

    enum Parts: Identifiable {
        case kitchen(Kitchen)
        case cabinet(PlacedItem)
        case stairs(PlacedItem)
        var id: UUID {
            switch self {
            case .kitchen(let kitchen): kitchen.id
            case .cabinet(let item), .stairs(let item): item.id
            }
        }
    }

    private var items: [PlacedItem] { session.items(editor.selection) }

    /// The one that all of these belong to.
    private func kitchen(of items: [PlacedItem]) -> Kitchen? {
        guard let group = items.first?.group, items.allSatisfy({ $0.group == group }) else { return nil }
        return session.project.kitchens.first { kitchen in
            kitchen.id == group && floor(of: items[0])?.rooms.contains { $0.id == kitchen.room } == true
        }
    }

    var body: some View {
        let items = items
        VStack(alignment: .leading, spacing: 0) {
            if let item = items.first {
                header(items)
                if items.count == 1 {
                    if item.isConnection, item.connection != .floorHeating {
                        place(of: item)
                    } else {
                        details(item)
                    }
                }
                if let kitchen = kitchen(of: items) {
                    editButton("Edit Kitchen", .kitchen(kitchen))
                } else if items.count == 1, !item.isLocked, BuiltInDraft.canChange(item) {
                    editButton("Customize", .cabinet(item))
                } else if items.count == 1, !item.isLocked, item.stairs != nil {
                    editButton("Customize", .stairs(item))
                }
                buttons(items)
                if editor.selectsMore {
                    Text("Tap more furniture to select it too.").font(.footnote).foregroundStyle(.secondary)
                        .padding(.top, 8)
                }
            }
        }
        .padding(16)
        .background(
            isOverCamera ? AnyShapeStyle(Color.overCamera) : .init(.regularMaterial),
            in: .rect(cornerRadius: 26)
        )
        .padding(.horizontal, 12)
        .sheet(item: $request) { LengthSheet(request: $0) }
        .sheet(item: $painting) { ItemColors(session: session, id: $0.id) }
        .sheet(item: $replaced) { old in
            CatalogView(rooms: [], buttonTitle: "Change to This") { kind, _ in
                guard let item = session.items([old.id]).first, let floor = floor(of: item) else { return }
                session.change([ItemArranging.replace(item, with: kind, in: floor)])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("item-card")
    }

    private func editButton(_ title: LocalizedStringKey, _ parts: Parts) -> some View {
        Button {
            onEdit(parts)
        } label: {
            Label(title, systemImage: "slider.horizontal.3").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .padding(.top, 8)
    }

    private func floor(of item: PlacedItem) -> Floor? { session.floor(item.floor) }

    private func header(_ items: [PlacedItem]) -> some View {
        HStack(spacing: 10) {
            if items.count == 1, let entry = items[0].catalogItem {
                CatalogPicture(entry).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(items[0].name).font(.headline).lineLimit(1)
                    if !items[0].isConnection || items[0].connection == .floorHeating {
                        Text(units.size(items[0].size)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                Image(systemName: "square.on.square.dashed").foregroundStyle(.tint)
                Text("^[\(items.count) item](inflect: true)").font(.headline)
            }
            Spacer()
            Menu("More", systemImage: "ellipsis.circle") { actions(items) }
                .labelStyle(.iconOnly)
                .font(.title3)
            Button("Close", systemImage: "xmark.circle.fill") { editor.select([]) }
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 6)
    }

    // MARK: Details

    @ViewBuilder private func details(_ item: PlacedItem) -> some View {
        let isResizable = item.catalogItem?.isResizable == true
        HStack(spacing: 8) {
            size("Width", item, \.x, isResizable)
            size("Depth", item, \.z, isResizable)
            size("Height", item, \.y, isResizable)
        }
        .padding(.vertical, 6)
        HStack(spacing: 8) {
            field("Above Floor", item.elevation, isEnabled: item.stairs == nil) {
                request = .init(
                    title: "Height Above Floor",
                    message: "From the finished floor to the lowest point of the item.",
                    current: item.elevation, scale: .small, allowsZero: true
                ) { value in
                    guard var item = session.items([item.id]).first else { return }
                    item.elevation = value
                    session.change([item])
                }
            }
            if !(item.catalogItem?.finishes.keys.filter(\.isPaintable).isEmpty ?? true) {
                Button {
                    painting = item
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Colors").font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 3) {
                            ForEach(ItemColors.slots(of: item), id: \.self) { slot in
                                Circle().fill(Color(item.finish(slot).tint))
                                    .overlay { Circle().strokeBorder(.primary.opacity(0.2)) }
                                    .frame(width: 16, height: 16)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.fill.tertiary, in: .rect(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Colors")
            }
        }
    }

    /// Where a socket or a pipe is, measured the way installers do: to its middle.
    @ViewBuilder private func place(of item: PlacedItem) -> some View {
        let entry = ConnectionList(session.project.building, [item]).entries.first
        HStack(spacing: 8) {
            if item.mount == .wall {
                field("Height to Middle", item.middleHeight, isEnabled: !item.isLocked) {
                    request = .init(
                        title: "Height to Middle", message: "From the finished floor to the middle.",
                        current: item.middleHeight, scale: .small
                    ) { value in
                        move(item) { $0.elevation = max(value - $0.size.y / 2, 0) }
                    }
                }
            }
            if let entry, let left = entry.fromLeft, let right = entry.fromRight {
                distance("From Left Corner", left, item) { $0.moved(fromLeft: $1) }
                distance("From Right Corner", right, item) { $0.moved(fromRight: $1) }
            }
            ForEach(Array((entry?.distances ?? []).enumerated()), id: \.offset) { _, away in
                field("To Wall \(away.wall)", away.length, isEnabled: false) {}
            }
        }
        .padding(.vertical, 6)
    }

    private func distance(
        _ title: LocalizedStringKey, _ value: Double, _ item: PlacedItem,
        _ moved: @escaping (ConnectionList.Entry, Double) -> PlacedItem
    ) -> some View {
        field(title, value, isEnabled: !item.isLocked) {
            request = .init(
                title: title, message: "From the finished corner, seen from the room, to the middle.",
                current: value, scale: .small
            ) { value in
                move(item) { item in
                    let list = ConnectionList(session.project.building, [item])
                    if let entry = list.entries.first { item = moved(entry, value) }
                }
            }
        }
    }

    private func move(_ item: PlacedItem, _ change: (inout PlacedItem) -> Void) {
        guard var item = session.items([item.id]).first else { return }
        change(&item)
        session.change([item])
    }

    private func size(
        _ title: LocalizedStringKey, _ item: PlacedItem, _ axis: WritableKeyPath<SIMD3<Double>, Double>,
        _ isEnabled: Bool
    ) -> some View {
        field(title, item.size[keyPath: axis], isEnabled: isEnabled) {
            request = .init(title: title, current: item.size[keyPath: axis], scale: .small) { value in
                guard let item = session.items([item.id]).first, let floor = floor(of: item) else { return }
                var size = item.size
                size[keyPath: axis] = value
                let changed = ItemArranging.resize(item, to: size, in: floor)
                session.change([changed])
                let reached = changed.size[keyPath: axis]
                if abs(reached - value) > 0.0005 {
                    session.notice = .init(
                        text: reached < value
                            ? "\(item.name) can be at most \(units.smallLength(reached))."
                            : "\(item.name) must be at least \(units.smallLength(reached)).", isWarning: true)
                }
            }
        }
    }

    private func field(
        _ title: LocalizedStringKey, _ value: Double, isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(units.smallLength(value)).font(.subheadline.monospacedDigit()).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(
                isEnabled ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 10)
            )
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isEnabled)
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    private func buttons(_ items: [PlacedItem]) -> some View {
        HStack {
            button("Duplicate", "plus.square.on.square") { duplicate(items) }
            button("Turn", "rotate.right") { turn(items, by: .pi / 2) }
                .disabled(items.contains { $0.isLocked || $0.mount == .wall })
            if items.allSatisfy(\.isLocked) {
                button("Unlock", "lock.open") { update(items) { $0.isLocked = false } }
            } else {
                button("Delete", "trash") {
                    session.delete(items)
                    editor.refresh(for: session.project.items)
                }
                .tint(.red)
            }
        }
        .buttonStyle(.bordered)
        .padding(.top, 8)
    }

    private func button(_ title: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) { Label(title, systemImage: symbol).frame(maxWidth: .infinity) }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder private func actions(_ items: [PlacedItem]) -> some View {
        Section {
            Toggle("Select More", systemImage: "checklist", isOn: $editor.selectsMore)
            if items.count > 1 {
                if items.contains(where: { $0.group == nil || $0.group != items[0].group }) {
                    Button("Group", systemImage: "square.on.square") {
                        let group = UUID()
                        update(items) { $0.group = group }
                    }
                }
            }
            if items.contains(where: { $0.group != nil }) {
                Button("Ungroup", systemImage: "square.on.square.dashed") {
                    update(items) { $0.group = nil }
                }
            }
        }
        if items.count > 1 {
            Section {
                Menu("Line Up", systemImage: "align.vertical.top") {
                    ForEach(ItemArranging.Line.allCases, id: \.self) { line in
                        Button(line.title) { arrange(items) { ItemArranging.lineUp($0, line) } }
                    }
                }
                if items.count > 2 {
                    Button("Space Evenly", systemImage: "distribute.horizontal.center") {
                        arrange(items, ItemArranging.spaceEvenly)
                    }
                }
            }
        }
        if items.count == 1 {
            Section {
                if let onCheckFit, items[0].mount != .ceiling, items[0].stairs == nil,
                    !items[0].isConnection
                {
                    Button("Does It Fit?", systemImage: "arkit") { onCheckFit(items[0]) }
                }
                if !items[0].isLocked, items[0].stairs == nil, kitchen(of: items) == nil {
                    Button("Change to Something Else", systemImage: "arrow.triangle.2.circlepath") {
                        replaced = items[0]
                    }
                }
            }
        }
        Section {
            Button("Turn a Little", systemImage: "rotate.right") { turn(items, by: ItemEditor.turnStep) }
                .disabled(items.contains { $0.isLocked || $0.mount == .wall })
            Button(
                "Swap Left and Right",
                systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right"
            ) { update(items) { $0.isMirrored.toggle() } }
            Button("Lock", systemImage: "lock") { update(items) { $0.isLocked = true } }
                .disabled(items.allSatisfy(\.isLocked))
            Button("Hide", systemImage: "eye.slash") {
                update(items) { $0.isHidden = true }
                session.notice = .init(text: "Hidden. Show it again from the furniture list.")
                editor.select([])
            }
        }
    }

    private func update(_ items: [PlacedItem], _ change: (inout PlacedItem) -> Void) {
        session.change(
            items.map {
                var item = $0
                change(&item)
                return item
            })
    }

    private func duplicate(_ items: [PlacedItem]) {
        guard let floor = items.first.flatMap({ self.floor(of: $0) }) else { return }
        let all = session.project.items
        let standing = all.standing(on: Set(items.map(\.id)))
        let copies = ItemArranging.duplicate(
            items + all.filter { standing.contains($0.id) }, in: floor, all: all)
        session.change(copies)
        editor.select(Set(copies.map(\.id)))
    }

    /// What stands on the items turns with them.
    private func turn(_ items: [PlacedItem], by angle: Double) {
        guard let floor = items.first.flatMap({ self.floor(of: $0) }) else { return }
        session.change(ItemArranging.turn(items, by: angle, in: floor, all: session.project.items))
    }

    private func arrange(_ items: [PlacedItem], _ change: ([PlacedItem]) -> [PlacedItem]) {
        session.change(change(items).filter { !$0.isLocked })
    }
}

extension ItemArranging.Line {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .backs: "Backs"
        case .fronts: "Fronts"
        case .leftSides: "Left Sides"
        case .rightSides: "Right Sides"
        case .centers: "Centers"
        }
    }
}

/// Choosing colours for the parts of an item.
struct ItemColors: View {
    let session: ProjectSession
    let id: PlacedItem.ID
    @Environment(\.dismiss) private var dismiss

    /// The same order as in 3D: what one sees most comes first.
    static func slots(of item: PlacedItem) -> [Slot] {
        let used = item.catalogItem?.finishes ?? [:]
        return Slot.allCases.filter { (used[$0] != nil || item.colors[$0] != nil) && $0.isPaintable }
    }

    private static let palette: [Tint] = [
        0xF4F2EE, 0xD9D4CA, 0xB9B2A5, 0x8C8A86, 0x55575A, 0x26282B, 0xD8B68C, 0xB98D5E, 0x7A5236, 0x4A3324,
        0xC8674A, 0xD9A23D, 0x7E8F6A, 0x3F5B4A, 0x6C8FA6, 0x2D4763, 0x8E5A6B, 0xE0B7B0,
    ].map { Tint($0) }

    var body: some View {
        NavigationStack {
            List {
                if let item = session.items([id]).first {
                    let slots = Self.slots(of: item)
                    ForEach(slots, id: \.self) { slot in
                        Section {
                            choices(for: slot, of: item)
                        } header: {
                            if case .own = item.shape {
                                Text("Color \((slots.firstIndex(of: slot) ?? 0) + 1)")
                            } else {
                                Text(slot.title)
                            }
                        }
                    }
                    Section {
                        Button("Original Colors") {
                            paint {
                                $0.colors = [:]
                                $0.materials = nil
                            }
                        }
                        .disabled(item.colors.isEmpty && item.materials == nil)
                    }
                }
            }
            .navigationTitle("Colors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }

    private func choices(for slot: Slot, of item: PlacedItem) -> some View {
        let now = item.finish(slot).tint
        return ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ColorPicker(
                    "Any Color",
                    selection: .init(
                        get: { Color(now) },
                        set: { color in
                            let resolved = color.resolve(in: EnvironmentValues())
                            paint {
                                $0.colors[slot] = Tint(
                                    red: Double(resolved.red), green: Double(resolved.green),
                                    blue: Double(resolved.blue))
                            }
                        }), supportsOpacity: false
                )
                .labelsHidden()
                ForEach(Self.palette, id: \.hex) { tint in
                    Button {
                        paint { $0.colors[slot] = tint }
                    } label: {
                        Circle().fill(Color(tint)).frame(width: 32, height: 32)
                            .overlay { Circle().strokeBorder(.primary.opacity(0.2)) }
                            .overlay {
                                if tint.hex == now.hex {
                                    Circle().strokeBorder(Color.accentColor, lineWidth: 3).padding(-4)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Color \(String(tint.hex, radix: 16))")
                }
            }
            .padding(6)
        }
        .scrollIndicators(.hidden)
    }

    private func paint(_ change: (inout PlacedItem) -> Void) {
        guard var item = session.items([id]).first else { return }
        change(&item)
        session.change([item])
    }
}
