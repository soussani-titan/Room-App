import SDAR
import SDCatalog
import SDCore
import SDDesign
import SDSolve
import SDUIKit
import SwiftUI

/// "Does this fit here?", asked in the real room with the camera.
struct FitScreen: View {
    /// What the Simulator plays the real room with.
    let floor: Floor?
    @State private var controller: FitController
    @State private var showsCatalog = false
    @State private var request: LengthRequest?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units

    /// Something in the size of a sofa, until the user says what it is.
    static let plain = PlacedItem(catalogID: "", floor: UUID(), position: .zero, size: [2, 0.85, 0.95])

    init(_ item: PlacedItem = plain, floor: Floor? = nil) {
        self.floor = floor
        _controller = State(initialValue: FitController(item, floor: floor))
    }

    private var item: PlacedItem { controller.item }

    var body: some View {
        FitView(controller: controller)
            .ignoresSafeArea()
            .overlay { if !controller.isPlaced { crosshair } }
            .overlay(alignment: .top) { top }
            .overlay(alignment: .bottom) { card.padding(.bottom, 8) }
            .sheet(isPresented: $showsCatalog) { catalog.environment(\.cameraIsBusy, true) }
            .sheet(item: $request) { LengthSheet(request: $0) }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                controller.start()
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                controller.stop()
            }
            .animation(.snappy, value: controller.isPlaced)
            .animation(.snappy, value: controller.trouble)
            .sensoryFeedback(trigger: controller.result?.verdict) { _, now in
                switch now {
                case .fits: .success
                case nil, .unseen: nil
                default: .warning
                }
            }
    }

    private var crosshair: some View {
        Image(systemName: "plus")
            .font(.title.weight(.light))
            .foregroundStyle(.white)
            .shadow(radius: 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Top

    private var top: some View {
        HStack(alignment: .top) {
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
            Spacer()
            status
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.overCamera, in: .rect(cornerRadius: 20))
                .accessibilityIdentifier("fit-status")
            Spacer()
            Color.clear.frame(width: 44, height: 44)  // Keeps the text centred.
        }
        .padding()
    }

    @ViewBuilder private var status: some View {
        if let trouble = controller.trouble {
            Text(trouble.advice)
        } else if controller.box == nil {
            Text("Point the phone at the floor where it should stand")
        } else if let result = controller.result {
            switch result.verdict {
            case .unseen: Text("Move the phone around to see the whole spot")
            case .fits:
                Label(
                    isTight(result) ? "It just fits. Measure with a tape to be sure" : "It fits",
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(isTight(result) ? .orange : .green)
            case .tooWide(let space): problem("Too wide. There are only \(units.smallLength(space))")
            case .tooDeep(let space): problem("Too deep. There are only \(units.smallLength(space))")
            case .tooHigh(let space): problem("Too high. There are only \(units.smallLength(space))")
            case .movesTo: problem("Not quite here, but it fits close by")
            case .blocked: problem("Something is in the way")
            }
        } else {
            Text("Checking")
        }
    }

    private func problem(_ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: "xmark.circle.fill").foregroundStyle(.red)
    }

    /// LiDAR is off by a few centimetres, so less than that on both sides together is a gamble.
    private func isTight(_ result: FitCheck.Result) -> Bool {
        func isShort(_ a: Double?, _ b: Double?) -> Bool {
            guard let a, let b else { return false }
            return a + b < 0.06
        }
        return isShort(result.left, result.right) || isShort(result.behind, result.inFront)
            || (result.above ?? 1) < 0.04
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(item.catalogItem?.name ?? String(localized: "Your Own Size")).font(.headline).lineLimit(
                    1)
                Spacer()
                Button("Choose Furniture") { showsCatalog = true }.font(.subheadline)
            }
            HStack(spacing: 8) {
                size("Width", \.x)
                size("Depth", \.z)
                size("Height", \.y)
            }
            if let result = controller.result, controller.box != nil { spaces(result) }
            buttons
        }
        .padding(16)
        .background(.overCamera, in: .rect(cornerRadius: 26))
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fit-card")
    }

    private func size(
        _ title: LocalizedStringKey, _ path: WritableKeyPath<SIMD3<Double>, Double> & Sendable
    ) -> some View {
        Button {
            request = .init(title: title, current: item.size[keyPath: path], scale: .small) { value in
                var changed = item
                changed.size[keyPath: path] = min(max(value, 0.05), 6)
                // A real product has one size. Anything else is a plain box.
                if changed.catalogItem?.isResizable != true {
                    changed = PlacedItem(
                        catalogID: "", floor: changed.floor, position: .zero, elevation: changed.elevation,
                        size: changed.size)
                }
                controller.item = changed
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(units.smallLength(item.size[keyPath: path])).font(.subheadline.weight(.medium))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(.fill.tertiary, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func spaces(_ result: FitCheck.Result) -> some View {
        let wanted = item.spaceInFront ?? 0
        return HStack(alignment: .top, spacing: 8) {
            space("Left", result.left)
            space("Right", result.right)
            space("Behind", result.behind)
            space("In Front", result.inFront, isShort: (result.inFront ?? wanted) < wanted - 0.02)
            space("Above", result.above)
        }
    }

    private func space(_ title: LocalizedStringKey, _ value: Double?, isShort: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Group {
                // Not more exact than LiDAR is.
                if let value { Text(units.smallLength((value * 100).rounded() / 100)) } else { Text("Free") }
            }
            .font(.footnote.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(isShort ? .orange : .primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button("Turn", systemImage: "rotate.right") { controller.turn() }
            if case .movesTo? = controller.result?.verdict {
                Button("Move There") { controller.moveToFreePlace() }
            }
            Spacer()
            if controller.isPlaced {
                Button("Move It") { controller.setPlaced(false) }
            } else {
                Button("Put It Here") { controller.setPlaced(true) }
                    .buttonStyle(.borderedProminent)
                    .disabled(controller.box == nil)
            }
        }
        .buttonStyle(.bordered)
        .lineLimit(1)
    }

    // MARK: Furniture

    private var catalog: some View {
        CatalogView(rooms: [], buttonTitle: "Check This Size") { item, _ in
            controller.item = item.placed(on: UUID(), at: .zero)
        }
    }
}
