import SDCatalog
import SDCore
import SDDesign
import SwiftUI

/// Chooses what a real wall, floor or ceiling gets, while the camera shows it with that on.
struct ARColors: View {
    @Binding var draft: SurfacesDraft
    /// What was tapped in the picture.
    let choice: Choice?
    @Binding var changesAllWalls: Bool
    let onDone: () -> Void

    struct Choice: Equatable {
        let room: Room.ID
        let surface: SurfaceChoice
    }

    /// Low enough to see what one paints.
    static let height = PresentationDetent.height(330)

    private var surface: SurfaceChoice? {
        choice.map { $0.surface.isWall && changesAllWalls ? .allWalls : $0.surface }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let choice, let surface {
                    List {
                        if choice.surface.isWall { Toggle("All Walls", isOn: $changesAllWalls) }
                        CoveringPicker(
                            covering: draft.surfaces(of: choice.room).covering(surface, below: false),
                            place: place(surface)
                        ) { covering, topic in
                            draft.edit(choice.room, about: topic.map { "\($0) \(surface)" }) {
                                $0.cover(surface, with: covering, below: false)
                            }
                        }
                    }
                    .listSectionSpacing(.compact)
                } else {
                    ContentUnavailableView(
                        "Tap a Wall", systemImage: "paintbrush",
                        description: Text("Or the floor or the ceiling. Then choose what goes on it."))
                }
            }
            .navigationTitle("Walls and Floors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Undo", systemImage: "arrow.uturn.backward") { draft.undo() }
                        .disabled(!draft.canUndo)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) }
            }
        }
        .presentationDetents([Self.height, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: Self.height))
        .presentationContentInteraction(.scrolls)
        .interactiveDismissDisabled()
    }

    private func place(_ surface: SurfaceChoice) -> Coverings.Place {
        switch surface {
        case .allWalls, .wall: .wall
        case .floor: .floor
        case .ceiling: .ceiling
        }
    }
}

/// The line between the home as it is and as it will be, to be moved with a finger.
struct BeforeAfterLine: View {
    /// From the left edge of the picture.
    @Binding var share: Double

    private static let range = 0.05...0.95

    var body: some View {
        GeometryReader { geometry in
            let x = geometry.size.width * share
            ZStack {
                Rectangle().fill(.white).frame(width: 3).shadow(radius: 3)
                    .position(x: x, y: geometry.size.height / 2)
                    .allowsHitTesting(false)
                label("Before").position(x: x - 48, y: geometry.size.height * 0.3)
                label("After").position(x: x + 44, y: geometry.size.height * 0.3)
                Image(systemName: "arrow.left.and.right")
                    .font(.headline)
                    .frame(width: 52, height: 52)
                    .background(.overCamera, in: .circle)
                    .contentShape(.circle)
                    .position(x: x, y: geometry.size.height / 2)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("before-after"))
                            .onChanged { set($0.location.x / max(geometry.size.width, 1)) }
                    )
                    .accessibilityElement()
                    .accessibilityLabel("Line Between Before and After")
                    .accessibilityValue(share.formatted(.percent.precision(.fractionLength(0))))
                    .accessibilityIdentifier("before-after")
                    .accessibilityAdjustableAction { direction in
                        set(share + (direction == .increment ? 0.1 : -0.1))
                    }
            }
            .coordinateSpace(.named("before-after"))
        }
        .ignoresSafeArea()
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.white).shadow(radius: 3)
            .fixedSize()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func set(_ value: Double) {
        share = min(max(value, Self.range.lowerBound), Self.range.upperBound)
    }
}
