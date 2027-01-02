import SDCatalog
import SDCore
import SDRender
import SDUIKit
import SwiftUI

/// Finding furniture and adding it to a room.
struct CatalogView: View {
    let rooms: [Room]
    /// Where new things go. Nil lets the item decide.
    @State var room: Room.ID?
    var buttonTitle: LocalizedStringKey = "Add to Home"
    let onAdd: (CatalogItem, Room.ID?) -> Void
    var onPlanKitchen: ((Room.ID?) -> Void)?
    var onPlanBathroom: ((Room.ID?) -> Void)?
    var onPlanConnections: ((Room.ID?) -> Void)?
    /// Opens the editor for what is built to measure, instead of adding it as it is.
    var onBuild: ((BuiltIn, Room.ID?) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var filter = CatalogFilter()
    @State private var collection = Collection.all
    @State private var showsFilters = false
    @AppStorage("favoriteItems") private var favorites = IDList()
    @AppStorage("recentItems") private var recents = IDList()

    @Environment(AppModel.self) private var model
    @State private var own: [OwnPiece] = []
    @State private var imports = false
    @State private var scans = false
    @Environment(\.cameraIsBusy) private var cameraIsBusy
    @State private var path: [String] = []

    private enum Collection { case all, favorites, recents, own }

    private var items: [CatalogItem] {
        let base: [CatalogItem] =
            switch collection {
            case .all: own.map(\.item) + Catalog.items
            case .favorites: favorites.ids.compactMap(Catalog.item)
            case .recents: recents.ids.compactMap(Catalog.item)
            case .own: own.map(\.item)
            }
        return filter.apply(to: base)
    }

    var body: some View {
        NavigationStack(path: $path) {
            let items = items
            ScrollView {
                if collection == .own, !own.isEmpty {
                    planButton("Import 3D Model", "square.and.arrow.down") { imports = true }
                    if canScan { planButton("Scan Your Own Piece", "camera.viewfinder") { scans = true } }
                }
                if let onPlanKitchen, filter.category == .kitchen, !rooms.isEmpty {
                    planButton("Plan a Fitted Kitchen", "cooktop") { onPlanKitchen(room) }
                }
                if let onPlanBathroom, filter.category == .bathroom, !rooms.isEmpty {
                    planButton("Plan a Bathroom", "shower") { onPlanBathroom(room) }
                }
                if let onPlanConnections, filter.category == .connections, !rooms.isEmpty {
                    planButton("Plan Sockets and Lights", "powerplug") { onPlanConnections(room) }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(items) { item in
                        NavigationLink(value: item.id) { cell(item) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom)
                if items.isEmpty { nothing }
            }
            .safeAreaInset(edge: .top, spacing: 0) { categories }
            .navigationTitle("Furniture")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $filter.text, placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Sofa, oak, Samsung"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button(
                        "Filters",
                        systemImage: filter.count > 0
                            ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
                    ) { showsFilters = true }
                }
            }
            .navigationDestination(for: String.self) { id in
                if let item = Catalog.item(id) {
                    CatalogDetail(
                        item: item, rooms: rooms, room: $room,
                        isFavorite: favorites.binding(for: id, $favorites),
                        onDelete: own.contains { $0.catalogID == id } ? { delete(id) } : nil,
                        buttonTitle: onBuild != nil && BuiltIn(catalogID: id) != nil
                            ? "Build to Measure" : buttonTitle
                    ) { add(item) }
                }
            }
            .sheet(isPresented: $showsFilters) { CatalogFilters(filter: $filter) }
            .sheet(isPresented: $imports) { ImportModelScreen(onDone: show) }
            .fullScreenCover(isPresented: $scans) { ObjectScanScreen(onDone: show) }
            .onAppear { own = model.ownPieces() }
        }
    }

    private var canScan: Bool { ObjectScanScreen.isSupported && !cameraIsBusy }

    /// A new model of one's own.
    private func show(_ piece: OwnPiece) {
        own = model.ownPieces()
        collection = .own
        filter = CatalogFilter()
        path = [piece.catalogID]
    }

