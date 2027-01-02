import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// Two designs next to each other: their plans, a few numbers and what is different.
struct CompareScreen: View {
    let session: ProjectSession
    @State private var floorID: Floor.ID
    @State private var room: Room.ID?
    @State private var first: Design.ID
    @State private var second: Design.ID
    @State private var comparison: DesignComparison?
    @Environment(\.units) private var units

    private struct Question: Equatable {
        let revision: Int
        let first: Design.ID
        let second: Design.ID
        let room: Room.ID?
    }

    init(session: ProjectSession, floor: Floor) {
        self.session = session
        let project = session.project
        _floorID = State(initialValue: floor.id)
        _second = State(initialValue: project.activeDesign)
        // The one before the design being shown is usually the one it was copied from.
        let place = project.designs.firstIndex { $0.id == project.activeDesign } ?? 0
        let other = project.designs[place > 0 ? place - 1 : min(1, project.designs.count - 1)]
        _first = State(initialValue: other.id)
    }

    var body: some View {
        List {
            if let floor = session.floor(floorID) {
                Section { plans(floor) }
                    .listRowInsets(EdgeInsets())
            }
            Section { places }
            if let comparison {
                Section("Numbers") { numbers(comparison) }
                differences(comparison)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Question(revision: session.revision, first: first, second: second, room: room)) {
            let project = session.project
            guard let first = project.design(first), let second = project.design(second) else { return }
            let room = room
            let new = await Task.detached { DesignComparison(project, first, second, in: room) }.value
            if !Task.isCancelled { comparison = new }
        }
    }

    // MARK: Plans

    /// Wide floors go above each other, narrow ones side by side.
    @ViewBuilder private func plans(_ floor: Floor) -> some View {
        let outline =
            floor.rooms.first { $0.id == room }.map { floor.outline(of: $0) }
            ?? floor.walls.flatMap { [$0.start, $0.end] }
        let extent = PlanGeometry.bounds(outline).map { $0.max - $0.min } ?? [1, 1]
        if extent.x > extent.y * 1.15 {
            VStack(spacing: 0) {
                plan(floor, $first, comparison?.first).frame(height: 230)
                Divider()
                plan(floor, $second, comparison?.second).frame(height: 230)
            }
        } else {
            HStack(spacing: 0) {
                plan(floor, $first, comparison?.first)
                Divider()
                plan(floor, $second, comparison?.second)
            }
            .frame(height: 330)
        }
    }

    private func plan(
        _ floor: Floor, _ design: Binding<Design.ID>, _ side: DesignComparison.Side?
    ) -> some View {
        VStack(spacing: 0) {
            Picker("Design", selection: design) {
                ForEach(session.project.designs) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            FurnishedPlan(
                floor, session.project.design(design.wrappedValue)?.items ?? [],
                marks: side?.drawing(on: floor.id) ?? .init(), room: room,
                wells: session.wells(design.wrappedValue)
            )
            .accessibilityIdentifier("compared-plan")
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var places: some View {
        let floors = session.project.building.floors
        if floors.count > 1 {
            Picker("Floor", selection: $floorID) { ForEach(floors) { Text($0.name).tag($0.id) } }
                .onChange(of: floorID) { room = nil }
        }
        Picker("Room", selection: $room) {
            Text("All").tag(Room.ID?.none)
            ForEach(session.floor(floorID)?.rooms ?? []) { Text($0.name).tag(Room.ID?.some($0.id)) }
        }
    }

    // MARK: Numbers

    private func name(_ id: Design.ID) -> String { session.project.design(id)?.name ?? "" }

    private func numbers(_ comparison: DesignComparison) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 10) {
            GridRow {
                Color.clear.frame(height: 1).gridColumnAlignment(.leading)
                Text(name(first))
                Text(name(second))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            line("Furniture", comparison) { $0.pieces.formatted() }
            line("Free Floor", comparison) { units.area($0.freeFloor) }
            line("Places Without Enough Space", comparison) { $0.problems.formatted() }
        }
        .padding(.vertical, 4)
    }

    private func line(
        _ title: LocalizedStringKey, _ comparison: DesignComparison,
        _ value: (DesignComparison.Side) -> String
    ) -> some View {
        GridRow {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            Text(value(comparison.first)).monospacedDigit()
            Text(value(comparison.second)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Differences

    @ViewBuilder private func differences(_ comparison: DesignComparison) -> some View {
        if comparison.differences.isEmpty {
            Section { Text("No differences here.").foregroundStyle(.secondary) }
        }
        ForEach(DesignComparison.Difference.Kind.allCases, id: \.self) { kind in
            let own = comparison.differences.filter { $0.kind == kind }
            if !own.isEmpty {
                Section(title(kind)) {
                    ForEach(own) { LabeledContent($0.name, value: $0.count > 1 ? "\($0.count)" : "") }
                }
            }
        }
    }

    private func title(_ kind: DesignComparison.Difference.Kind) -> LocalizedStringKey {
        switch kind {
        case .onlyFirst: "Only in \(name(first))"
        case .onlySecond: "Only in \(name(second))"
        case .moved: "Moved"
        case .changed: "Different Size or Color"
        case .covered: "Different Walls, Floor or Ceiling"
        }
    }
}
