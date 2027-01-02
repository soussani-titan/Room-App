import Foundation
import SDCatalog
import SDCore

/// Something in the home that gives light.
public struct Lamp: Sendable, Equatable, Identifiable {
    /// The piece of furniture, or the room with a bulb of its own.
    public let id: UUID
    public let floor: Floor.ID
    public let room: Room.ID?
    public let position: SIMD3<Double>
    public let lumens: Double
    public let tint: Tint
    /// Lights only what is below it.
    public let shinesDown: Bool
    /// A bare bulb in a room nobody has put a lamp in yet.
    public let isStandIn: Bool
}

extension Shape {
    /// What usual bulbs for it give, in lumens, and whether all of that goes down. Nil when it is no lamp.
    var light: (lumens: Double, shinesDown: Bool)? {
        switch self {
        case .hood: (400, true)
        case .lamp(let lamp):
            switch lamp {
            case .floor, .tripod: (1000, false)
            case .arc: (900, true)
            case .table: (470, false)
            case .globe: (400, false)
            case .pendantDome: (800, true)
            case .pendantGlobe, .pendantDrum: (1100, false)
            case .bar: (1800, true)
            case .chandelier: (1800, false)
            case .ceilingDisc: (1800, true)
            case .spots: (1200, true)
            case .wall, .upDown: (400, false)
            case .cluster, .ring, .panel: (1800, false)
            case .fan: (1100, false)
            case .overPicture: (350, true)
            case .strip: (600, false)
            }
        default: nil
        }
    }
}

extension Lamp {
    /// All lamps of a home, and a bulb on the ceiling of every room without one.
    /// - Parameter glowing: rooms with other light, such as LED strips.
    public static func all(
        in building: Building, _ items: [PlacedItem], glowing: Set<Room.ID> = []
    ) -> [Lamp] {
        let lamps = ItemScene.places(of: items, in: building).compactMap { lamp(at: $0, in: building) }
        let lit = glowing.union(lamps.filter { $0.lumens > 400 }.compactMap(\.room))
        let bulbs = building.floors.flatMap { floor in
            floor.rooms.filter { !$0.type.isOutdoor && !lit.contains($0.id) }.compactMap { room -> Lamp? in
                let outline = floor.outline(of: room, .finished)
                guard outline.count > 2 else { return nil }
                let middle = PlanGeometry.labelPoint(in: outline)
                let height = floor.elevation + room.floorBuildUp + room.finishedHeight - 0.25
                // Enough for its size, as an electrician would choose.
                let lumens = min(max(floor.area(of: room) * 110, 500), 3000)
                return Lamp(
                    id: room.id, floor: floor.id, room: room.id, position: [middle.x, height, middle.y],
                    lumens: lumens, tint: Tint(0xFFE3B5), shinesDown: false, isStandIn: true)
            }
        }
        return lamps + bulbs
    }

    private static func lamp(at place: ItemPlace, in building: Building) -> Lamp? {
        let item = place.item
        guard let light = item.shape.light else { return nil }
        // Where its bulbs are.
        let bulbs = FurnitureMesher.parts(item).filter { $0.slot == .light }.flatMap(\.mesh.positions)
        guard let first = bulbs.first else { return nil }
        let low = SIMD3<Double>(bulbs.reduce(first) { pointwiseMin($0, $1) })
        let high = SIMD3<Double>(bulbs.reduce(first) { pointwiseMax($0, $1) })
        var middle = (low + high) / 2
        // Clear of what it hangs in.
        if light.shinesDown { middle.y = low.y - 0.03 }
        let flat = item.along * middle.x + item.front * middle.z
        let room = building.floors.first { $0.id == item.floor }?.room(at: item.position)
        return Lamp(
            id: item.id, floor: item.floor, room: room?.id,
            position: place.base + [flat.x, middle.y, flat.y], lumens: light.lumens,
            tint: item.finish(.light).tint, shinesDown: light.shinesDown, isStandIn: false)
    }
}
