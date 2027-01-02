import SwiftUI

struct OnboardingView: View {
    private struct Page: Identifiable {
        let id: Int
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    private static let pages = [
        Page(
            id: 0, symbol: "house", title: "Your Home in 3D",
            text: "Look around your home from every side, then design it room by room."),
        Page(
            id: 1, symbol: "ruler", title: "Good, Not Perfect",
            text:
                "Phone scans are usually off by a few centimetres. Always measure on site before ordering anything custom-made."
        ),
        Page(
            id: 2, symbol: "lock", title: "Everything Stays Here",
            text:
                "No account and no uploads. Deleting the app deletes your projects, so make a backup in Settings now and then."
        ),
    ]

    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @State private var page = 0

    var body: some View {
        VStack {
            TabView(selection: $page) {
                ForEach(Self.pages) { page in
                    VStack(spacing: 20) {
                        Image(systemName: page.symbol)
                            .font(.system(size: 64, weight: .light))
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                        Text(page.title).font(.largeTitle.bold())
                        Text(page.text).font(.title3).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .padding(32)
                    .tag(page.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            // The system's dots are white and can't be seen on a white screen.
            HStack(spacing: 8) {
                ForEach(Self.pages) { item in
                    Circle()
                        .fill(item.id == page ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                        .frame(width: 8, height: 8)
                }
            }
            .accessibilityHidden(true)

            Button {
                if page == Self.pages.count - 1 {
                    onFinish()
                } else {
                    withAnimation(isCalm ? nil : .default) { page += 1 }
                }
            } label: {
                Text(page == Self.pages.count - 1 ? "Get Started" : "Continue").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding()
        }
    }
}
