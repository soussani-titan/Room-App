import SDCore
import SDExport
import SDUIKit
import SwiftUI

/// Everything that leaves the app: first who it is for, then what goes in, then the result.
struct ExportScreen: View {
    let project: Project
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units

    var body: some View {
        NavigationStack {
            List(ExportPlan.Preset.allCases) { preset in
                NavigationLink(value: preset) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title).font(.headline)
                            Text(preset.summary).font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: preset.symbol).foregroundStyle(.tint)
                    }
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .navigationDestination(for: ExportPlan.Preset.self) { preset in
                ExportPlanView(
                    project: project, plan: Self.remembered(preset) ?? ExportPlan(preset, units: units))
            }
        }
    }

    private static func key(_ preset: ExportPlan.Preset) -> String { "export.\(preset.rawValue)" }

    /// The choices made last time.
    private static func remembered(_ preset: ExportPlan.Preset) -> ExportPlan? {
        UserDefaults.standard.data(forKey: key(preset))
            .flatMap { try? JSONDecoder().decode(ExportPlan.self, from: $0) }
    }

    static func remember(_ plan: ExportPlan) {
        UserDefaults.standard.set(try? JSONEncoder().encode(plan.withoutPlaces), forKey: key(plan.preset))
    }
}

/// What goes into an export, one card per part, and how it looks.
private struct ExportPlanView: View {
    let project: Project
    @State var plan: ExportPlan
    @State private var previews: [ExportPlan.Part: (picture: UIImage, count: Int)] = [:]
    @State private var showsResult = false

    private var available: [ExportPlan.Entry] {
        plan.entries.filter { ExportPlan.isAvailable($0.part, for: project) }
    }

    var body: some View {
        let advice = plan.advice(for: project)
        List {
            if !advice.isEmpty {
                Section { ForEach(advice.indices, id: \.self) { AdviceRow(advice: advice[$0]) } }
            }
            let pages = available.filter(\.part.isPages)
            if !pages.isEmpty {
                Section {
                    ForEach(pages) { entry in
                        PartRow(
                            part: entry.part, preview: previews[entry.part], isIncluded: binding(entry.part))
                    }
                    .onMove { move(pages, $0, $1) }
                } header: {
                    Text("Document")
                } footer: {
                    Text("One PDF. Hold and drag to change the order.")
                }
            }
            Section("Files") {
                ForEach(available.filter { !$0.part.isPages }) { entry in
                    PartRow(part: entry.part, preview: nil, isIncluded: binding(entry.part))
                }
            }
            if project.building.roomCount > 1 {
                Section {
                    NavigationLink {
                        PlacePicker(building: project.building, plan: $plan)
                    } label: {
                        LabeledContent("Rooms", value: placesTitle)
                    }
                }
            }
            options
        }
        .navigationTitle(Text(plan.preset.title))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                ExportScreen.remember(plan)
                showsResult = true
            } label: {
                Text("Create").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(plan.parts(for: project).isEmpty)
            .padding()
        }
        .navigationDestination(isPresented: $showsResult) { ExportResultView(project: project, plan: plan) }
        .task(id: looks) {
            // Typing and tapping go first.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let new = await ExportJob.previews(project, plan)
            if !Task.isCancelled { previews = new }
        }
    }

    /// What changes the pictures: everything but which parts are chosen.
    private var looks: ExportPlan {
        var plan = plan
        plan.entries = []
        return plan
    }

    private func binding(_ part: ExportPlan.Part) -> Binding<Bool> {
        Binding(
            get: { plan.entries.first { $0.part == part }?.isIncluded ?? false },
            set: { isOn in
                if let index = plan.entries.firstIndex(where: { $0.part == part }) {
                    plan.entries[index].isIncluded = isOn
                }
            })
    }

    private func move(_ pages: [ExportPlan.Entry], _ from: IndexSet, _ to: Int) {
        var pages = pages
        pages.move(fromOffsets: from, toOffset: to)
        plan.entries = pages + plan.entries.filter { entry in !pages.contains { $0.part == entry.part } }
    }

    private var placesTitle: String {
        guard let rooms = plan.rooms else { return String(localized: "All") }
        return "\(rooms.count)"
    }

    private var options: some View {
        Section("Options") {
            Picker("Paper", selection: $plan.paper) {
                Text("A4").tag(ExportPlan.Paper.a4)
                Text("A3").tag(ExportPlan.Paper.a3)
                Text("Letter").tag(ExportPlan.Paper.letter)
            }
            Picker("Direction", selection: $plan.orientation) {
                Text("Automatic").tag(ExportPlan.Orientation.automatic)
                Text("Upright").tag(ExportPlan.Orientation.portrait)
                Text("Sideways").tag(ExportPlan.Orientation.landscape)
            }
            Picker("Scale", selection: $plan.scale) {
                Text("Largest That Fits").tag(Int?.none)
                ForEach(plan.units == .metric ? [20, 50, 100, 200] : [24, 48, 96, 192], id: \.self) {
                    Text(verbatim: "1:\($0)").tag(Int?.some($0))
                }
            }
            Picker("Units", selection: $plan.units) {
                Text("Metres").tag(UnitSystem.metric)
                Text("Feet and Inches").tag(UnitSystem.imperial)
            }
            .onChange(of: plan.units) { plan.scale = nil }
            Toggle("Lengths on Plans", isOn: $plan.showsDimensions)
            Toggle("Finished Sizes", isOn: $plan.finished)
            if plan.parts(for: project).contains(where: { $0 == .photos || $0 == .film }) {
                Picker("Photos and Video", selection: $plan.photographsAll) {
                    Text("Main Rooms").tag(false)
                    Text("Every Room").tag(true)
                }
            }
            if plan.parts(for: project).contains(where: { $0 == .images || $0 == .photos }) {
                Picker("Picture Size", selection: $plan.imageSize) {
                    Text("Small").tag(1600)
                    Text("Medium").tag(3000)
                    Text("Large").tag(5000)
                }
            }
        }
    }
}

