import Foundation
import SDCore
import SDParametric

/// A picture of the home with real light: it goes around corners, comes back from walls and floors,
/// and is mirrored in what is smooth. Computed on the processor, so it looks the same everywhere.
public struct Photo: Sendable {
    /// Where it is taken from.
    public struct View: Sendable, Equatable {
        public var eye: SIMD3<Double>
        /// Radians, as in ``Walker``.
        public var heading: Double
        public var pitch: Double
        /// From bottom to top, in degrees.
        public var fieldOfView: Double

        public init(eye: SIMD3<Double>, heading: Double, pitch: Double = 0, fieldOfView: Double = 60) {
            self.eye = eye
            self.heading = heading
            self.pitch = pitch
            self.fieldOfView = fieldOfView
        }

        /// What someone sees who walks through the home.
        public init(_ walker: Walker) {
            self.init(
                eye: walker.eye, heading: walker.heading, pitch: walker.pitch,
                fieldOfView: Walker.fieldOfViewDegrees)
        }

        /// Where a photographer would stand to show a room: at one end, a little lower than usual.
        public init?(of room: Room, on floor: Floor, in project: Project) {
            guard let alone = floor.keeping([room.id]) else { return nil }
            var walker = Walker(eyeHeight: 1.4)
            walker.enter(alone, of: project.building, among: project.items)
            self.init(eye: walker.eye, heading: walker.heading, pitch: -0.06, fieldOfView: 56)
        }
    }

    public let scene: PhotoScene
    public let view: View
    public let width: Int
    public let height: Int

    public init(_ scene: PhotoScene, _ view: View, width: Int, height: Int) {
        self.scene = scene
        self.view = view
        self.width = max(width, 1)
        self.height = max(height, 1)
    }

    /// Takes the picture.
    /// - Parameters:
    ///   - passes: rays for every pixel. 8 for a first look, 32 for a good picture, 128 for the best.
    ///   - onProgress: how much is done, and now and then what it looks like so far.
    /// - Returns: nil when the task was cancelled.
    public func take(
        passes: Int, onProgress: @Sendable (Double, Negative?) async -> Void = { _, _ in }
    ) async -> Negative? {
        let film = Film(width, height)
        let level = scene.level(at: view.eye)
        let white = Float(max(level, 3) / 0.7)
        let camera = Camera(view, width, height)
        let workers = max(ProcessInfo.processInfo.activeProcessorCount, 1)
        let rows = max(height / (workers * 6), 1)
        var next = 1
        for pass in 0..<max(passes, 1) {
            await withTaskGroup(of: Void.self) { group in
                for top in stride(from: 0, to: height, by: rows) {
                    let band = top..<min(top + rows, height)
                    group.addTask { expose(film, band, pass, camera, white) }
                }
            }
            if Task.isCancelled { return nil }
            // Looks after 1, 2, 4, 8 and so on: each has half the noise of the one before the last.
            let isNext = pass + 1 == next && pass + 1 < passes
            if isNext { next *= 2 }
            let soFar = isNext ? await develop(film, camera, passes: pass + 1, level) : nil
            await onProgress(Double(pass + 1) / Double(passes), soFar)
        }
        let result = await develop(film, camera, passes: max(passes, 1), level)
        return Task.isCancelled ? nil : result
    }

    /// Takes the grain out.
    private func develop(_ film: Film, _ camera: Camera, passes: Int, _ level: Double) async -> Negative {
        let clean = await Cleaner(film: film, camera: camera, passes: passes).clean(rounds: 5)
        return Negative(film, clean, passes: passes, seen: level)
    }

    private func expose(_ film: Film, _ rows: Range<Int>, _ pass: Int, _ camera: Camera, _ white: Float) {
        withUnsafeTemporaryAllocation(of: Int32.self, capacity: 2 * TriangleTree.depth) { stack in
            guard let base = stack.baseAddress else { return }
            let tracer = Tracer(scene, white: white, stack: base)
            for y in rows {
                if Task.isCancelled { return }
                for x in 0..<width {
                    var dice = Dice(x, y, pass)
                    let place = dice.pair()
                    let way = camera.way(Float(x) + place.x, Float(y) + place.y)
                    film.add(tracer.look(camera.eye, way, &dice), at: y * width + x)
                }
            }
        }
    }
}

/// Turns pixels into directions.
struct Camera: Sendable {
    let eye: Vector
    private let forward: Vector
    private let right: Vector
    private let up: Vector
    private let middle: SIMD2<Float>
    private let scale: Float

    init(_ view: Photo.View, _ width: Int, _ height: Int) {
        eye = Vector(view.eye)
        let (flat, pitch) = (view.heading, view.pitch)
        // Like a photographer of buildings: looks straight ahead and moves the picture up or down
        // instead, so that walls stay upright.
        let isStraight = abs(pitch) < 0.45
        let tilt = isStraight ? 0 : pitch
        forward = unit(Vector(SIMD3(sin(flat) * cos(tilt), sin(tilt), -cos(flat) * cos(tilt))))
        right = Vector(SIMD3(cos(flat), 0, sin(flat)))
        up = cross(right, forward)
        scale = 2 * Float(tan(view.fieldOfView * .pi / 360)) / Float(height)
        let shift = isStraight ? Float(tan(pitch)) / scale : 0
        middle = [Float(width) / 2, Float(height) / 2 + shift]
    }

    @inline(__always) func way(_ x: Float, _ y: Float) -> Vector {
        unit(forward + right * ((x - middle.x) * scale) + up * ((middle.y - y) * scale))
    }
}

/// What the rays have brought so far, for every pixel.
final class Film: @unchecked Sendable {
    let width: Int
    let height: Int
    var count: Int { width * height }
    /// Sums. The fourth number of light and gloss is the sum of the squared brightness, of colour the
    /// distance, and of the normal how many rays ended on a surface.
    let light: UnsafeMutablePointer<SIMD4<Float>>
    let color: UnsafeMutablePointer<SIMD4<Float>>
    let gloss: UnsafeMutablePointer<SIMD4<Float>>
    let glow: UnsafeMutablePointer<SIMD4<Float>>
    let normal: UnsafeMutablePointer<SIMD4<Float>>

    init(_ width: Int, _ height: Int) {
        (self.width, self.height) = (width, height)
        func empty() -> UnsafeMutablePointer<SIMD4<Float>> {
            let pointer = UnsafeMutablePointer<SIMD4<Float>>.allocate(capacity: width * height)
            pointer.initialize(repeating: .zero, count: width * height)
            return pointer
        }
        (light, color, gloss, glow, normal) = (empty(), empty(), empty(), empty(), empty())
    }

    deinit { for pointer in [light, color, gloss, glow, normal] { pointer.deallocate() } }

    @inline(__always) func add(_ sample: Tracer.Sample, at index: Int) {
        glow[index] += SIMD4(sample.glow, 0)
        guard sample.isSurface else { return }
        let (lit, shine) = (luminance(sample.light), luminance(sample.gloss))
        light[index] += SIMD4(sample.light, lit * lit)
        gloss[index] += SIMD4(sample.gloss, shine * shine)
        color[index] += SIMD4(sample.color, sample.distance)
        normal[index] += SIMD4(sample.normal, 1)
    }
}
