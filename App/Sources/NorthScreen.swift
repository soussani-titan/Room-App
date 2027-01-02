import SDCore
import SDUIKit
import SwiftUI

/// Says how the home is turned, so the sun comes in through the right windows.
struct NorthScreen: View {
    let session: ProjectSession
    @Environment(\.dismiss) private var dismiss
    @State private var north = -Double.pi / 2
    @State private var compass = Compass()

    private static let size = 300.0

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                dial
                Text(
                    compass.isOn
                        ? "Hold your phone flat and turn until the plan lies the way your home does. Then tap Done."
                        : "Drag the arrow to where north is."
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                if Compass.isAvailable {
                    Button(
                        compass.isOn ? "Stop Compass" : "Use Compass", systemImage: "location.north.line"
                    ) { compass.isOn.toggle() }
                    .buttonStyle(.bordered)
                    if compass.isOn, compass.isUnsure {
                        Label(
                            "The compass is unsure. Move away from metal, or wave the phone in a figure of eight.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding()
            .navigationTitle("North")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: save) }
            }
        }
        .onAppear { north = session.project.building.shownSite.north }
        .onDisappear { compass.isOn = false }
        .onChange(of: compass.heading) {
            // The top of the plan points where the phone points.
            if let heading = compass.heading { north = -.pi / 2 - heading * .pi / 180 }
        }
    }

    private var dial: some View {
        ZStack {
            Circle().strokeBorder(.quaternary, lineWidth: 36)
            PlanThumbnail(building: session.project.building).frame(width: 190, height: 190)
            VStack(spacing: 0) {
                Image(systemName: "location.north.fill").font(.title2)
                Text("N").font(.headline)
            }
            .foregroundStyle(.tint)
            .rotationEffect(.radians(north + .pi / 2))
            .offset(x: cos(north) * (Self.size / 2 - 18), y: sin(north) * (Self.size / 2 - 18))
        }
        .frame(width: Self.size, height: Self.size)
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { drag in
                compass.isOn = false
                let (x, y) = (drag.location.x - Self.size / 2, drag.location.y - Self.size / 2)
                guard hypot(x, y) > 30 else { return }
                let angle = atan2(y, x)
                // Most homes stand square to something.
                let quarter = (angle / (.pi / 2)).rounded() * .pi / 2
                north = abs(angle - quarter) < 0.05 ? quarter : angle
            }
        )
        .sensoryFeedback(.alignment, trigger: isSquare) { _, now in now }
        .accessibilityElement()
        .accessibilityLabel("North")
        .accessibilityValue(clock)
        .accessibilityIdentifier("north-dial")
        .accessibilityAdjustableAction { direction in
            compass.isOn = false
            north += (direction == .increment ? 1 : -1) * .pi / 12
        }
    }

    private var isSquare: Bool { abs(sin(2 * north)) < 1e-6 }

    /// "At 3 o'clock" on the plan.
    private var clock: String {
        let hour = Int(((north + .pi / 2) / (.pi / 6)).rounded()) % 12
        return "At \(hour <= 0 ? hour + 12 : hour) o'clock on the plan"
    }

    private func save() {
        session.editHome { building in
            var site = building.shownSite
            site.north = north
            building.site = site
        }
        dismiss()
    }
}
