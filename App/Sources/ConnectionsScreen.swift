import SDCatalog
import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// Suggests sockets, switches, lights and pipes for the furniture that is there.
struct ConnectionsScreen: View {
    let session: ProjectSession
    let floor: Floor
    /// Nil for the whole floor.
    @State var room: Room.ID?
    /// Called after something was added.
    let onAdded: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var wishes = ConnectionWishes()
    @State private var startsOver = false
    /// Nil until the first ones are there.
    @State private var suggestions: [ConnectionSuggestion]?
    /// For each topic, also for those that are off.
    @State private var counts: [ConnectionWishes.Topic: Int] = [:]
    @State private var request: LengthRequest?
    /// Kept for the next room and the next home.
    @AppStorage("connectionWishes") private var savedWishes = Data()

    private struct Request: Equatable {
        let room: Room.ID?
        let wishes: ConnectionWishes
        let startsOver: Bool
    }

    /// Earlier ones in the same place.
    private var earlier: [PlacedItem] {
        session.project.items.connections.filter { item in
            item.floor == floor.id && !item.isLocked
                && (room == nil || floor.room(at: item.position)?.id == room)
        }
    }
    private var kept: [PlacedItem] {
        guard startsOver else { return session.project.items }
        let gone = Set(earlier.map(\.id))
        return session.project.items.filter { !gone.contains($0.id) }
    }
    private var chosen: [PlacedItem] {
        (suggestions ?? []).map(\.item)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Room", selection: $room) {
                        Text("Whole Floor").tag(Room.ID?.none)
                        ForEach(floor.rooms) { Text($0.name).tag(Room.ID?.some($0.id)) }
                    }
                    if !earlier.isEmpty {
                        Toggle("Replace Earlier Ones", isOn: $startsOver)
                    }
                } footer: {
                    if !earlier.isEmpty {
                        Text(
                            startsOver
                                ? "This removes the \(earlier.count) that are there. Locked ones stay."
                                : "Only what is missing is added."
                        )
                    }
                }
                topics
                heights
                Section {
                } footer: {
                    Text(
                        "Suggestions from usual practice, to go through with your electrician and plumber. They know the rules where you live. Lock what is agreed, and it stays where it is."
                    )
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .navigationTitle("Sockets and Lights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).disabled(chosen.isEmpty)
                }
            }
            .sheet(item: $request) { LengthSheet(request: $0) }
        }
        .onAppear {
            if let saved = try? JSONDecoder().decode(ConnectionWishes.self, from: savedWishes) {
                wishes = saved
            }
        }
        .onChange(of: wishes) { savedWishes = (try? JSONEncoder().encode(wishes)) ?? Data() }
        .task(id: Request(room: room, wishes: wishes, startsOver: startsOver)) { await update() }
    }

    private func update() async {
        let (floor, rooms, kept, wishes) = (floor, room.map { Set([$0]) }, kept, wishes)
        let (new, all) = await Task.detached(priority: .userInitiated) {
            // What is switched off shows how much it would add.
            var everything = wishes
            everything.topics = Set(ConnectionWishes.Topic.allCases)
            return (
                ConnectionPlanner.suggestions(for: floor, rooms: rooms, kept, wishes),
                ConnectionPlanner.suggestions(for: floor, rooms: rooms, kept, everything)
            )
        }.value
        guard !Task.isCancelled else { return }
        suggestions = new
        counts = Dictionary(grouping: all.filter { !wishes.topics.contains($0.topic) } + new, by: \.topic)
            .mapValues(\.count)
    }

    private func save() {
        session.apply([.changeItems(chosen, removed: startsOver ? earlier.map(\.id) : [])])
        dismiss()
        onAdded()
    }

    private var header: some View {
        VStack(spacing: 6) {
            FurnishedPlan(floor, kept + chosen, room: room, showsConnections: true)
                .frame(height: 280)
                .overlay { if suggestions == nil { ProgressView().controlSize(.large) } }
                .accessibilityIdentifier("connections-plan")
            Text(summary).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 8)
        }
        .padding(.horizontal)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var summary: LocalizedStringKey {
        if suggestions == nil { return "Looking at the furniture…" }
        return chosen.isEmpty ? "Nothing is missing." : "^[\(chosen.count) suggestion](inflect: true)"
    }

    private var topics: some View {
        Section("Suggest for") {
            ForEach(ConnectionWishes.Topic.allCases) { topic in
                Toggle(
                    isOn: Binding(
                        get: { wishes.topics.contains(topic) },
                        set: { isOn in
                            if isOn { wishes.topics.insert(topic) } else { wishes.topics.remove(topic) }
                        })
                ) {
                    HStack(spacing: 12) {
                        Image(systemName: topic.symbol).foregroundStyle(.tint).frame(width: 28)
                        VStack(alignment: .leading) {
                            Text(topic.title)
                            Text(topic.summary).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text(counts[topic] ?? 0, format: .number).monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var heights: some View {
        Section {
            height("Sockets", \.sockets)
            height("Light Switches", \.switches)
            height("Beside the Bed", \.bedside)
            height("Above the Worktop", \.counter)
            height("Behind a TV on the Wall", \.screen)
        } header: {
            Text("Heights")
        } footer: {
            Text("From the finished floor to the middle of the frame.")
        }
    }

    private func height(
        _ title: LocalizedStringKey, _ path: WritableKeyPath<ConnectionWishes.Heights, Double>
    ) -> some View {
        Button {
            request = .init(title: title, current: wishes.heights[keyPath: path], scale: .small) { value in
                let range = ConnectionWishes.Heights.range
                wishes.heights[keyPath: path] = min(max(value, range.lowerBound), range.upperBound)
            }
        } label: {
            LabeledContent(title, value: units.smallLength(wishes.heights[keyPath: path]))
        }
        .tint(.primary)
    }
}

extension ConnectionWishes.Topic {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .lights: "Lights and Switches"
        case .beds: "Beds"
        case .media: "TV"
        case .desks: "Desks"
        case .kitchen: "Kitchen"
        case .water: "Water and Drains"
        case .walls: "Everyday Sockets"
        case .heating: "Heating and Cooling"
        case .safety: "Smoke Alarms and Fans"
        }
    }

    fileprivate var summary: LocalizedStringKey {
        switch self {
        case .lights: "A light in every room, a switch at every door"
        case .beds: "Sockets and a switch on both sides"
        case .media: "Sockets, network and antenna"
        case .desks: "Sockets and network"
        case .kitchen: "Appliances and worktop"
        case .water: "Kitchen, bathroom and washing machine"
        case .walls: "On long walls and at the basin"
        case .heating: "Radiators, air conditioners, thermostat"
        case .safety: "Bedrooms, hallways, bathrooms without a window"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .lights: "lightbulb"
        case .beds: "bed.double"
        case .media: "tv"
        case .desks: "desktopcomputer"
        case .kitchen: "cooktop"
        case .water: "drop"
        case .walls: "powerplug"
        case .heating: "thermometer.medium"
        case .safety: "sensor"
        }
    }
}
