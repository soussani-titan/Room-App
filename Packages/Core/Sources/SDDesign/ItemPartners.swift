import Foundation
import SDCatalog
import SDCore

/// What usually stands together, like a nightstand and a bed.
enum ItemPartners {
    private enum Role {
        case sofa, bed, nightstand, lowTable, rug, screen, screenCabinet, table, desk, seat, armchair, pendant
    }

    private static func role(_ item: PlacedItem) -> Role? {
        guard let entry = item.catalogItem else { return nil }
        switch entry.shape {
        case .sofa: return entry.size.x > 1.3 ? .sofa : .armchair
        case .bed: return .bed
        case .rug: return .rug
        case .television: return .screen
        case .lamp(.pendantDome), .lamp(.pendantGlobe), .lamp(.pendantDrum), .lamp(.bar), .lamp(.chandelier):
            return .pendant
        case .chair(.lounge): return .armchair
        case .chair, .officeChair, .stool: return .seat
        case .table(let table):
            if entry.keywords.contains("bedside") { return .nightstand }
            if table.drawers > 0 || entry.category == .tables && entry.keywords.contains("desk") {
                return .desk
            }
            return entry.size.y < 0.6 ? .lowTable : .table
        case .cabinet:
            if entry.keywords.contains("bedside") { return .nightstand }
            return entry.keywords.contains("media") ? .screenCabinet : nil
        default: return nil
        }
    }

    /// Places next to what is already in the room, best first.
    static func places(for item: PlacedItem, among others: [PlacedItem], _ faces: [Surroundings.Face])
        -> [PlacedItem]
    {
        guard let role = role(item) else { return [] }
        return others.flatMap { other -> [PlacedItem] in
            guard let its = self.role(other) else { return [] }
            return places(for: item, role, at: other, its, faces)
        }
    }

    private static func places(
        for item: PlacedItem, _ role: Role, at other: PlacedItem, _ its: Role, _ faces: [Surroundings.Face]
    ) -> [PlacedItem] {
        /// Beside or in front of the other item, in its own axes.
        func put(_ x: Double, _ y: Double, turned: Double = 0) -> PlacedItem {
            var item = item
            item.angle = (other.angle + turned).remainder(dividingBy: 2 * .pi)
            item.position = other.position + other.along * x + other.front * y
            return item
        }
        let (w, d) = (item.size.x, item.size.z)
        let (ow, od) = (other.size.x, other.size.z)
        switch (role, its) {
        case (.nightstand, .bed):
            let back = (d - od) / 2
            return [put(-(ow + w) / 2 - 0.03, back), put((ow + w) / 2 + 0.03, back)]
        case (.lowTable, .sofa):
            return [0.4, 0.3].map { put(0, (od + d) / 2 + $0) }
        case (.rug, .sofa):
            // Just under the sofa's front.
            return [put(0, (od + d) / 2 - 0.15), put(0, (od + w) / 2 - 0.15, turned: .pi / 2)]
        case (.armchair, .lowTable):
            return [
                put((ow + d) / 2 + 0.35, 0, turned: .pi / 2), put(-(ow + d) / 2 - 0.35, 0, turned: -.pi / 2),
            ]
        case (.screenCabinet, .sofa),
            (.screen, .sofa) where item.mount != .surface:
            return opposite(item, other, faces)
        case (.pendant, .table): return [put(0, 0)]
        case (.seat, .desk): return [put(0, (od + d) / 2 - 0.15, turned: .pi)]
        case (.seat, .table): return around(other, item) { put($0, $1, turned: $2) }
        default: return []
        }
    }

    private static func opposite(_ item: PlacedItem, _ sofa: PlacedItem, _ faces: [Surroundings.Face])
        -> [PlacedItem]
    {
        faces.compactMap { face in
            guard face.normal.dot(sofa.front) < -0.99 else { return nil }
            let (low, high) = (
                face.range.lowerBound + item.size.x / 2, face.range.upperBound - item.size.x / 2
            )
            let place = face.place(of: sofa.position)
            guard low <= high, place > face.range.lowerBound, place < face.range.upperBound else {
                return nil
            }
            var item = item
            item.angle = face.angle
            item.position = face.point(at: min(max(place, low), high)) + face.normal * (item.size.z / 2)
            return item
        }
    }

    /// Chairs along both long sides first, then at the ends, all facing the table.
    private static func around(
        _ table: PlacedItem, _ chair: PlacedItem, _ put: (Double, Double, Double) -> PlacedItem
    ) -> [PlacedItem] {
        let (w, d) = (table.size.x, table.size.z)
        let tucked = 0.15
        func seats(along length: Double, _ place: (Double, Double) -> PlacedItem) -> [PlacedItem] {
            let count = max(Int(length / max(chair.size.x + 0.08, 0.5)), 1)
            return (0..<count).flatMap { index -> [PlacedItem] in
                let along = (Double(index) + 0.5) / Double(count) * length - length / 2
                return [place(along, 1), place(along, -1)]
            }
        }
        let sides = seats(along: w) { along, side in
            put(along, side * ((d + chair.size.z) / 2 - tucked), side > 0 ? .pi : 0)
        }
        let ends = seats(along: d) { along, side in
            put(side * ((w + chair.size.z) / 2 - tucked), along, side > 0 ? .pi / 2 : -.pi / 2)
        }
        return w >= d ? sides + ends : ends + sides
    }
}
