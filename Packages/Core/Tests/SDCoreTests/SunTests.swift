import Foundation
import SDCore
import Testing

private func sun(_ date: String, _ latitude: Double, _ longitude: Double) throws -> SunPosition {
    SunPosition(
        at: try #require(ISO8601DateFormatter().date(from: date)), latitude: latitude, longitude: longitude)
}

/// From geometry: at solar noon the altitude is 90° minus latitude plus declination.
@Test func theSunAtNoon() throws {
    // Greenwich, equinox of March 2026. The sun passes the meridian at about 12:07.
    let spring = try sun("2026-03-20T12:07:00Z", 51.48, 0)
    #expect(abs(spring.altitude - 38.5) < 0.3)
    #expect(abs(spring.azimuth - 180) < 1)
    // The tropic at the June solstice: almost straight above.
    let summer = try sun("2026-06-21T12:02:00Z", 23.44, 0)
    #expect(summer.altitude > 89)
    // South of the equator it stands in the north.
    let south = try sun("2026-06-21T02:00:00Z", -33.87, 151.2)
    #expect(south.azimuth < 15 || south.azimuth > 345)
    #expect(abs(south.altitude - 32.7) < 0.6)
}

@Test func theSunRisesInTheEast() throws {
    // At the equinox it rises everywhere at about six o'clock, sun time.
    let morning = try sun("2026-03-20T06:07:00Z", 48, 0)
    #expect(abs(morning.altitude) < 1)
    #expect(abs(morning.azimuth - 90) < 1.5)
    let evening = try sun("2026-03-20T18:07:00Z", 48, 0)
    #expect(abs(evening.azimuth - 270) < 1.5)
    #expect(try sun("2026-03-20T00:07:00Z", 48, 0).altitude < -40)
}

@Test func directionsOnThePlan() {
    // North is up, so noon comes from below and the morning from the right.
    let noon = SunPosition(azimuth: 180, altitude: 0).direction(north: -.pi / 2)
    #expect(abs(noon.z - 1) < 1e-9 && abs(noon.x) < 1e-9)
    let morning = SunPosition(azimuth: 90, altitude: 30).direction(north: -.pi / 2)
    #expect(abs(morning.x - cos(Double.pi / 6)) < 1e-9 && abs(morning.y - 0.5) < 1e-9)
}

@Test func timeZonesHaveAPlace() throws {
    let berlin = TimeZonePlaces.place(of: try #require(TimeZone(identifier: "Europe/Berlin")))
    #expect(abs(berlin.latitude - 52.5) < 0.2 && abs(berlin.longitude - 13.4) < 0.2)
    let india = TimeZonePlaces.place(of: try #require(TimeZone(identifier: "Asia/Calcutta")))
    #expect(abs(india.longitude - 88.4) < 0.2)
    let other = TimeZonePlaces.place(of: try #require(TimeZone(secondsFromGMT: -18000)))
    #expect(other.longitude == -75)
}

@Test func northSurvivesARebuild() {
    func home(_ angle: Double, site: Site?) -> Building {
        Building(
            floors: [Floor(name: "A", scanFrame: PlanFrame(origin: .zero, angle: angle))], site: site)
    }
    let result = home(0.5, site: nil).adoptingRoomDetails(from: home(0.2, site: Site(north: 1)))
    #expect(abs((result.site?.north ?? 0) - 0.7) < 1e-9)
}
