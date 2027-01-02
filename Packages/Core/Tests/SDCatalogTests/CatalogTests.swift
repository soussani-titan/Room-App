import Foundation
import SDCore
import Testing

@testable import SDCatalog

struct CatalogTests {
    private func find(_ change: (inout CatalogFilter) -> Void) -> [CatalogItem] {
        var filter = CatalogFilter()
        change(&filter)
        return filter.apply(to: Catalog.items)
    }

    @Test func everyProductHasItsSourceInTheDocumentation() throws {
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent()
        }
        let page = try String(contentsOf: root.appendingPathComponent("docs/CATALOG.md"), encoding: .utf8)
        #expect(page.contains("\(Catalog.items.count) pieces"))
        for item in Catalog.items {
            guard let source = item.product?.source else { continue }
            #expect(page.contains("| \(item.name) |") && page.contains(source), "\(item.name)")
        }
    }

    @Test func findsWhatSomethingIsMadeOf() {
        for material in CatalogFilter.materials {
            let found = find { $0.material = material }
            #expect(found.count > 5 && found.count < Catalog.items.count / 2, "\(material)")
        }
        let leather = find {
            $0.material = .leather
            $0.category = .seating
        }
        #expect(leather.contains { $0.name == "Leather Armchair" })
    }

    @Test func hasEnoughForEveryRoom() {
        #expect(Catalog.items.count >= 380)
        #expect(Set(Catalog.items.map(\.id)).count == Catalog.items.count)
        #expect(Set(Catalog.items.map(\.name)).count == Catalog.items.count)
        for room in RoomType.allCases {
            #expect(find { $0.room = room }.count >= 1, "\(room)")
        }
        for category in CatalogItem.Category.allCases {
            #expect(find { $0.category = category }.count >= 6, "\(category)")
        }
    }

    @Test func productsKeepTheirSizeAndNameTheirSource() {
        for item in Catalog.items where item.product != nil {
            #expect(!item.isResizable)
            #expect(item.product!.source.hasPrefix("https://"))
            #expect(item.name.hasPrefix(item.product!.maker))
        }
    }

    @Test func findsByNameKeywordAndWithoutAccents() {
        #expect(find { $0.text = "couch" }.contains { $0.id == "sofa-2" })
        #expect(find { $0.text = "poang" }.map(\.id) == ["ikea-poang"])
        #expect(find { $0.text = "samsung tv" }.allSatisfy { $0.product?.maker == "Samsung" })
        #expect(find { $0.text = "samsung tv" }.count == 14)
        #expect(find { $0.text = "round table" }.first?.name.contains("Round") == true)
        #expect(find { $0.text = "zzz" }.isEmpty)
        #expect(find { $0.text = "  " }.count == Catalog.items.count)
    }

    @Test func fitsEitherWayAround() {
        let narrow = find {
            $0.category = .seating
            $0.space = (0.95, 1.65)
        }
        #expect(narrow.contains { $0.id == "sofa-2" })
        #expect(!narrow.contains { $0.id == "sofa-3" })
    }

    @Test func finishesSurviveJSON() {
        #expect(Tint(0x0A1B2C).hex == 0x0A1B2C)
    }
}