    private func add(_ item: CatalogItem) {
        recents.moveToFront(item.id, limit: 30)
        if let onBuild, let kind = BuiltIn(catalogID: item.id) {
            onBuild(kind, room)
            return
        }
        onAdd(item, room)
        dismiss()
    }

    private func delete(_ id: String) {
        guard let piece = OwnPiece.id(id), model.deletePiece(piece) else { return }
        path = []
        own = model.ownPieces()
    }

    @ViewBuilder private var nothing: some View {
        switch collection {
        case .own where own.isEmpty:
            ContentUnavailableView {
                Label("No Models of Your Own Yet", systemImage: "cube")
            } description: {
                Text(
                    canScan
                        ? "Bring 3D models from makers' pages or from the web, or scan a piece you own with the camera."
                        : "Bring 3D models from makers' pages or from the web: USDZ, GLB, OBJ or STL files.")
            } actions: {
                Button("Import 3D Model") { imports = true }.buttonStyle(.borderedProminent)
                if canScan { Button("Scan Your Own Piece") { scans = true } }
            }
        case .favorites where favorites.ids.isEmpty:
            ContentUnavailableView(
                "No Favorites Yet", systemImage: "heart",
                description: Text("Tap the heart on something you like."))
        case .recents where recents.ids.isEmpty:
            ContentUnavailableView(
                "Nothing Added Yet", systemImage: "clock",
                description: Text("What you add to your home shows up here."))
        default:
            ContentUnavailableView {
                Label("Nothing Found", systemImage: "magnifyingglass")
            } description: {
                Text("Try another word, or fewer filters.")
            } actions: {
                if filter.count > 0 || filter.category != nil {
                    Button("Clear Filters") {
                        let text = filter.text
                        filter = CatalogFilter()
                        filter.text = text
                    }
                }
            }
        }
    }

    private var categories: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("All", "square.grid.2x2", isOn: collection == .all && filter.category == nil) {
                    collection = .all
                    filter.category = nil
                }
                chip("Favorites", "heart", isOn: collection == .favorites) {
                    collection = .favorites
                    filter.category = nil
                }
                chip("Recent", "clock", isOn: collection == .recents) {
                    collection = .recents
                    filter.category = nil
                }
                chip("My Models", "cube", isOn: collection == .own) {
                    collection = .own
                    filter.category = nil
                }
                ForEach(CatalogItem.Category.allCases, id: \.self) { category in
                    chip(category.title, category.symbol, isOn: filter.category == category) {
                        collection = .all
                        filter.category = category
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }

    private func chip(
        _ title: LocalizedStringKey, _ symbol: String, isOn: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isOn ? Color.white : .primary)
                .background(isOn ? Color.accentColor : Color(.secondarySystemFill), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func planButton(
        _ title: LocalizedStringKey, _ image: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: image).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.bottom, 4)
    }

