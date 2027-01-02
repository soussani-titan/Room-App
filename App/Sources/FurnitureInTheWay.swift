import SDCatalog
import SDCore
import SwiftUI

extension View {
    /// Asks what to do with furniture that stands where something new goes.
    ///
    /// - Parameters:
    ///   - items: not nil while asking.
    ///   - save: called with what is to be removed.
    func asksAboutFurniture(
        inTheWay items: Binding<[PlacedItem]?>, save: @escaping ([PlacedItem]) -> Void
    ) -> some View {
        confirmationDialog(
            "Furniture in the Way",
            isPresented: .init(
                get: { items.wrappedValue != nil }, set: { if !$0 { items.wrappedValue = nil } }),
            titleVisibility: .visible, presenting: items.wrappedValue
        ) { items in
            Button("Remove It", role: .destructive) { save(items) }
            Button("Keep It") { save([]) }
        } message: { items in
            Text("This stands in the same place: \(names(of: items)).")
        }
    }
}

private func names(of items: [PlacedItem]) -> String {
    var names: [String] = []
    for item in items where !names.contains(item.name) { names.append(item.name) }
    return names.formatted(.list(type: .and))
}
