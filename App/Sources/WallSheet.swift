import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// The walls of a room one after another, as seen from inside it.
struct WallSheet: View {
    let floor: Floor
    let room: Room
    let surfaces: [RoomSurfaces]
    @State var index: Int
    @State private var showsFinished = false
    @Environment(\.dismiss) private var dismiss

    /// - Parameter wall: the one to start with.
    init(floor: Floor, room: Room, wall: Wall.ID? = nil, surfaces: [RoomSurfaces] = []) {
        self.surfaces = surfaces
        self.floor = floor
        self.room = room
        let start = floor.sides(of: room).firstIndex { side in side.edges.contains { $0.wall == wall } }
        _index = State(initialValue: start ?? 0)
    }

    private var hasLayers: Bool {
        (floor.wallBuildUp(of: room) ?? 1) > 0 || room.finishedHeight < room.ceilingHeight
    }

    var body: some View {
        let sides = floor.sides(of: room)
        NavigationStack {
            Group {
                if sides.indices.contains(index) {
                    WallCanvas(
                        edge: sides[index].edges[0], floor: floor, finished: showsFinished, surfaces: surfaces
                    )
                    .padding(.horizontal, 8)
                    .safeAreaInset(edge: .bottom) { controls(sides) }
                } else {
                    ContentUnavailableView("No Walls", systemImage: "square.dashed")
                }
            }
            .navigationTitle(room.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func controls(_ sides: [RoomSide]) -> some View {
        VStack(spacing: 14) {
            if hasLayers { Toggle("Finished Sizes", isOn: $showsFinished) }
            HStack {
                // To the left of a wall is the one before it, walking clockwise.
                Button("Wall to the Left", systemImage: "chevron.left") {
                    index = (index + sides.count - 1) % sides.count
                }
                Spacer()
                Text(Floor.position(of: sides[index]).title).font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("wall-position")
                Spacer()
                Button("Wall to the Right", systemImage: "chevron.right") {
                    index = (index + 1) % sides.count
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .padding()
    }
}
