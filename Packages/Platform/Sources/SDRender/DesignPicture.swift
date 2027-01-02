import SDCore
import SDParametric
import SwiftUI

/// Furniture in 3D, drawn in the background whenever it changes.
public struct DesignPicture: View {
    private let items: [PlacedItem]
    private let angle: Double
    private let turn: Double
    private let lift: Double
    private let title: LocalizedStringKey
    @State private var image: CGImage?

    /// - Parameters:
    ///   - angle: of the side to look at.
    ///   - turn: how far to stand to the right of its middle, in radians.
    ///   - lift: how far to look down, in radians.
    public init(
        _ items: [PlacedItem], angle: Double, turn: Double, lift: Double, title: LocalizedStringKey
    ) {
        self.items = items
        self.angle = angle
        self.turn = turn
        self.lift = lift
        self.title = title
    }

    public var body: some View {
        ZStack {
            Color.clear
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
        }
        .task(id: items) {
            // Colours can change many times a second.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let (items, angle, turn, lift) = (items, angle, turn, lift)
            let drawn = await Task.detached(priority: .userInitiated) {
                Portrait(camera: .init(turn: turn, lift: lift), side: 720, hasShadow: false)
                    .draw(items, facing: angle).trimmed.image
            }.value
            if !Task.isCancelled { image = drawn }
        }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityIdentifier(image == nil ? "design-picture-empty" : "design-picture")
    }
}

/// A door, a window or a passage in a piece of wall, drawn again whenever it changes.
public struct OpeningPicture: View {
    private struct Subject: Equatable {
        let opening: Opening
        let hingeOnLeft: Bool
    }

    private let subject: Subject
    private let side: Int
    @State private var image: CGImage?

    /// - Parameters:
    ///   - hingeOnLeft: of a door, seen from the side it opens to.
    ///   - side: in pixels.
    public init(_ opening: Opening, hingeOnLeft: Bool = true, side: Int = 600) {
        subject = Subject(opening: opening, hingeOnLeft: hingeOnLeft)
        self.side = side
    }

    public var body: some View {
        ZStack {
            Color.clear
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() }
        }
        .task(id: subject) {
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let (subject, side) = (subject, side)
            let drawn = await Task.detached(priority: .userInitiated) {
                Portrait(side: side, hasShadow: false)
                    .draw(subject.opening, hingeOnLeft: subject.hingeOnLeft).trimmed.image
            }.value
            if !Task.isCancelled { image = drawn }
        }
        .accessibilityHidden(true)
    }
}
