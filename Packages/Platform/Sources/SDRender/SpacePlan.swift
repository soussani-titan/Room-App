import SDCore
import SDDesign
import SwiftUI

/// A furnished plan with the places marked where space is short.
public struct SpacePlan: View {
    private let floor: Floor
    private let items: [PlacedItem]
    private let findings: [Finding]
    private let chosen: Finding?

    /// - Parameter chosen: comes closer, and only its room is shown.
    public init(_ floor: Floor, _ items: [PlacedItem], _ findings: [Finding], chosen: Finding?) {
        self.floor = floor
        self.items = items
        self.findings = findings
        self.chosen = chosen
    }

    public var body: some View {
        FurnishedPlan(
            floor, items,
            marks: (chosen.map { [$0] } ?? findings).drawing(on: floor.id, chosen: chosen?.id),
            room: chosen?.room
        )
        .accessibilityLabel(chosen.map { Text("Plan, showing \($0.title)") } ?? Text("Plan"))
        .accessibilityIdentifier("space-plan")
    }
}
