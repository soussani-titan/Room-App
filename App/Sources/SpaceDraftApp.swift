import SwiftUI

@main
struct SpaceDraftApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(model)
        }
    }
}
