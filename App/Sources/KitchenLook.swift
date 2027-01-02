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

    private struct Choice {
        let name: LocalizedStringKey
        let finish: Finish
    }

    private static let fronts: [Choice] = [
        .init(name: "White", finish: Finish(.lacquer, 0xF4F2EE)),
        .init(name: "Cream", finish: Finish(.lacquer, 0xE6DECB)),
        .init(name: "Light Gray", finish: Finish(.lacquer, 0xB9BBBA)),
        .init(name: "Anthracite", finish: Finish(.lacquer, 0x3B3D40)),
        .init(name: "Sage", finish: Finish(.lacquer, 0x8C9A86)),
        .init(name: "Forest Green", finish: Finish(.lacquer, 0x3F5B4A)),
        .init(name: "Navy", finish: Finish(.lacquer, 0x2D4763)),
        .init(name: "Terracotta", finish: Finish(.lacquer, 0xB8694C)),
        .init(name: "Oak", finish: Finish(.wood, 0xC9A67C)),
        .init(name: "Walnut", finish: Finish(.wood, 0x75503A)),
    ]
    private static let worktops: [Choice] = [
        .init(name: "Oak", finish: Finish(.wood, 0xC9A67C)),
        .init(name: "Walnut", finish: Finish(.wood, 0x75503A)),
        .init(name: "White Stone", finish: Finish(.stone, 0xECEAE5)),
        .init(name: "Gray Stone", finish: Finish(.stone, 0x9A9892)),
        .init(name: "Black Stone", finish: Finish(.stone, 0x2E2E30)),
        .init(name: "Concrete", finish: Finish(.plaster, 0xA09D97)),
        .init(name: "Stainless Steel", finish: Finish(.metal, 0xB8BBBE)),
    ]
    private static let handles: [Choice] = [
        .init(name: "Black", finish: Finish(.metal, 0x2A2B2D)),
        .init(name: "Stainless Steel", finish: Finish(.metal, 0xB8BBBE)),
        .init(name: "Brass", finish: Finish(.metal, 0xC2A05A)),
    ]
    private static let backsplashes: [Choice] = [
        .init(name: "White", finish: Finish(.ceramic, 0xF6F6F4)),
        .init(name: "Gray", finish: Finish(.ceramic, 0xA9AAA8)),
        .init(name: "Green", finish: Finish(.ceramic, 0x6E8B7B)),
        .init(name: "Blue", finish: Finish(.ceramic, 0x5F7F99)),
        .init(name: "Black", finish: Finish(.ceramic, 0x2E2E30)),
        .init(name: "Oak", finish: Finish(.wood, 0xC9A67C)),
        .init(name: "White Stone", finish: Finish(.stone, 0xECEAE5)),
    ]

    var body: some View {
        Group {
            Section("Fronts") { swatches(Self.fronts, \.fronts, topic: "fronts") }
            Section("Worktop") { swatches(Self.worktops, \.worktop, topic: "worktop") }
            Section("Handles") {
                Picker("Shape", selection: binding(\.handle)) {
                    ForEach([Cabinet.Handle.bar, .knob, .none], id: \.self) { Text($0.title).tag($0) }
                }
                if style.handle != .none { swatches(Self.handles, \.handles, topic: "handles") }
            }
            Section("Backsplash") {
                Picker("Height", selection: binding(\.splash)) {
                    ForEach(Kitchen.Style.Backsplash.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if style.splash != .none { swatches(Self.backsplashes, \.backsplash, topic: "backsplash") }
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
        _ choices: [Choice], _ path: WritableKeyPath<Kitchen.Style, Finish> & Sendable, topic: String
    ) -> some View {
        let now = style[keyPath: path]
        return ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(choices.indices, id: \.self) { index in
                    let choice = choices[index]
                    Button {
                        planning.change { $0.style[keyPath: path] = choice.finish }
                    } label: {
                        Circle().fill(Color(choice.finish.tint)).frame(width: 34, height: 34)
                            .overlay { Circle().strokeBorder(.primary.opacity(0.2)) }
                            .overlay {
                                if choice.finish == now {
                                    Circle().strokeBorder(Color.accentColor, lineWidth: 3).padding(-4)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(choice.name))
                    .accessibilityAddTraits(choice.finish == now ? .isSelected : [])
                }
                ColorPicker(
                    "Any Color",
                    selection: Binding(
                        get: { Color(now.tint) },
                        set: { color in
                            let resolved = color.resolve(in: EnvironmentValues())
                            let tint = Tint(
                                red: Double(resolved.red), green: Double(resolved.green),
                                blue: Double(resolved.blue))
                            planning.change(about: topic) { $0.style[keyPath: path].tint = tint }
                        }), supportsOpacity: false
                )
                .labelsHidden()
            }
            .padding(6)
        }
        .scrollIndicators(.hidden)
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
