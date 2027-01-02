import SDCore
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

    private var building: Building { session.project.building }
    private var current: Floor? { building.floors.first { $0.id == floor } ?? building.floors.first }

    var body: some View {
        WalkView(
            building: building, items: session.project.items, surfaces: session.project.surfaces,
            floor: current?.id, eyeHeight: eyeHeight
        ) { room = $0 }
        .overlay(alignment: .top) {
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
                if building.floors.count > 1 || session.project.hasVariants {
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
                } else {
                    Color.clear.frame(width: 44, height: 44)  // Keeps the name centred.
                }
            }
            .padding()
            .animation(.default, value: room)
        }
    }
}
