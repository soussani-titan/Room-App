import SDCatalog
import SDCore
import SDRender
import SDUIKit
import SwiftUI

/// Chooses a covering and changes its colours, sizes and pattern.
struct CoveringPicker: View {
    let covering: Covering?
    let place: Coverings.Place
    /// The text is set while something changes many times in a row.
    let change: (Covering?, _ about: String?) -> Void
    @State private var request: LengthRequest?

    var body: some View {
        Section {
            Picker("Covering", selection: kind) {
                Text("None").tag(Covering.Kind?.none)
                ForEach(Coverings.kinds(for: place), id: \.self) {
                    Text($0.title).tag(Covering.Kind?.some($0))
                }
            }
            if let covering { swatches(covering) }
        }
        if let covering {
            Section {
                ColorPicker("Color", selection: color(\.tint, "color"), supportsOpacity: false)
                if covering.accent != nil {
                    ColorPicker(accentTitle(covering), selection: accent, supportsOpacity: false)
                }
                if covering.kind != .carpet, covering.kind != .concrete {
                    Picker("Surface", selection: part(\.gloss)) {
                        ForEach(Covering.Gloss.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
            if covering.pieces != nil || covering.motif != nil {
                Section {
                    if let motif = covering.motif { wallpaper(motif, covering) }
                    if let pieces = covering.pieces { self.pieces(pieces, covering) }
                }
            }
        }
    }

    private var kind: Binding<Covering.Kind?> {
        Binding {
            covering?.kind
        } set: { kind in
            guard kind != covering?.kind else { return }
            change(kind.flatMap { Coverings.items($0, for: place).first?.covering }, nil)
        }
    }

    private func swatches(_ covering: Covering) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(Coverings.items(covering.kind, for: place)) { item in
                        let isChosen = item.covering == covering
                        Button {
                            change(item.covering, nil)
                        } label: {
                            VStack(spacing: 5) {
                                CoveringSwatch(item.covering)
                                    .overlay {
                                        if isChosen {
                                            RoundedRectangle(cornerRadius: 15)
                                                .strokeBorder(Color.accentColor, lineWidth: 3).padding(-4)
                                        }
                                    }
                                Text(LocalizedStringKey(item.name))
                                    .font(.caption2)
                                    .lineLimit(2, reservesSpace: true)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 72)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(LocalizedStringKey(item.name)))
                        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                        .id(item.id)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .frame(height: 112)
            .listRowInsets(EdgeInsets())
            .onAppear {
                let items = Coverings.items(covering.kind, for: place)
                if let item = items.first(where: { $0.covering == covering }) {
                    reader.scrollTo(item.id, anchor: .center)
                }
            }
        }
    }

    // MARK: Colours

    private func accentTitle(_ covering: Covering) -> LocalizedStringKey {
        switch covering.kind {
        case .wallpaper: "Pattern Color"
        case .slats: "Color Between the Slats"
        default: "Joint Color"
        }
    }

    private func color(_ path: WritableKeyPath<Covering, Tint>, _ topic: String) -> Binding<Color> {
        Binding {
            Color(covering?[keyPath: path] ?? Tint(0xffffff))
        } set: { color in
            guard var new = covering else { return }
            new[keyPath: path] = Tint(color)
            change(new, topic)
        }
    }

    private var accent: Binding<Color> {
        Binding {
            Color(covering?.accent ?? Tint(0xffffff))
        } set: { color in
            guard var new = covering else { return }
            new.accent = Tint(color)
            change(new, "accent")
        }
    }

    private func part<Value>(_ path: WritableKeyPath<Covering, Value>) -> Binding<Value>
    where Value: Hashable {
        // Only shown while there is a covering.
        let shown = covering ?? Covering(.paint, 0xffffff)
        return Binding {
            shown[keyPath: path]
        } set: { value in
            var new = shown
            new[keyPath: path] = value
            if new != shown { change(new, nil) }
        }
    }

    // MARK: Pattern

    @ViewBuilder private func wallpaper(_ motif: Covering.Motif, _ covering: Covering) -> some View {
        Picker(
            "Pattern",
            selection: Binding {
                motif
            } set: { motif in
                var new = covering
                new.motif = motif
                change(new, nil)
            }
        ) {
            ForEach(Covering.Motif.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        LengthRow(
            title: "Repeats Every", value: covering.motifSize ?? 0.1, range: 0.02...1, request: $request
        ) {
            var new = covering
            new.motifSize = $0
            change(new, nil)
        }
        .sheet(item: $request) { LengthSheet(request: $0) }
    }

    private func pieces(_ pieces: Covering.Pieces, _ covering: Covering) -> some View {
        func set(_ change: (inout Covering.Pieces) -> Void) {
            var new = covering
            var pieces = pieces
            change(&pieces)
            new.pieces = pieces
            if new != covering { self.change(new, nil) }
        }
        let isSlats = covering.kind == .slats
        return Group {
            if covering.kind == .tiles {
                Picker(
                    "Look",
                    selection: Binding {
                        covering.grain ?? .plain
                    } set: { grain in
                        var new = covering
                        new.grain = grain
                        change(new, nil)
                    }
                ) {
                    ForEach(Covering.Grain.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            if !isSlats {
                LengthRow(title: "Length", value: pieces.length, range: 0.02...3, request: $request) {
                    length in
                    set { $0.length = length }
                }
                .sheet(item: $request) { LengthSheet(request: $0) }
            }
            LengthRow(title: "Width", value: pieces.width, range: 0.02...3, request: $request) { width in
                set { $0.width = width }
            }
            Picker(
                isSlats ? "Space Between" : "Joints",
                selection: Binding {
                    Int((pieces.joint * 1000).rounded())
                } set: { joint in
                    set { $0.joint = Double(joint) / 1000 }
                }
            ) {
                let usual = isSlats ? [5, 8, 10, 13, 15, 20, 30] : [0, 1, 2, 3, 4, 5, 8, 10, 15]
                let now = Int((pieces.joint * 1000).rounded())
                ForEach(Set(usual + [now]).sorted(), id: \.self) { Text("\($0) mm").tag($0) }
            }
            if !isSlats {
                Picker(
                    "Layout",
                    selection: Binding {
                        pieces.layout
                    } set: { layout in
                        set { $0.layout = layout }
                    }
                ) {
                    ForEach(Covering.Layout.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Picker("Turned", selection: part(\.angle)) {
                ForEach([0.0, 45, 90], id: \.self) { Text("\(Int($0))°").tag($0) }
            }
        }
    }
}

extension Tint {
    /// What a colour picker gave.
    init(_ color: Color) {
        let resolved = color.resolve(in: EnvironmentValues())
        self.init(red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
    }
}
