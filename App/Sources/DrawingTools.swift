import SDCore
import SDDesign
import SDSolve
import SDUIKit
import SwiftUI

/// The buttons below the plan while a room is drawn or a floor is moved.
struct DrawingTools: View {
    let session: ProjectSession
    let floor: Floor
    @Binding var editor: PlanEditor
    let type: RoomType
    /// Called at the end, with the floor that got a room, if any.
    let onEnd: (Floor.ID?) -> Void

    private static let degree = Double.pi / 180

    var body: some View {
        HStack(spacing: 10) {
            if editor.tool == .moveFloor {
                Menu("Turn", systemImage: "rotate.right") {
                    Button("Turn Right") { turn(90) }
                    Button("Turn Left") { turn(-90) }
                    Button("Slightly Right") { turn(1) }
                    Button("Slightly Left") { turn(-1) }
                }
                .buttonStyle(.glass)
                Spacer()
                Button("Done") { end(nil) }.buttonStyle(.glassProminent)
            } else {
                Button("Cancel") { end(nil) }.buttonStyle(.glass)
                Spacer()
                if !editor.sketch.corners.isEmpty {
                    Button("Undo Corner", systemImage: "arrow.uturn.backward") { editor.removeLastCorner() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                }
                Button(type.isOutdoor ? "Add Balcony" : "Add Room", action: add)
                    .buttonStyle(.glassProminent)
                    .disabled(!editor.sketch.isClosed)
            }
        }
        .controlSize(.large)
        .padding(.horizontal)
    }

    private func end(_ floor: Floor.ID?) {
        editor.use(.select)
        onEnd(floor)
    }

    private func turn(_ degrees: Double) {
        guard let bounds = PlanGeometry.bounds(floor.walls.flatMap { [$0.start, $0.end] }) else { return }
        session.commit(
            floor.moved(
                by: .zero, turnedBy: degrees * Self.degree, around: (bounds.min + bounds.max) / 2))
    }

    private func add() {
        var changed = floor
        let room: Room.ID
        do throws(RoomInserter.Failure) {
            room = try changed.addRoom(
                editor.sketch.corners, name: name, type: type,
                height: type.isOutdoor ? 1.1 : indoorHeight)
        } catch {
            switch error {
            case .tooSmall: say("That is too small for a room.")
            case .doesNotFit: say("This shape doesn't fit here. Its sides must not cross.")
            case .overlaps(let id):
                let other = floor.rooms.first { $0.id == id }?.name ?? String(localized: "another room")
                say("This covers part of \(other). Draw next to it, or divide that room instead.")
            }
            editor.clearSketch()
            return
        }
        if session.floor(floor.id) == nil {
            session.editHome { $0.floors.append(changed) }
        } else {
            session.commit(changed)
        }
        end(floor.id)
        editor.select(.room(room))
    }

    private func say(_ text: String) { session.notice = .init(text: text, isWarning: true) }

    private var indoorHeight: Double {
        let known =
            floor.rooms.first { !$0.type.isOutdoor }
            ?? session.project.building.floors.flatMap(\.rooms)
            .first { !$0.type.isOutdoor }
        return known?.ceilingHeight ?? 2.7
    }

    private var name: String {
        if type.isOutdoor { return String(localized: "Balcony") }
        let used = Set(session.project.building.floors.flatMap(\.rooms).map(\.name))
        var number = 1
        while used.contains(String(localized: "Room \(number)")) { number += 1 }
        return String(localized: "Room \(number)")
    }
}
