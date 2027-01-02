import SDCore
import SDUIKit
import SwiftUI

/// A colour and material to choose for cabinets.
struct FinishChoice: Sendable {
    let name: LocalizedStringResource
    let finish: Finish

    static let fronts: [Self] = [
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
    static let tops: [Self] = [
        .init(name: "Oak", finish: Finish(.wood, 0xC9A67C)),
        .init(name: "Walnut", finish: Finish(.wood, 0x75503A)),
        .init(name: "White Stone", finish: Finish(.stone, 0xECEAE5)),
        .init(name: "Gray Stone", finish: Finish(.stone, 0x9A9892)),
        .init(name: "Black Stone", finish: Finish(.stone, 0x2E2E30)),
        .init(name: "Concrete", finish: Finish(.plaster, 0xA09D97)),
        .init(name: "Stainless Steel", finish: Finish(.metal, 0xB8BBBE)),
    ]
    static let metals: [Self] = [
        .init(name: "Black", finish: Finish(.metal, 0x2A2B2D)),
        .init(name: "Stainless Steel", finish: Finish(.metal, 0xB8BBBE)),
        .init(name: "Brass", finish: Finish(.metal, 0xC2A05A)),
    ]
    static let backsplashes: [Self] = [
        .init(name: "White", finish: Finish(.ceramic, 0xF6F6F4)),
        .init(name: "Gray", finish: Finish(.ceramic, 0xA9AAA8)),
        .init(name: "Green", finish: Finish(.ceramic, 0x6E8B7B)),
        .init(name: "Blue", finish: Finish(.ceramic, 0x5F7F99)),
        .init(name: "Black", finish: Finish(.ceramic, 0x2E2E30)),
        .init(name: "Oak", finish: Finish(.wood, 0xC9A67C)),
        .init(name: "White Stone", finish: Finish(.stone, 0xECEAE5)),
    ]
}

/// A row of finishes, and a way to mix any other colour.
struct FinishSwatches: View {
    let choices: [FinishChoice]
    let now: Finish
    /// The second value is true while a colour is being mixed, when it changes many times.
    let choose: (Finish, Bool) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(choices.indices, id: \.self) { index in
                    let choice = choices[index]
                    Button {
                        choose(choice.finish, false)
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
                ColorPicker("Any Color", selection: mixed, supportsOpacity: false).labelsHidden()
            }
            .padding(6)
        }
        .scrollIndicators(.hidden)
    }

    private var mixed: Binding<Color> {
        Binding {
            Color(now.tint)
        } set: { color in
            let resolved = color.resolve(in: EnvironmentValues())
            var finish = now
            finish.tint = Tint(
                red: Double(resolved.red), green: Double(resolved.green), blue: Double(resolved.blue))
            choose(finish, true)
        }
    }
}
