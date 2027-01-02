import SDDiagnostics
import SwiftUI
import UIKit

/// Speed and memory in a corner of the screen, above everything else. For the developer menu.
@MainActor
enum ReadingsPanel {
    private static var window: UIWindow?

    static func show(_ isShown: Bool) {
        guard isShown else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil,
            let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        let window = UIWindow(windowScene: scene)
        // Above sheets, and every touch goes through.
        window.windowLevel = .statusBar + 1
        window.isUserInteractionEnabled = false
        window.backgroundColor = .clear
        let host = UIHostingController(rootView: ReadingsText())
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        self.window = window
    }
}

private struct ReadingsText: View {
    private var readings: Readings { .shared }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Text(verbatim: lines.joined(separator: "\n"))
                .font(.caption2.monospaced())
                .foregroundStyle(.white)
                .padding(6)
                .background(.black.opacity(0.6), in: .rect(cornerRadius: 6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 8)
        .accessibilityHidden(true)
    }

    private var lines: [String] {
        var lines = ["\(Readings.memory) MB, \(Readings.heat)"]
        if let view = readings.view {
            lines.insert(
                "\(view): \(Int(readings.rate.rounded())) fps, low \(Int(readings.low.rounded()))", at: 0)
            lines.append("\(readings.entities) entities, \(readings.triangles / 1000)k triangles")
        }
        if let tracking = readings.tracking { lines.append("AR: \(tracking)") }
        return lines
    }
}