private struct PartRow: View {
    let part: ExportPlan.Part
    let preview: (picture: UIImage, count: Int)?
    @Binding var isIncluded: Bool

    var body: some View {
        Toggle(isOn: $isIncluded) {
            HStack(spacing: 12) {
                if part.isPages {
                    ZStack {
                        if let preview {
                            Image(uiImage: preview.picture).resizable().scaledToFit()
                                .border(Color(.separator), width: 0.5)
                        } else {
                            ProgressView()
                        }
                    }
                    .frame(width: 72, height: 72)
                    .opacity(isIncluded ? 1 : 0.4)
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(part.title)
                    if part.isPages {
                        if let preview {
                            Text("^[\(preview.count) page](inflect: true)").font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text(part.summary).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct AdviceRow: View {
    let advice: ExportPlan.Advice

    var body: some View {
        Label {
            text.font(.subheadline)
        } icon: {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
        }
    }

    private var text: Text {
        switch advice {
        case .nothingMeasured:
            Text(
                "All sizes come from the scan or your drawing. Measure important walls by hand before someone builds to them."
            )
        case .withoutPrice(let count):
            Text("^[\(count) thing](inflect: true) on the shopping list without a price.")
        case .lostItems(let count):
            Text("^[\(count) item](inflect: true) outside of all rooms.")
        case .hiddenItems(let count):
            Text("^[\(count) hidden item](inflect: true) left out.")
        case .unknownItems(let count):
            Text("^[\(count) item](inflect: true) from a newer version of the app, shown as plain boxes.")
        case .scaleTooLarge(let floor, let used):
            Text("\(floor) doesn't fit the paper at this scale. It will be 1:\(String(used)).")
        }
    }
}

/// Chooses rooms, floor by floor.
private struct PlacePicker: View {
    let building: Building
    @Binding var plan: ExportPlan

    private var all: Set<Room.ID> { Set(building.floors.flatMap(\.rooms).map(\.id)) }

    var body: some View {
        List {
            ForEach(building.floors) { floor in
                Section(floor.name) {
                    ForEach(floor.rooms) { room in Toggle(room.name, isOn: binding([room.id])) }
                }
            }
        }
        .navigationTitle("Rooms")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("All") { plan.rooms = nil }.disabled(plan.rooms == nil)
            }
        }
    }

    private func binding(_ rooms: Set<Room.ID>) -> Binding<Bool> {
        Binding(
            get: { rooms.isSubset(of: plan.rooms ?? all) },
            set: { isOn in
                let chosen = isOn ? (plan.rooms ?? all).union(rooms) : (plan.rooms ?? all).subtracting(rooms)
                plan.rooms = chosen == all ? nil : chosen
            })
    }
}
