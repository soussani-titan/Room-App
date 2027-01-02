import Foundation
import SDCore
import SDSolve

/// A home after more scanning: its rooms, with open spaces divided, and the furniture in them.
public struct ScannedHome: Sendable {
    /// What there was before.
    public struct Before: Sendable {
        public var home: Building
        /// Every piece in the design that is shown.
        public var items: [PlacedItem]
        /// The pieces that came from the scan, as they were placed.
        public var scannedItems: [PlacedItem]
        /// The home as it came out of the scan.
        public var built: Building?
        /// True once the user has moved, added or removed something in any design.
        public var isFurnished: Bool

        public init(
            home: Building, items: [PlacedItem] = [], scannedItems: [PlacedItem] = [],
            built: Building? = nil, isFurnished: Bool = false
        ) {
            self.home = home
            self.items = items
            self.scannedItems = scannedItems
            self.built = built
            self.isFurnished = isFurnished
        }

        /// Walls may be built again from all scans together as long as nobody has changed anything.
        /// What came from the scan can simply be placed again.
        public var isUntouched: Bool {
            home.isEmpty || !isFurnished && HomeUpdater.isUntouched(home, since: built)
        }
    }

    public private(set) var assembly: HomeAssembler.Result
    /// New pieces.
    public private(set) var furniture: [PlacedItem]
    /// Pieces from an earlier scan that these replace.
    public private(set) var replaced: [PlacedItem.ID]
    /// All pieces that came from a scan and are still there.
    public private(set) var scannedItems: [PlacedItem]
    public let isRebuilt: Bool

    /// - Parameters:
    ///   - old: the scans the home was built from.
    ///   - aligned: all scans after RoomPlan lined them up, if it did.
    ///   - north: what the compass said, in the coordinates of the scans.
    public init(
        _ before: Before, old: [ScannedRoom], new: [ScannedRoom], aligned: [ScannedRoom] = [],
        north: Double? = nil
    ) {
        let isRebuilt = before.isUntouched
        self.isRebuilt = isRebuilt
        // A space that was divided is scanned, and replaced, as a whole.
        let whole = isRebuilt ? before.home : new.reduce(before.home) { OpenAreas.join($1.id, in: $0) }
        var result = HomeUpdater().update(
            whole, isUntouched: isRebuilt, old: old, new: new, aligned: aligned)
        result.building = OpenAreas.divide(result.building, with: result.scans)
            .adoptingRoomDetails(from: before.home)
        // What the user said about north is worth more than a compass.
        if result.building.site == nil, let north,
            let frame = result.building.floors.lazy.compactMap(\.scanFrame).first
        {
            result.building.site = Site(north: north - frame.angle)
        }
        assembly = result

        let scanned = Set(before.scannedItems)
        let rooms = Set(new.map(\.id))
        let gone = before.items.filter { item in
            guard scanned.contains(item) else { return false }
            return isRebuilt || Self.room(of: item, in: before.home, among: rooms) != nil
        }
        let isGone = Set(gone.map(\.id))
        let kept = before.items.filter { !isGone.contains($0.id) }
        furniture = ScannedFurniture.items(
            from: result.scans, in: result.building, besides: before.home.isEmpty ? [] : kept)
        replaced = gone.map(\.id)
        scannedItems = kept.filter(scanned.contains) + furniture
    }

    /// The scanned room that an item stands in, if it is one of these.
    private static func room(of item: PlacedItem, in home: Building, among rooms: Set<Room.ID>) -> Room.ID? {
        guard let floor = home.floors.first(where: { $0.id == item.floor }),
            let room = floor.rooms.first(where: {
                PlanGeometry.contains(floor.outline(of: $0, .centerline), item.position)
            })
        else { return nil }
        let scanned = OpenAreas.scannedRoom(of: room.id, among: rooms)
        return rooms.contains(scanned) ? scanned : nil
    }
}
