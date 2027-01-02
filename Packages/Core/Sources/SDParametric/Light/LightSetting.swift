import Foundation
import SDCore

/// When someone looks at the home, and how.
public struct LightSetting: Sendable, Equatable {
    public enum Lamps: Sendable, CaseIterable {
        /// On when it gets dark outside.
        case automatic, on, off
    }

    public var date: Date
    public var zone: TimeZone
    public var lamps = Lamps.automatic
    /// Steps of a camera: 1 is twice as bright.
    public var exposure = 0.0

    public static let exposures = -2.0...2.0

    public init(date: Date, zone: TimeZone = .current) {
        self.date = date
        self.zone = zone
    }

    /// Late in the morning of a day, when most homes look good.
    public static func morning(of date: Date, in zone: TimeZone = .current) -> LightSetting {
        var setting = LightSetting(date: date, zone: zone)
        setting.hour = 11
        return setting
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    /// The time of day, 0 to 24.
    public var hour: Double {
        get {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        }
        set {
            // Not midnight plus seconds: that is wrong on days when clocks change.
            let minutes = min(max(Int((newValue * 60).rounded()), 0), 24 * 60 - 1)
            date =
                calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date) ?? date
        }
    }

    public func lampsOn(_ sun: SunPosition) -> Bool {
        switch lamps {
        case .automatic: sun.altitude < 3
        case .on: true
        case .off: false
        }
    }
}

/// What a renderer needs to light the home for someone who stands in it.
///
/// Eyes get used to the dark, so everything is scaled to the room they are in. Brightness is in
/// shares of what makes a white wall white.
public struct LightScene: Sendable, Equatable {
    /// Light from all around.
    public struct Ambient: Sendable, Equatable {
        public var level: Double
        /// How much of it comes from lamps, 0 to 1.
        public var warmth: Double

        public init(level: Double, warmth: Double) {
            self.level = level
            self.warmth = warmth
        }
    }

    /// A level of 1 in lux, and so the scale for lamps in lumens.
    public static let white = Double.pi * 683

    public let colors: Sky.Colors
    public let sunDirection: SIMD3<Double>
    public let sunTint: Tint
    /// In lux as the renderer counts it.
    public let sun: Double
    public let rooms: [Room.ID: Ambient]
    public let outdoors: Ambient
    /// Lumens as the renderer counts them, for the lamps that light the room directly.
    public let lamps: [Lamp.ID: Double]
    public let lampsOn: Bool

    /// - Parameters:
    ///   - room: where the eyes are. Nil outdoors.
    ///   - limit: how many lamps can shine at a time.
    public init(
        _ light: HomeLight, _ building: Building, _ setting: LightSetting, in room: Room.ID?,
        at eye: SIMD3<Double>, limit: Int = 8
    ) {
        let north = building.shownSite.north
        let position = building.sun(at: setting.date, in: setting.zone)
        let sky = Sky(position)
        lampsOn = setting.lampsOn(position)
        let levels = light.levels(sky, north: north, lampsOn: lampsOn)
        colors = sky.colors
        sunTint = sky.sunTint
        sunDirection = position.direction(north: north)

        let here = room.map { (levels.day[$0] ?? 0) + (levels.lamps[$0] ?? 0) } ?? levels.outdoors
        // A little darker at night all the same. In a dark room one sees hardly anything.
        let seen = max(here, 3)
        let eyes = 0.62 * Self.white * pow(seen / 300, 0.12) / seen * exp2(setting.exposure)

        // Real sun is a hundred times brighter than the room. No screen shows that, and the pattern of
        // the floor would be lost.
        sun = min(sky.direct * eyes, 3.2 * Self.white * exp2(setting.exposure))

        let near = room.map(light.openTo) ?? []
        var direct: [Lamp.ID: Double] = [:]
        if lampsOn {
            let candidates = light.lamps.filter { $0.room.map(near.contains) ?? false }
            func strength(_ lamp: Lamp) -> Double {
                let way = lamp.position - eye
                return lamp.lumens / max((way * way).sum(), 1)
            }
            for lamp in candidates.sorted(by: { strength($0) > strength($1) }).prefix(limit) {
                direct[lamp.id] = lamp.lumens * eyes
            }
        }
        lamps = direct

        /// What lamps that shine themselves would add a second time.
        var twice: [Room.ID: Double] = [:]
        for lamp in light.lamps where direct[lamp.id] != nil {
            if let room = lamp.room { twice[room, default: 0] += lamp.lumens }
        }
        var ambient: [Room.ID: Ambient] = [:]
        for (id, day) in levels.day {
            let all = levels.lamps[id] ?? 0
            let bulbs = max(all - light.firstHit(twice[id] ?? 0, in: id), all * HomeLight.reflectance * 0.5)
            ambient[id] = Ambient(
                level: (day + bulbs) * eyes / Self.white, warmth: bulbs / max(day + bulbs, 1e-9))
        }
        rooms = ambient
        // Also capped, or every window would be a white hole.
        outdoors = Ambient(
            level: min(sky.diffuse * eyes / Self.white, 1.1 * exp2(setting.exposure)), warmth: 0)
    }
}
