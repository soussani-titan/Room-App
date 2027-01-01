import SDCore
import SDUIKit
import SwiftUI

@main
struct SpaceDraftApp: App {
    @State private var model = AppModel()
    @AppStorage(UnitSystem.storageKey) private var units = UnitSystem.systemDefault

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(model)
                .environment(\.units, units)
        }
    }
}
