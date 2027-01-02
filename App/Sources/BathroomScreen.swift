import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// Planning a bathroom: the app finds places for everything at once.
struct BathroomScreen: View {
    let session: ProjectSession
    let floor: Floor
    @State var room: Room.ID

    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var wishes: BathroomWishes
    /// Nil until the first ones are there.
    @State private var plans: [BathroomPlan]?
    @State private var shown = 0
    @State private var isWorking = true
    @State private var view = Preview.model

    private enum Preview { case model, plan }
    private struct Request: Equatable {
        let room: Room.ID
        let wishes: BathroomWishes
    }

    init(session: ProjectSession, floor: Floor, room: Room.ID) {
        self.session = session
        self.floor = floor
        _room = State(initialValue: room)
        _wishes = State(initialValue: Self.usual(room, floor, session))
    }

    private static func usual(_ room: Room.ID, _ floor: Floor, _ session: ProjectSession) -> BathroomWishes {
        guard let room = floor.rooms.first(where: { $0.id == room }) else { return .init() }
        return .init(for: room, in: floor, among: session.project.items)
    }

    private var current: Room? { floor.rooms.first { $0.id == room } }
    private var plan: BathroomPlan? { plans.flatMap { $0.indices.contains(shown) ? $0[shown] : nil } }
    private var replaced: [PlacedItem] {
        current.map { BathroomPlanner.replaced(by: wishes, in: $0, of: floor, session.project.items) } ?? []
    }
    /// What is in the room with this plan.
    private var items: [PlacedItem] {
        let gone = Set(replaced.map(\.id))
        return session.project.items.filter {
            !gone.contains($0.id) && $0.floor == floor.id && floor.room(at: $0.position)?.id == room
        } + (plan?.items ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                notes
                if floor.rooms.count > 1 {
                    Section {
                        Picker("Room", selection: $room) {
                            ForEach(floor.rooms) { Text($0.name).tag($0.id) }
                        }
                    }
                }
                toilet
                basin
                washing
                Section {
                    Toggle("Mirror Cabinet", isOn: $wishes.hasMirror)
                        .disabled(wishes.basin == .none)
                    Toggle("Towel Radiator", isOn: $wishes.hasRadiator)
                } footer: {
                    Text(
                        "This takes the place of the toilet, basin, shower, tub, mirror and towel radiator in this room. Locked pieces and everything else stay."
                    )
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .navigationTitle("Bathroom")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(isWorking || plan?.items.isEmpty != false)
                }
            }
        }
        .onChange(of: room) {
            plans = nil
            wishes = Self.usual(room, floor, session)
        }
        .task(id: Request(room: room, wishes: wishes)) { await makePlans() }
        .sensoryFeedback(.selection, trigger: shown)
    }

    private func makePlans() async {
        guard let current else { return }
        isWorking = true
        // Several changes in a row are planned once.
        if plans != nil { try? await Task.sleep(for: .milliseconds(300)) }
        guard !Task.isCancelled else { return }
        let (floor, wishes, items) = (floor, wishes, session.project.items)
        let new = await Task.detached(priority: .userInitiated) {
            BathroomPlanner(floor, current, wishes, among: items).plans()
        }.value
        guard !Task.isCancelled else { return }
        plans = new
        shown = 0
        isWorking = false
    }

    private func save() {
        guard let plan else { return }
        session.apply([.changeItems(plan.items, removed: replaced.map(\.id))])
        dismiss()
    }

    // MARK: Preview

    private var header: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                if let current, let alone = floor.keeping([room]) {
                    // Hidden, not removed: a 3D view that is made again can take long to show anything.
                    RoomSurfacesView(
                        alone, current, items: items, surfaces: session.project.surfaces, chosen: nil
                    ) { _ in }
                    .opacity(view == .model ? 1 : 0)
                    .accessibilityHidden(view != .model)
                    if view == .plan {
                        SpacePlan(alone, items, plan?.findings ?? [], chosen: nil).padding(.horizontal)
                    }
                }
                if let plans, plans.count > 1 {
                    Button("Another Layout", systemImage: "shuffle") { shown = (shown + 1) % plans.count }
                        .buttonStyle(.glass)
                        .disabled(isWorking)
                        .accessibilityValue("\(shown + 1) of \(plans.count)")
                        .padding(.trailing)
                }
            }
            .frame(height: 260)
            .overlay { if isWorking { ProgressView().controlSize(.large) } }
            Picker("View", selection: $view) {
                Text("3D").tag(Preview.model)
                Text("Plan").tag(Preview.plan)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
        }
        .padding(.bottom, 10)
        .background(.bar)
    }

    @ViewBuilder private var notes: some View {
        if let plan, !plan.missing.isEmpty || !plan.findings.isEmpty {
            Section {
                if !plan.missing.isEmpty {
                    Label(
                        "No space for: \(plan.missing.map(\.name).formatted(.list(type: .and))).",
                        systemImage: "exclamationmark.triangle")
                }
                ForEach(plan.findings) { finding in
                    Label {
                        Text(finding.title)
                        Text(finding.detail(units)).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: finding.severity == .problem ? "xmark.octagon" : "info.circle")
                    }
                }
            }
            .font(.footnote)
        }
    }

    // MARK: Wishes

    private var toilet: some View {
        Section {
            Picker("Toilet", selection: $wishes.toilet) {
                Text("None").tag(BathroomWishes.Toilet.none)
                Text("On the Wall").tag(BathroomWishes.Toilet.wallHung)
                Text("Standing").tag(BathroomWishes.Toilet.standing)
            }
            if wishes.toilet != .none, let current {
                Picker("Toilet Wall", selection: $wishes.toiletWall) {
                    Text("Any").tag(Room.Edge?.none)
                    ForEach(floor.sides(of: current, .finished).filter { $0.length > 0.6 }, id: \.edges) {
                        side in
                        Text("\(Text(Floor.position(of: side).title)), \(units.length(side.length))")
                            .tag(side.edges.first)
                    }
                }
            }
        } footer: {
            if wishes.toilet != .none {
                Text("Keep the toilet at the wall with the drain. Moving it is a lot of work.")
            }
        }
    }

    private var basin: some View {
        Section {
            Picker("Basin", selection: $wishes.basin) {
                Text("None").tag(BathroomWishes.Basin.none)
                Text("On the Wall").tag(BathroomWishes.Basin.washbasin)
                Text("With Drawers").tag(BathroomWishes.Basin.vanity)
            }
            if wishes.basin != .none {
                Picker("Basin Width", selection: $wishes.basinWidth) {
                    ForEach(BathroomWishes.basinWidths(wishes.basin), id: \.self) {
                        Text(units.smallLength($0)).tag($0)
                    }
                }
            }
        }
        .onChange(of: wishes.basin) {
            let widths = BathroomWishes.basinWidths(wishes.basin)
            if !widths.contains(wishes.basinWidth) {
                let wanted = wishes.basinWidth
                wishes.basinWidth = widths.min { abs($0 - wanted) < abs($1 - wanted) } ?? wanted
            }
        }
    }

    private var washing: some View {
        Section {
            Picker("Shower", selection: $wishes.shower) {
                Text("None").tag(BathroomWishes.Tray?.none)
                ForEach(BathroomWishes.trays, id: \.self) { tray in
                    Text("\(units.smallLength(tray.width)) × \(units.smallLength(tray.depth))")
                        .tag(BathroomWishes.Tray?.some(tray))
                }
            }
            Picker("Bathtub", selection: $wishes.tub) {
                Text("None").tag(Double?.none)
                ForEach(BathroomWishes.tubs, id: \.self) {
                    Text(units.smallLength($0)).tag(Double?.some($0))
                }
            }
        }
    }
}

extension BathroomPlan.Piece {
    fileprivate var name: String {
        switch self {
        case .tub: "bathtub"
        case .shower: "shower"
        case .toilet: "toilet"
        case .basin: "basin"
        case .mirror: "mirror cabinet"
        case .radiator: "towel radiator"
        }
    }
}
