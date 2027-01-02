import SDCore

/// Where a wire or a pipe ends, for the people who install them.
public enum Connection: String, Sendable, Hashable, CaseIterable {
    case socket, cooker, floorSocket, lightSwitch, motionSensor, thermostat
    case ceilingLight, wallLight, smokeAlarm, fan, panel, charger
    case network, antenna, intercom
    case coldWater, hotWater, drain, floorDrain
    case gas, radiator, floorHeating, cooling

    /// Who installs it.
    public enum Trade: String, Sendable, Hashable, CaseIterable {
        case electricity, network, water, gas, heating

        public var name: String {
            switch self {
            case .electricity: "Electricity"
            case .network: "Network and TV"
            case .water: "Water and Drains"
            case .gas: "Gas"
            case .heating: "Heating and Cooling"
            }
        }
    }

    public var trade: Trade {
        switch self {
        case .socket, .cooker, .floorSocket, .lightSwitch, .motionSensor, .ceilingLight, .wallLight,
            .smokeAlarm, .fan, .panel, .charger:
            .electricity
        case .network, .antenna, .intercom: .network
        case .coldWater, .hotWater, .drain, .floorDrain: .water
        case .gas: .gas
        case .thermostat, .radiator, .floorHeating, .cooling: .heating
        }
    }

    /// Carries mains voltage, so it has to stay away from tubs and showers.
    public var isLive: Bool {
        switch self {
        case .socket, .cooker, .floorSocket, .lightSwitch, .motionSensor, .panel, .charger, .thermostat: true
        default: false
        }
    }

    /// What is written in its symbol. Nil for those with a shape of their own.
    public var letters: String? {
        switch self {
        case .socket, .floorSocket, .lightSwitch, .ceilingLight, .wallLight, .panel, .drain, .floorDrain,
            .floorHeating:
            nil
        case .cooker: "C"
        case .motionSensor: "M"
        case .thermostat: "T"
        case .smokeAlarm: "S"
        case .fan: "F"
        case .charger: "EV"
        case .network: "N"
        case .antenna: "TV"
        case .intercom: "I"
        case .coldWater: "CW"
        case .hotWater: "HW"
        case .gas: "G"
        case .radiator: "R"
        case .cooling: "AC"
        }
    }

    /// Distance between the middles of two inserts in one frame.
    static let module = 0.071
}

extension CatalogItem {
    public var connection: Connection? { if case .connection(let kind, _) = shape { kind } else { nil } }
    public var isConnection: Bool { connection != nil }
    /// How many sockets or switches share one frame.
    public var gangs: Int { if case .connection(_, let count) = shape { count } else { 1 } }
}

extension PlacedItem {
    public var connection: Connection? { catalogItem?.connection }
    /// A wire or a pipe, and not a piece of furniture.
    public var isConnection: Bool { connection != nil }
    /// The middle above the finished floor. Installers measure to this.
    public var middleHeight: Double { elevation + size.y / 2 }
}

extension [PlacedItem] {
    public var furniture: [PlacedItem] { filter { !$0.isConnection } }
    public var connections: [PlacedItem] { filter(\.isConnection) }
}
