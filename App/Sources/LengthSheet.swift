import SDCore
import SDUIKit
import SwiftUI

/// Asks for one length and shows how it was understood before saving.
struct LengthRequest: Identifiable {
    let id = UUID()
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    var current: Double?
    var scale = UnitSystem.Scale.room
    /// What the plan says. A very different entry gets a warning.
    var scanned: Double?
    /// Zero means "none", for example no plaster.
    var allowsZero = false
    let save: (Double) -> Void
}

struct LengthSheet: View {
    let request: LengthRequest
    @Environment(\.units) private var units
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var text = ""

    private var value: Double? {
        if request.allowsZero, Double(text.replacingOccurrences(of: ",", with: ".")) == 0 { return 0 }
        return units.parse(text, request.scale)
    }

    private func show(_ value: Double) -> String {
        request.scale == .room ? units.length(value) : units.smallLength(value)
    }

    private var looksWrong: Bool {
        guard let value, let scanned = request.scanned else { return false }
        return abs(value - scanned) > max(0.15, scanned * 0.05)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField(placeholder, text: $text)
                            .font(.title2.monospacedDigit())
                            .keyboardType(units == .metric ? .decimalPad : .numbersAndPunctuation)
                            .focused($isFocused)
                            .onSubmit(save)
                            .accessibilityIdentifier("length")
                        if let value {
                            Text(show(value)).foregroundStyle(.secondary).accessibilityIdentifier(
                                "understood")
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let message = request.message { Text(message) }
                        if looksWrong, let scanned = request.scanned {
                            Label(
                                "The plan says \(show(scanned)). Check the number before saving.",
                                systemImage: "exclamationmark.triangle"
                            )
                            .foregroundStyle(.orange)
                        }
                    }
                }
            }
            .navigationTitle(request.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(value == nil)
                }
            }
        }
        .presentationDetents([.height(300), .medium])
        .onAppear { isFocused = true }
    }

    private var placeholder: String {
        if let current = request.current { return show(current) }
        return show(request.scale == .room ? 3.45 : 0.02)
    }

    private func save() {
        guard let value else { return }
        request.save(value)
        dismiss()
    }
}

/// A length to tap and change.
struct LengthRow: View {
    let title: LocalizedStringKey
    let value: Double
    let range: ClosedRange<Double>
    @Binding var request: LengthRequest?
    let save: (Double) -> Void
    @Environment(\.units) private var units

    var body: some View {
        Button {
            request = .init(
                title: title,
                message:
                    "From \(units.smallLength(range.lowerBound)) to \(units.smallLength(range.upperBound)).",
                current: value, scale: .small, save: save)
        } label: {
            LabeledContent(title, value: units.smallLength(value))
        }
        .tint(.primary)
    }
}
