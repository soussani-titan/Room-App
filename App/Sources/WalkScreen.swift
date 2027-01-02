import SDCore
import SDParametric
import SDRender
import SDUIKit
import SwiftUI

/// Walking through the home, full screen.
struct WalkScreen: View {
    let session: ProjectSession
    @State var floor: Floor.ID?
    @AppStorage("eyeHeight") private var eyeHeight = 1.65
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @State private var room: Room.ID?
    @State private var light = LightSetting.morning(of: .now)
    @State private var showsLight = false
    @State private var place = WalkPlace()
    @State private var shot: PhotoScreen.Shot?

    private var building: Building { session.project.building }
    private var current: Floor? { building.floors.first { $0.id == floor } ?? building.floors.first }

    var body: some View {
        WalkView(
            building: building, items: session.project.items, surfaces: session.project.surfaces,
            floor: current?.id, eyeHeight: eyeHeight, light: light, place: place
        ) {
            // Stairs lead to another floor.
            floor = $0 ?? floor
            room = $1
        }
        .overlay(alignment: .top) {
            VStack(alignment: .trailing, spacing: 12) {
                bar
                if showsLight {
                    LightPanel(light: $light, hasNorth: building.site != nil)
                        .transition(.scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity))
                }
            }
            .padding()
            .animation(.default, value: room)
            .animation(.snappy, value: showsLight)
        }
        .overlay(alignment: .bottomTrailing) {
            Button("Take a Photo", systemImage: "camera") {
                shot = place.walker.map { .init(view: .init($0), light: light, room: room) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(28)
        }
        .fullScreenCover(item: $shot) { PhotoScreen(project: session.project, shot: $0) }
    }

    private var bar: some View {
        HStack(alignment: .top) {
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
            Spacer()
            if let current, let room = current.rooms.first(where: { $0.id == room }) {
                Text("\(room.name), \(units.area(current.area(of: room)))")
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: .capsule)
                    .accessibilityIdentifier("walk-room")
            }
            Spacer()
            if building.floors.count > 1 || session.project.hasVariants { choices }
            Button("Light", systemImage: showsLight ? "sun.max.fill" : "sun.max") { showsLight.toggle() }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
        }
    }

    private var choices: some View {
        Menu("Floor and Design", systemImage: "square.stack.3d.up") {
            if building.floors.count > 1 {
                Picker("Floor", selection: $floor) {
                    ForEach(building.floors.reversed()) {
                        Text($0.name).tag(Floor.ID?.some($0.id))
                    }
                }
            }
            DesignPicker(session: session)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
    }
}

/// The time of day, and what shines.
private struct LightPanel: View {
    @Binding var light: LightSetting
    let hasNorth: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(light.date, format: .dateTime.hour().minute())
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .contentTransition(.numericText())
                Spacer()
                DatePicker("Day", selection: day, displayedComponents: .date).labelsHidden()
            }
            Slider(value: $light.hour, in: 0...24, step: 0.25) {
                Text("Time of Day")
            } minimumValueLabel: {
                Image(systemName: "moon")
            } maximumValueLabel: {
                Image(systemName: "moon.fill")
            }
            .accessibilityValue(light.date.formatted(.dateTime.hour().minute()))
            Picker("Lamps", selection: $light.lamps) {
                Text("Automatic").tag(LightSetting.Lamps.automatic)
                Text("Lamps On").tag(LightSetting.Lamps.on)
                Text("Lamps Off").tag(LightSetting.Lamps.off)
            }
            .pickerStyle(.segmented)
            Slider(value: $light.exposure, in: LightSetting.exposures, step: 0.25) {
                Text("Brightness")
            } minimumValueLabel: {
                Image(systemName: "sun.min")
            } maximumValueLabel: {
                Image(systemName: "sun.max")
            }
            if !hasNorth {
                Text(
                    "North is taken to be at the top of the plan. Change it with Set North in the plan's menu."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: 420)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("light-panel")
    }

    /// Another day keeps the time.
    private var day: Binding<Date> {
        Binding {
            light.date
        } set: { new in
            let hour = light.hour
            light.date = new
            light.hour = hour
        }
    }
}
