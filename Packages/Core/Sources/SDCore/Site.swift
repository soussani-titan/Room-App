import Foundation

/// Where the home is and how it is turned.
public struct Site: Codable, Sendable, Equatable {
    /// The direction of north on the plan: radians, turning from +x towards +y.
    public var north: Double
    /// Degrees. Nil to guess it from the phone's time zone.
    public var latitude: Double?
    public var longitude: Double?

    /// North at the top of the plan, unless someone knows better.
    public init(north: Double = -.pi / 2, latitude: Double? = nil, longitude: Double? = nil) {
        self.north = north
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// A rough place for every time zone, good enough for the way of the sun. It needs no permission
/// and no connection.
public enum TimeZonePlaces {
    private static let places: [String: (latitude: Double, longitude: Double)] = table.split(separator: "\n")
        .reduce(into: [:]) { all, line in
            let parts = line.split(separator: " ")
            guard parts.count == 3, let latitude = Double(parts[1]), let longitude = Double(parts[2]) else {
                return
            }
            all[String(parts[0])] = (latitude, longitude)
        }

    public static func place(of zone: TimeZone, at date: Date = Date()) -> (
        latitude: Double, longitude: Double
    ) {
        if let place = places[zone.identifier] { return place }
        // 15 degrees for every hour.
        let standard = Double(zone.secondsFromGMT(for: date)) - zone.daylightSavingTimeOffset(for: date)
        return (45, standard / 240)
    }
}

/// Where the sun stands. Exact to about half a degree, which moves a patch of sun on the floor by
/// a few centimetres.
public struct SunPosition: Sendable, Equatable {
    /// Degrees from north, turning east.
    public let azimuth: Double
    /// Degrees above the horizon.
    public let altitude: Double

    public init(azimuth: Double, altitude: Double) {
        self.azimuth = azimuth
        self.altitude = altitude
    }

    /// From the formulas of the Astronomical Almanac for 1950 to 2050.
    public init(at date: Date, latitude: Double, longitude: Double) {
        let days = date.timeIntervalSince1970 / 86400 - 10957.5  // Since noon of 1 January 2000.
        func wrapped(_ degrees: Double) -> Double {
            let rest = degrees.truncatingRemainder(dividingBy: 360)
            return rest < 0 ? rest + 360 : rest
        }
        let radian = Double.pi / 180
        let mean = wrapped(280.46 + 0.9856474 * days)
        let anomaly = wrapped(357.528 + 0.9856003 * days) * radian
        let ecliptic = (mean + 1.915 * sin(anomaly) + 0.02 * sin(2 * anomaly)) * radian
        let tilt = (23.439 - 0.0000004 * days) * radian
        let ascension = atan2(cos(tilt) * sin(ecliptic), cos(ecliptic))
        let declination = asin(sin(tilt) * sin(ecliptic))
        let star = wrapped(280.46061837 + 360.98564736629 * days + longitude) * radian
        let hour = star - ascension
        let place = latitude * radian
        altitude =
            asin(sin(place) * sin(declination) + cos(place) * cos(declination) * cos(hour)) / radian
        azimuth = wrapped(
            atan2(-sin(hour), tan(declination) * cos(place) - sin(place) * cos(hour)) / radian)
    }

    /// The direction from the home to the sun, with y up, in the coordinates of a plan.
    public func direction(north: Double) -> SIMD3<Double> {
        let (flat, up) = (altitude * .pi / 180, north + azimuth * .pi / 180)
        return [cos(flat) * cos(up), sin(flat), cos(flat) * sin(up)]
    }
}

extension Building {
    /// How it is turned, or the usual guess.
    public var shownSite: Site { site ?? Site() }

    public func sun(at date: Date, in zone: TimeZone) -> SunPosition {
        let guess = TimeZonePlaces.place(of: zone, at: date)
        return SunPosition(
            at: date, latitude: shownSite.latitude ?? guess.latitude,
            longitude: shownSite.longitude ?? guess.longitude)
    }
}
