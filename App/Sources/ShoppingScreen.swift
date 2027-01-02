import SDCore
import SDExport
import SDUIKit
import SwiftUI

/// Everything to buy for the home, with prices and what is there already.
struct ShoppingScreen: View {
    let session: ProjectSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var showsOnlyMissing = false

    private var shopping: Shopping { session.project.shopping ?? Shopping() }

    var body: some View {
        let list = ShoppingList(session.project)
        NavigationStack {
            List {
                summary(list)
                ForEach(ShoppingList.Group.allCases, id: \.self) { group in
                    let lines = list.lines(group).filter { !showsOnlyMissing || !$0.isThere }
                    if !lines.isEmpty { section(group, lines, list.currency) }
                }
                rooms(list)
                paint
            }
            .listSectionSpacing(.compact)
            .overlay {
                if list.lines.isEmpty {
                    ContentUnavailableView(
                        "Nothing to Buy Yet", systemImage: "cart",
                        description: Text("Furniture, paint, tiles, doors and sockets show up here."))
                }
            }
            .navigationTitle("Shopping List")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { id in
                ShoppingLineView(session: session, id: id, currency: list.currency)
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func update(_ change: (inout Shopping) -> Void) {
        var new = shopping
        change(&new)
        session.apply(.setShopping(new))
    }

    // MARK: Sections

    @ViewBuilder private func summary(_ list: ShoppingList) -> some View {
        if !list.lines.isEmpty {
            Section {
                LabeledContent("Still to Pay") {
                    Text(list.toPay, format: .currency(code: list.currency)).font(.title3.bold())
                        .foregroundStyle(.primary)
                }
                .accessibilityIdentifier("to-pay")
                if list.total > list.toPay {
                    LabeledContent("Everything") { Text(list.total, format: .currency(code: list.currency)) }
                }
                Picker("Currency", selection: currency(list)) {
                    ForEach(Self.currencies(with: list.currency), id: \.self) { code in
                        Text("\(Locale.current.localizedString(forCurrencyCode: code) ?? code) (\(code))")
                            .tag(code)
                    }
                }
                .pickerStyle(.navigationLink)
                Toggle("Hide What Is There", isOn: $showsOnlyMissing)
            } footer: {
                if list.withoutPrice > 0 {
                    Text("^[\(list.withoutPrice) thing](inflect: true) without a price. Tap one to enter it.")
                }
            }
        }
    }

    private func currency(_ list: ShoppingList) -> Binding<String> {
        Binding(get: { list.currency }, set: { code in update { $0.currency = code } })
    }

    private static func currencies(with current: String) -> [String] {
        let common = Locale.commonISOCurrencyCodes
        return ([current] + common.filter { $0 != current }).filter { !$0.isEmpty }
    }

    private func section(
        _ group: ShoppingList.Group, _ lines: [ShoppingList.Line], _ currency: String
    ) -> some View {
        Section {
            ForEach(lines) { line in
                NavigationLink(value: line.id) {
                    ShoppingRow(line: line, currency: currency) { toggle([line], !line.isThere) }
                }
            }
        } header: {
            HStack {
                Text(group.title)
                Spacer()
                if lines.contains(where: { !$0.isThere }) {
                    Button("All There") { toggle(lines, true) }
                        .font(.footnote)
                        .accessibilityLabel(Text("Everything in \(Text(group.title)) is there"))
                }
            }
        }
    }

    private func toggle(_ lines: [ShoppingList.Line], _ isThere: Bool) {
        update { shopping in
            for line in lines {
                var note = line.note
                note.isThere = isThere ? true : nil
                shopping.set(note, for: line.id)
            }
        }
    }

    @ViewBuilder private func rooms(_ list: ShoppingList) -> some View {
        if !list.byRoom.isEmpty {
            Section("By Room") {
                ForEach(list.byRoom, id: \.room) { room in
                    LabeledContent(room.room) { Text(room.cost, format: .currency(code: list.currency)) }
                }
            }
        }
    }

    private var paint: some View {
        Section {
            Stepper(value: coats, in: 1...4) {
                LabeledContent("Coats of Paint", value: shopping.coats, format: .number)
            }
            Stepper(value: coverage, in: 4...16, step: 1) {
                if units == .metric {
                    LabeledContent("One Liter Covers", value: units.area(shopping.coverage))
                } else {
                    LabeledContent("One Gallon Covers", value: units.area(shopping.coverage * 3.785411784))
                }
            }
        } header: {
            Text("Paint")
        } footer: {
            Text(
                "The can says how much it covers. Bare plaster drinks more, and needs a primer first.")
        }
    }

    private var coats: Binding<Int> {
        Binding(get: { shopping.coats }, set: { coats in update { $0.coats = coats } })
    }

    private var coverage: Binding<Double> {
        Binding(get: { shopping.coverage }, set: { coverage in update { $0.coverage = coverage } })
    }
}

private struct ShoppingRow: View {
    let line: ShoppingList.Line
    let currency: String
    let toggle: () -> Void
    @Environment(\.units) private var units

    var body: some View {
        HStack(spacing: 12) {
            Button(action: toggle) {
                Image(systemName: line.isThere ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(line.isThere ? Color.accentColor : .secondary)
                    .frame(width: 32, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Already there")
            .accessibilityAddTraits(line.isThere ? .isSelected : [])
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title(units)).lineLimit(2)
                Text(amount).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if let cost = line.cost {
                Text(cost, format: .currency(code: currency)).monospacedDigit()
            }
        }
        .foregroundStyle(line.isThere ? .secondary : .primary)
    }

    private var amount: String {
        let whole = line.unit.text(line.amount, units)
        if let packs = line.packs, let pack = line.note.pack {
            return String(localized: "\(whole): \(packs) × \(line.unit.text(pack, units))")
        }
        if let pieces = line.pieces { return String(localized: "\(whole), about \(pieces) pieces") }
        return whole
    }
}

/// Price, pack, shop and notes of one thing.
private struct ShoppingLineView: View {
    let session: ProjectSession
    let id: String
    let currency: String
    @Environment(\.units) private var units
    @State private var price = ""
    @State private var pack = ""
    @State private var link = ""
    @State private var text = ""
    @State private var isThere = false
    @State private var isLoaded = false

    private var line: ShoppingList.Line? { ShoppingList(session.project).lines.first { $0.id == id } }

    var body: some View {
        Form {
            if let line {
                Section {
                    LabeledContent("Needed", value: line.unit.text(line.amount, units))
                    if let pieces = line.pieces { LabeledContent("Pieces", value: pieces, format: .number) }
                    Toggle("Already There", isOn: $isThere)
                } footer: {
                    switch line.unit {
                    case .squareMetre where line.group == .finishes: Text("With the usual offcuts.")
                    case .litre: Text("For all coats.")
                    default: EmptyView()
                    }
                }
                Section {
                    HStack {
                        Text(
                            ShoppingList.parse(pack) == nil
                                ? "Price per \(line.unit.symbol(units))" : "Price per Pack")
                        TextField("Price", text: $price)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("price")
                        Text(currency).foregroundStyle(.secondary)
                    }
                    if line.unit != .piece || line.amount > 1 {
                        HStack {
                            Text("In One Pack")
                            TextField("None", text: $pack)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .accessibilityIdentifier("pack")
                            Text(line.unit.symbol(units)).foregroundStyle(.secondary)
                        }
                    }
                    if let cost = line.cost {
                        LabeledContent("Cost") { Text(cost, format: .currency(code: currency)) }
                            .accessibilityIdentifier("cost")
                    }
                } footer: {
                    if let packs = line.packs { Text("^[\(packs) pack](inflect: true) to buy.") }
                }
                Section {
                    TextField("Link", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Notes", text: $text, axis: .vertical).lineLimit(1...5)
                    if let url = Self.url(link) { Link("Open Shop", destination: url) }
                }
                if line.shares.count > 1 {
                    Section("Where") {
                        ForEach(line.shares, id: \.room) { share in
                            LabeledContent(share.room, value: line.unit.text(share.amount, units))
                        }
                    }
                }
            } else {
                Text("This isn't in your home any more.")
            }
        }
        .navigationTitle(line?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: load)
        .task(id: note) {
            // Once for a word, not for every letter.
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { save() }
        }
        .onDisappear(perform: save)
    }

    private func load() {
        guard !isLoaded, let line else { return }
        let factor = line.unit.factor(units)
        price = line.price(units).map(Self.text) ?? ""
        pack = line.note.pack.map { Self.text($0 * factor) } ?? ""
        link = line.note.link ?? ""
        text = line.note.text ?? ""
        isThere = line.isThere
        isLoaded = true
    }

    /// What is entered now, in the units of the model.
    private var note: Shopping.Note? {
        guard let line else { return nil }
        let factor = line.unit.factor(units)
        let price = ShoppingList.parse(price, isPrice: true)
        let pack = ShoppingList.parse(pack).flatMap { $0 > 0 ? $0 / factor : nil }
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(
            price: price.map { pack == nil ? $0 * factor : $0 }, pack: pack,
            link: link.isEmpty ? nil : link, text: text.isEmpty ? nil : text, isThere: isThere ? true : nil)
    }

    private static func text(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...3)))
    }

    private func save() {
        guard isLoaded, let note, let line, note != line.note else { return }
        var shopping = session.project.shopping ?? Shopping()
        shopping.set(note, for: id)
        session.apply(.setShopping(shopping))
    }

    /// Only web addresses, with or without "https".
    private static func url(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains("."), !text.contains(" ") else { return nil }
        let full = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: full), ["http", "https"].contains(url.scheme?.lowercased()) else {
            return nil
        }
        return url
    }
}

extension ShoppingList.Group {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .furniture: "Furniture"
        case .kitchens: "Kitchens"
        case .finishes: "Paint, Tiles and Flooring"
        case .openings: "Doors and Windows"
        case .connections: "Sockets & Pipes"
        }
    }
}
