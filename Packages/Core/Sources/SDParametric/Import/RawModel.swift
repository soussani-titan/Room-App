import Foundation
import SDCatalog
import SDCore

/// A 3D model as it came out of a file: y up, the front towards z, in the file's own unit.
public struct RawModel: Sendable, Equatable {
    public struct Part: Sendable, Equatable {
        public var finish: Finish
        public var points: [SIMD3<Double>]
        /// Three corners each, counter-clockwise from the front.
        public var triangles: [UInt32]

        public init(finish: Finish, points: [SIMD3<Double>], triangles: [UInt32]) {
            self.finish = finish
            self.points = points
            self.triangles = triangles
        }
    }

    public enum ReadError: Error, Equatable {
        /// Not a 3D model, or damaged.
        case unreadable
        /// Nothing in it has a surface.
        case empty
        /// Packed in a way this app can't unpack.
        case packed(String)
        case tooLarge
    }

    public var parts: [Part]

    public init(parts: [Part]) { self.parts = parts }

    public var triangleCount: Int { parts.reduce(0) { $0 + $1.triangles.count / 3 } }
}

extension Finish.Material {
    /// What something is probably made of.
    /// - Parameters:
    ///   - name: of the material in the file.
    ///   - metallic: from 0 to 1. Nil where the file doesn't say it.
    ///   - roughness: from 0, like a mirror, to 1. Nil where the file doesn't say it.
    ///   - opacity: from 0 to 1.
    public static func guess(
        name: String, metallic: Double?, roughness: Double?, opacity: Double
    ) -> Finish.Material {
        if opacity < 0.7 { return .glass }
        let name = name.lowercased()
        let words: [(Finish.Material, [String])] = [
            (.leather, ["leather"]), (.mirror, ["mirror"]), (.chrome, ["chrome"]),
            (
                .fabric,
                ["fabric", "cloth", "velvet", "linen", "cotton", "wool", "textile", "cushion", "damask"]
            ),
            (.wood, ["wood", "oak", "walnut", "pine", "birch", "beech", "teak"]),
            (.metal, ["metal", "steel", "brass", "iron", "alumin", "gold", "copper"]),
            (.stone, ["marble", "stone", "granite", "concrete"]), (.ceramic, ["ceramic", "porcelain"]),
        ]
        for (material, parts) in words where parts.contains(where: name.contains) { return material }
        if metallic ?? 0 > 0.6 { return .metal }
        return roughness ?? 1 > 0.5 ? .fabric : .lacquer
    }
}

/// An imported model with few enough triangles and colours to be placed many times.
public struct PreparedModel: Sendable, Equatable {
    /// What a phone draws without trouble, even ten times in one home.
    public static let triangleLimit = 30_000
    /// More than anybody needs, and minutes of work.
    private static let inputLimit = 4_000_000
    /// What the colours are called inside. The largest surface comes first.
    public static let slots: [Slot] = [.body, .front, .top, .accent, .frame, .legs, .seat, .cushions]

    /// In the file's own unit, the largest surface first.
    private let parts: [RawModel.Part]
    public var triangleCount: Int { parts.reduce(0) { $0 + $1.triangles.count / 3 } }
    /// Width, height and depth in the file's own unit.
    public let extent: SIMD3<Double>

    public init(_ raw: RawModel, limit: Int = triangleLimit) throws {
        guard raw.triangleCount <= Self.inputLimit else { throw RawModel.ReadError.tooLarge }
        let (low, high) = Self.bounds(raw.parts)
        let extent = high - low
        guard extent.max() > 0, extent.max().isFinite else { throw RawModel.ReadError.empty }
        // Edges of a file's parts often don't share corners. A ten thousandth is a hair on a sofa.
        let welded = Self.grouped(raw.parts).map { Simplifier.welded($0, within: extent.max() / 10_000) }
            .filter { !$0.triangles.isEmpty }
        let count = welded.reduce(0) { $0 + $1.triangles.count / 3 }
        guard count > 0 else { throw RawModel.ReadError.empty }
        var parts = welded
        if count > limit {
            let share = Double(limit) / Double(count)
            parts = welded.map { part in
                let target = max(Int(Double(part.triangles.count / 3) * share), 12)
                return Simplifier.simplified(part, to: target)
            }
        }
        // Loose leaves and threads can't be joined. What is left then is still too much.
        guard parts.reduce(0, { $0 + $1.triangles.count / 3 }) <= limit * 3 else {
            throw RawModel.ReadError.tooLarge
        }
        self.parts = parts
        self.extent = extent
    }

