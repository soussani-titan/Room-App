import SwiftUI

extension View {
    /// Moves to the new state, or jumps there for people who asked their phone for less motion.
    func softly(value: some Equatable) -> some View { modifier(Softly(value: value)) }
}

private struct Softly<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var isCalm
    func body(content: Content) -> some View { content.animation(isCalm ? nil : .snappy, value: value) }
}
