import SDCore
import SDDesign
import SDUIKit
import SwiftUI

/// Colours, materials and sizes of a kitchen.
struct KitchenLook: View {
    let planning: KitchenPlanning
    let style: Kitchen.Style
    @Environment(\.units) private var units
    @State private var request: LengthRequest?

    var body: some View {
        Group {
            Section("Fronts") { swatches(FinishChoice.fronts, \.fronts, topic: "fronts") }
            Section("Worktop") { swatches(FinishChoice.tops, \.worktop, topic: "worktop") }
            Section("Handles") {
                Picker("Shape", selection: binding(\.handle)) {
                    ForEach([Cabinet.Handle.bar, .knob, .none], id: \.self) { Text($0.title).tag($0) }
                }
                if style.handle != .none { swatches(FinishChoice.metals, \.handles, topic: "handles") }
            }
            Section("Backsplash") {
                Picker("Height", selection: binding(\.splash)) {
                    ForEach(Kitchen.Style.Backsplash.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if style.splash != .none {
                    swatches(FinishChoice.backsplashes, \.backsplash, topic: "backsplash")
                }
            }
            Section {
                size("Worktop Height", \.counterHeight, 0.75...1.1)
                size("Worktop Thickness", \.worktopThickness, 0.012...0.08)
                size("Cabinet Depth", \.depth, 0.4...0.8)
                size("Plinth Height", \.plinth, 0.05...0.2)
                size("Space Above Worktop", \.clearance, 0.4...0.8)
                size("Wall Cabinet Height", \.wallHeight, 0.3...1.2)
                size("Wall Cabinet Depth", \.wallDepth, 0.25...0.45)
            } header: {
                Text("Sizes")
            } footer: {
                Text(
                    "Most appliances need cabinets \(units.smallLength(0.6)) deep. New sizes undo changes to single cabinets."
                )
            }
        }
        .sheet(item: $request) { LengthSheet(request: $0) }
    }

    private func swatches(
        _ choices: [FinishChoice], _ path: WritableKeyPath<Kitchen.Style, Finish> & Sendable, topic: String
    ) -> some View {
        FinishSwatches(choices: choices, now: style[keyPath: path]) { finish, isMixed in
            planning.change(about: isMixed ? topic : nil) { $0.style[keyPath: path] = finish }
        }
    }

    private func binding<Value: Sendable>(_ path: WritableKeyPath<Kitchen.Style, Value> & Sendable)
        -> Binding<Value>
    {
        Binding {
            style[keyPath: path]
        } set: { value in
            planning.change { $0.style[keyPath: path] = value }
        }
    }

    private func size(
        _ title: LocalizedStringKey, _ path: WritableKeyPath<Kitchen.Style, Double> & Sendable,
        _ range: ClosedRange<Double>
    ) -> some View {
        Button {
            request = .init(
                title: title,
                message:
                    "From \(units.smallLength(range.lowerBound)) to \(units.smallLength(range.upperBound)).",
                current: style[keyPath: path], scale: .small
            ) { value in
                let value = min(max(value, range.lowerBound), range.upperBound)
                planning.perform { draft, selection in
                    draft.change { $0.style[keyPath: path] = value }
                    selection = nil
                }
            }
        } label: {
            LabeledContent(title, value: units.smallLength(style[keyPath: path]))
        }
        .tint(.primary)
    }
}