    private func cell(_ item: CatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CatalogPicture(item)
                .padding(8)
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
                .overlay(alignment: .topTrailing) {
                    if favorites.ids.contains(item.id) {
                        Image(systemName: "heart.fill").foregroundStyle(.pink).padding(8)
                            .accessibilityLabel("Favorite")
                    }
                }
            Text(item.name).font(.subheadline.weight(.medium)).lineLimit(2, reservesSpace: true)
            Text(units.size(item.size)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// One catalog item, large.
private struct CatalogDetail: View {
    let item: CatalogItem
    let rooms: [Room]
    @Binding var room: Room.ID?
    @Binding var isFavorite: Bool
    /// For somebody's own models.
    var onDelete: (() -> Void)?
    let buttonTitle: LocalizedStringKey
    let onAdd: () -> Void
    @State private var asksToDelete = false
    @Environment(\.units) private var units

    var body: some View {
        List {
            Section {
                CatalogPicture(item, side: 640).frame(maxHeight: 320).frame(maxWidth: .infinity)
            }
            .listRowBackground(Color(.secondarySystemBackground))
            Section {
                LabeledContent("Width", value: units.smallLength(item.size.x))
                LabeledContent("Depth", value: units.smallLength(item.size.z))
                LabeledContent("Height", value: units.smallLength(item.size.y))
            } footer: {
                if let product = item.product {
                    Text(
                        "Size as published by \(product.maker). The shape is our own drawing, not the maker's model. Check the maker's page before you buy."
                    )
                } else if item.isResizable {
                    Text("You can change the size after adding it.")
                }
            }
            if rooms.count > 1 {
                Section {
                    Picker("Room", selection: $room) {
                        Text("Where It Fits Best").tag(Room.ID?.none)
                        ForEach(rooms) { Text($0.name).tag(Room.ID?.some($0.id)) }
                    }
                }
            }
            if let source = item.product?.source, let url = URL(string: source) {
                Section { Link("Maker's Page", destination: url) }
            }
            if let onDelete {
                Section {
                    Button("Delete Model", role: .destructive) { asksToDelete = true }
                        .confirmationDialog(
                            "Delete this model?", isPresented: $asksToDelete, titleVisibility: .visible
                        ) {
                            Button("Delete", role: .destructive, action: onDelete)
                        } message: {
                            Text("Homes that already have it keep it.")
                        }
                }
            }
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(
                    isFavorite ? "Remove From Favorites" : "Add to Favorites",
                    systemImage: isFavorite ? "heart.fill" : "heart"
                ) { isFavorite.toggle() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onAdd) { Text(buttonTitle).frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding()
        }
    }
}

private struct CatalogFilters: View {
    @Binding var filter: CatalogFilter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var request: LengthRequest?

    private static let usualSpace = (width: 1.8, depth: 0.6)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Room", selection: $filter.room) {
                        Text("Any").tag(RoomType?.none)
                        ForEach(RoomType.allCases, id: \.self) { Text($0.title).tag(RoomType?.some($0)) }
                    }
                    Picker("Style", selection: $filter.style) {
                        Text("Any").tag(CatalogItem.Style?.none)
                        ForEach(CatalogItem.Style.allCases, id: \.self) {
                            Text($0.title).tag(CatalogItem.Style?.some($0))
                        }
                    }
                    Picker("Material", selection: $filter.material) {
                        Text("Any").tag(Finish.Material?.none)
                        ForEach(CatalogFilter.materials, id: \.self) {
                            Text($0.title).tag(Finish.Material?.some($0))
                        }
                    }
                    Picker("Maker", selection: $filter.maker) {
                        Text("Any").tag(String?.none)
                        ForEach(Catalog.makers, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                }
                Section {
                    Toggle(
                        "Fits in a Space",
                        isOn: .init(
                            get: { filter.space != nil },
                            set: { filter.space = $0 ? Self.usualSpace : nil }))
                    if let space = filter.space {
                        row("Width", space.width) { filter.space?.width = $0 }
                        row("Depth", space.depth) { filter.space?.depth = $0 }
                    }
                } footer: {
                    Text("Shows what fits, turned either way.")
                }
                Section {
                    Button("Clear Filters", role: .destructive) {
                        filter.room = nil
                        filter.style = nil
                        filter.maker = nil
                        filter.material = nil
                        filter.space = nil
                    }
                    .disabled(filter.count == 0)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $request) { LengthSheet(request: $0) }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ title: LocalizedStringKey, _ value: Double, _ save: @escaping (Double) -> Void)
        -> some View
    {
        Button {
            request = .init(title: title, current: value, scale: .small, save: save)
        } label: {
            LabeledContent(title, value: units.smallLength(value))
        }
        .tint(.primary)
    }
}

/// Catalog IDs in order, stored in the app's settings.
struct IDList: RawRepresentable, Equatable {
    var ids: [String] = []

    init() {}
    init?(rawValue: String) { ids = rawValue.split(separator: ",").map(String.init) }
    var rawValue: String { ids.joined(separator: ",") }

    mutating func moveToFront(_ id: String, limit: Int) {
        ids.removeAll { $0 == id }
        ids = Array(([id] + ids).prefix(limit))
    }

    /// Whether an ID is in the list.
    func binding(for id: String, _ list: Binding<IDList>) -> Binding<Bool> {
        Binding(
            get: { list.wrappedValue.ids.contains(id) },
            set: { isIn in
                list.wrappedValue.ids.removeAll { $0 == id }
                if isIn { list.wrappedValue.ids.insert(id, at: 0) }
            })
    }
}
