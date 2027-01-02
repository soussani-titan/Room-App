import Foundation
import SDCore
import Testing

@testable import SDScan

struct NorthFinderTests {
    @Test func oneBadPlaceDoesNotTurnTheHome() throws {
        var finder = NorthFinder()
        #expect(finder.north == nil)
        // Around the place where an angle starts again.
        for step in 0..<200 { finder.add(.pi + (step.isMultiple(of: 2) ? 0.1 : -0.1)) }
        for _ in 0..<20 { finder.add(.pi + 1.2) }
        let north = try #require(finder.north)
        #expect(cos(north - .pi) > cos(0.12))
    }

    @Test func aNeedleThatTurnsAroundIsNoAnswer() {
        var finder = NorthFinder()
        for step in 0..<200 { finder.add(Double(step) / 20) }
        #expect(finder.north == nil)
    }

    @Test(arguments: [0.0, 0.7, 2.5, -1.9]) func bothSensorsGiveNorth(_ turn: Double) throws {
        // The phone is upright and its back camera looks along -z of the scan, turned by `turn`.
        // Then its right is +x, its screen looks to +z, and the camera's x points down.
        func scan(_ v: SIMD3<Double>) -> SIMD3<Double> {
            [v.x * cos(turn) - v.z * sin(turn), v.y, v.x * sin(turn) + v.z * cos(turn)]
        }
        let camera = (x: scan([0, -1, 0]), y: scan([1, 0, 0]), z: scan([0, 0, 1]))
        // The camera looks north: that is into the screen.
        let north = try #require(NorthFinder.north([0, 0, -1], down: [0, -1, 0], camera: camera))
        let ahead = scan([0, 0, -1])
        #expect(abs(cos(north) - ahead.x) < 1e-9 && abs(sin(north) - ahead.z) < 1e-9)
        // Sensors that don't agree on what is down.
        #expect(NorthFinder.north([0, 0, -1], down: [1, 0, 0], camera: camera) == nil)
    }
}