    private static func bounds(_ parts: [RawModel.Part]) -> (SIMD3<Double>, SIMD3<Double>) {
        var low = SIMD3<Double>(repeating: .infinity)
        var high = -low
        for part in parts {
            for index in part.triangles where Int(index) < part.points.count {
                low = pointwiseMin(low, part.points[Int(index)])
                high = pointwiseMax(high, part.points[Int(index)])
            }
        }
        return (low, high)
    }

    /// One part for each colour, and no more parts than there are slots.
    private static func grouped(_ parts: [RawModel.Part]) -> [RawModel.Part] {
        var groups: [(part: RawModel.Part, area: Double)] = []
        for part in parts where !part.triangles.isEmpty {
            let area = Simplifier.area(part)
            // Files often have the same colour twice, one shade apart.
            if let index = groups.firstIndex(where: {
                difference($0.part.finish, part.finish) < 0.001
            }) {
                groups[index].part.append(part)
                groups[index].area += area
            } else {
                groups.append((part, area))
            }
        }
        while groups.count > slots.count {
            var best = (first: 0, second: 1, cost: Double.infinity)
            for first in groups.indices {
                for second in groups.indices where second > first {
                    let (a, b) = (groups[first], groups[second])
                    let apart = difference(a.part.finish, b.part.finish)
                    let cost = (apart + 0.001) * min(a.area, b.area)
                    if cost < best.cost { best = (first, second, cost) }
                }
            }
            let gone = groups.remove(at: best.second)
            let total = max(groups[best.first].area + gone.area, 1e-12)
            let share = gone.area / total
            if gone.area > groups[best.first].area {
                groups[best.first].part.finish.material = gone.part.finish.material
            }
            let (a, b) = (groups[best.first].part.finish.tint, gone.part.finish.tint)
            groups[best.first].part.finish.tint = Tint(
                red: a.red + (b.red - a.red) * share, green: a.green + (b.green - a.green) * share,
                blue: a.blue + (b.blue - a.blue) * share)
            groups[best.first].part.append(gone.part)
            groups[best.first].area = total
        }
        return groups.sorted { $0.area > $1.area }.map(\.part)
    }

    private static func difference(_ a: Finish, _ b: Finish) -> Double {
        let red = a.tint.red - b.tint.red
        let green = a.tint.green - b.tint.green
        let blue = a.tint.blue - b.tint.blue
        // A mirror must not turn into a wall because both are light.
        return red * red + green * green + blue * blue + (a.material == b.material ? 0 : 0.2)
    }

    // MARK: Turning

    /// How the model has to be turned to stand as it should.
    public struct Turn: Sendable, Equatable {
        /// Quarters around the vertical axis, counter-clockwise from above.
        public var around = 0
        /// Quarters towards the viewer, for models that lie on their back.
        public var forward = 0
        public init() {}

        func apply(_ point: SIMD3<Double>) -> SIMD3<Double> {
            var p = point
            for _ in 0..<((forward % 4 + 4) % 4) { p = [p.x, -p.z, p.y] }
            for _ in 0..<((around % 4 + 4) % 4) { p = [p.z, p.y, -p.x] }
            return p
        }
    }

    /// Width, height and depth after turning, in the file's own unit.
    public func extent(_ turn: Turn) -> SIMD3<Double> {
        let turned = turn.apply(extent)
        return [abs(turned.x), abs(turned.y), abs(turned.z)]
    }

    /// Metres for one of the file's units, guessed from how large furniture is. Files rarely say it.
    public var likelyScale: Double {
        switch extent.max() {
        case ..<8: 1
        case ..<800: 0.01
        default: 0.001
        }
    }

    /// The model with a size, ready to be placed.
    public func piece(
        id: UUID = UUID(), name: String, category: CatalogItem.Category, mount: CatalogItem.Mount,
        elevation: Double, turn: Turn, size: SIMD3<Double>
    ) -> OwnPiece {
        let turned = parts.map { part in
            var part = part
            part.points = part.points.map(turn.apply)
            return part
        }
        let (low, high) = Self.bounds(turned)
        let extent = pointwiseMax(high - low, SIMD3(repeating: 1e-9))
        return OwnPiece(
            id: id, name: name, category: category, mount: mount, elevation: elevation, size: size,
            parts: zip(Self.slots, turned).map { slot, part in
                .init(
                    slot: slot, finish: part.finish, points: part.points.map { ($0 - low) / extent },
                    triangles: part.triangles)
            })
    }
}

extension RawModel.Part {
    mutating func append(_ other: Self) {
        let base = UInt32(points.count)
        points += other.points
        triangles += other.triangles.map { $0 + base }
    }
}
