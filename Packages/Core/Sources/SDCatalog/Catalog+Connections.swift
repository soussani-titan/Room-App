import SDCore

extension Catalog {
    private typealias P = Palette

    private static let inside = Set(RoomType.allCases.filter { !$0.isOutdoor })

    /// A frame for inserts of the usual 71 mm grid.
    /// - Parameter middle: its usual height above the finished floor.
    private static func frame(
        _ id: String, _ name: String, _ kind: Connection, _ count: Int = 1, middle: Double, words: String,
        rooms: Set<RoomType> = inside
    ) -> CatalogItem {
        let width = Connection.module * Double(count - 1) + 0.08
        return CatalogItem(
            "point-\(id)", name, .connections, rooms, .connection(kind, count: count), [width, 0.08, 0.012],
            [.body: P.whitePlastic, .accent: P.plastic], words: words, flex: .fixed, mount: .wall,
            elevation: middle - 0.04)
    }

    /// A pipe or a cable that comes out of the wall.
    private static func outlet(
        _ id: String, _ name: String, _ kind: Connection, _ size: SIMD3<Double>, _ color: Finish,
        middle: Double, words: String, rooms: Set<RoomType> = inside
    ) -> CatalogItem {
        CatalogItem(
            "point-\(id)", name, .connections, rooms, .connection(kind, count: 1), size,
            [.body: color, .accent: P.steel], words: words, flex: .fixed, mount: .wall,
            elevation: middle - size.y / 2)
    }

    static let connections: [CatalogItem] = [
        frame("socket-1", "Socket", .socket, middle: 0.3, words: "outlet plug power electricity"),
        frame("socket-2", "Double Socket", .socket, 2, middle: 0.3, words: "outlet plug power electricity"),
        frame("socket-3", "Triple Socket", .socket, 3, middle: 0.3, words: "outlet plug power electricity"),
        frame("socket-4", "Four Sockets", .socket, 4, middle: 0.3, words: "outlet plug power electricity"),
        frame(
            "socket-outdoor", "Outdoor Socket", .socket, middle: 0.5,
            words: "outlet plug power electricity balcony", rooms: [.balcony]),
        CatalogItem(
            "point-socket-floor", "Floor Socket", .connections, [.living, .office],
            .connection(.floorSocket, count: 1), cm(12, 12, 0.5), [.body: P.steel, .accent: P.plastic],
            words: "outlet plug power electricity", flex: .fixed),
        frame(
            "cooker", "Cooker Connection", .cooker, middle: 0.3, words: "hob stove oven power electricity",
            rooms: [.kitchen]),
        frame("switch-1", "Light Switch", .lightSwitch, middle: 1.05, words: "electricity"),
        frame("switch-2", "Double Light Switch", .lightSwitch, 2, middle: 1.05, words: "electricity"),
        frame("switch-3", "Triple Light Switch", .lightSwitch, 3, middle: 1.05, words: "electricity"),
        frame("motion", "Motion Sensor", .motionSensor, middle: 1.1, words: "light detector electricity"),
        CatalogItem(
            "point-light-ceiling", "Ceiling Light Point", .connections, inside,
            .connection(.ceilingLight, count: 1), cm(8, 8, 2), [.body: P.whitePlastic, .accent: P.plastic],
            words: "lamp outlet electricity", flex: .fixed, mount: .ceiling),
        outlet(
            "light-wall", "Wall Light Point", .wallLight, cm(6, 2, 6), P.whitePlastic, middle: 1.8,
            words: "lamp outlet electricity"),
        CatalogItem(
            "point-smoke", "Smoke Alarm", .connections, [.bedroom, .kids, .hallway],
            .connection(.smokeAlarm, count: 1), cm(11, 11, 4), [.body: P.whitePlastic, .accent: P.plastic],
            words: "fire detector", flex: .fixed, mount: .ceiling),
        outlet(
            "fan", "Extractor Fan", .fan, cm(16, 4, 16), P.whitePlastic, middle: 2.2,
            words: "ventilation air", rooms: [.bathroom, .toilet, .kitchen]),
        outlet(
            "panel", "Distribution Board", .panel, cm(36, 10, 58), P.whiteMetal, middle: 1.5,
            words: "fuse box breaker electricity", rooms: [.hallway, .storage]),
        outlet(
            "charger", "Car Charger", .charger, cm(28, 14, 38), P.graphite, middle: 1.2,
            words: "ev wallbox electricity", rooms: [.storage, .balcony, .other]),
        frame("network-1", "Network Socket", .network, middle: 0.3, words: "lan ethernet internet data"),
        frame("network-2", "Double Network Socket", .network, 2, middle: 0.3, words: "lan ethernet data"),
        frame("antenna", "TV Socket", .antenna, middle: 0.3, words: "antenna satellite cable data"),
        frame(
            "intercom", "Intercom", .intercom, 2, middle: 1.45, words: "door phone bell", rooms: [.hallway]),
        frame("thermostat", "Thermostat", .thermostat, middle: 1.5, words: "heating temperature control"),
        outlet(
            "water-cold", "Cold Water", .coldWater, cm(6, 5, 6), P.waterBlue, middle: 0.55,
            words: "pipe tap plumbing", rooms: [.kitchen, .bathroom, .toilet, .laundry]),
        outlet(
            "water-hot", "Hot Water", .hotWater, cm(6, 5, 6), P.hotRed, middle: 0.55,
            words: "pipe tap plumbing", rooms: [.kitchen, .bathroom, .toilet, .laundry]),
        outlet(
            "drain", "Drain", .drain, cm(7, 5, 7), P.gray, middle: 0.45, words: "pipe waste plumbing",
            rooms: [.kitchen, .bathroom, .toilet, .laundry]),
        outlet(
            "drain-toilet", "Toilet Drain", .drain, cm(11, 5, 11), P.gray, middle: 0.22,
            words: "pipe waste plumbing", rooms: [.bathroom, .toilet]),
        CatalogItem(
            "point-drain-floor", "Floor Drain", .connections, [.bathroom, .laundry],
            .connection(.floorDrain, count: 1), cm(12, 12, 0.5), [.body: P.steel, .accent: P.plastic],
            words: "pipe waste plumbing shower", flex: .fixed),
        outlet(
            "gas", "Gas Connection", .gas, cm(6, 5, 6), P.mustardPaint, middle: 0.6, words: "pipe hob boiler",
            rooms: [.kitchen, .laundry, .storage]),
        outlet(
            "radiator", "Radiator Connection", .radiator, cm(10, 5, 5), P.whiteMetal, middle: 0.15,
            words: "heating pipe"),
        outlet(
            "cooling", "Air Conditioner Connection", .cooling, cm(12, 5, 7), P.whitePlastic, middle: 2.25,
            words: "ac pipe split"),
        CatalogItem(
            "point-floor-heating", "Underfloor Heating", .connections, inside,
            .connection(.floorHeating, count: 1), cm(200, 200, 0.5), [.body: P.hotRed],
            words: "warm zone pipe", flex: .much),
    ]
}
