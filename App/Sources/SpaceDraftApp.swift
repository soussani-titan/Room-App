import SDCore
import SDDiagnostics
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
                .onAppear {
                    if let seconds = Log.secondsSinceLaunch {
                        Log.info(.app, "Library on screen \(Int(seconds * 1000)) ms after the start")
                    }
                    if UserDefaults.standard.bool(forKey: "showsReadings") { ReadingsPanel.show(true) }
                }
        }
    }
}
