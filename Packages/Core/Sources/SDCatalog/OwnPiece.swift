import Foundation
import SDCore
import Synchronization

/// A 3D model that someone brought along, ready to be placed like anything from the catalog.
///
/// Its surface is stored without a size, from 0 to 1 in every direction, so that it can be stretched.
public struct OwnPiece: Codable, Sendable, Equatable, Identifiable {
    /// Everything of one colour and material.
    public struct Part: Codable, Sendable, Equatable {
        public var slot: Slot
        public var finish: Finish
        /// Three numbers for each corner, little-endian, from 0 to 65535.
        private var corners: Data
        /// Three corners for each triangle, counter-clockwise from the front.
        private var faces: Data

        /// - Parameter points: from 0 to 1 in every direction: right, up and towards the front.
        public init(slot: Slot, finish: Finish, points: [SIMD3<Double>], triangles: [UInt32]) {
            self.slot = slot
            self.finish = finish
            corners = Data(capacity: points.count * 6)
            for point in points {
                for axis in 0..<3 {
                    let value = UInt16((min(max(point[axis], 0), 1) * 65535).rounded())
                    corners.append(UInt8(value & 255))
                    corners.append(UInt8(value >> 8))
                }
            }
            faces = Data(capacity: triangles.count * 4)
            for index in triangles {
                withUnsafeBytes(of: index.littleEndian) { faces.append(contentsOf: $0) }
            }
        }

        public var points: [SIMD3<Double>] {
            let bytes = [UInt8](corners)
            func value(_ place: Int) -> Double {
                Double(UInt16(bytes[place]) | UInt16(bytes[place + 1]) << 8) / 65535
            }
            return stride(from: 0, to: bytes.count - 5, by: 6).map {
                [value($0), value($0 + 2), value($0 + 4)]
            }
        }

        /// Empty when a damaged file names corners that don't exist.
        public var triangles: [UInt32] {
            let (bytes, count) = ([UInt8](faces), corners.count / 6)
            let all = stride(from: 0, to: bytes.count - 3, by: 4).map { place -> UInt32 in
                let low = UInt32(bytes[place]) | UInt32(bytes[place + 1]) << 8
                return low | UInt32(bytes[place + 2]) << 16 | UInt32(bytes[place + 3]) << 24
            }
            return all.count.isMultiple(of: 3) && all.allSatisfy { $0 < count } ? all : []
        }

        public var triangleCount: Int { faces.count / 12 }
    }

    public let id: UUID
    public var name: String
    public var category: CatalogItem.Category
    public var mount: CatalogItem.Mount
    /// Usual height of its lower edge above the floor.
    public var elevation: Double
    /// Width, height and depth in metres.
    public var size: SIMD3<Double>
    public var parts: [Part]
    public var date: Date
    /// Around it, seen from above: from the back left, 0, to the front right, 1.
    public private(set) var outline: [SIMD2<Double>]

    public init(
        id: UUID = UUID(), name: String, category: CatalogItem.Category, mount: CatalogItem.Mount = .floor,
        elevation: Double = 0, size: SIMD3<Double>, parts: [Part], date: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.mount = mount
        self.elevation = elevation
        self.size = size
        self.parts = parts
        self.date = date
        outline = Self.outline(around: parts.flatMap { $0.points.map { [$0.x, $0.z] } })
    }

    /// A rubber band around the points.
    private static func outline(around points: [SIMD2<Double>]) -> [SIMD2<Double>] {
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ points: some Sequence<SIMD2<Double>>) -> [SIMD2<Double>] {
            var chain: [SIMD2<Double>] = []
            for point in points {
                while chain.count > 1 {
                    let (a, b) = (chain[chain.count - 2], chain[chain.count - 1])
                    let turn = (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x)
                    // Half a percent more or less can't be seen on a plan.
                    if turn > 0.0005 { break }
                    chain.removeLast()
                }
                chain.append(point)
            }
            return Array(chain.dropLast())
        }
        return half(sorted) + half(sorted.reversed())
    }

    /// What placed items call it.
    public var catalogID: String { Self.catalogID(id) }
    public static func catalogID(_ id: UUID) -> String { "own-\(id.uuidString)" }

    /// The piece that a catalog ID stands for, if it is one of these.
    public static func id(_ catalogID: String) -> UUID? {
        catalogID.hasPrefix("own-") ? UUID(uuidString: String(catalogID.dropFirst(4))) : nil
    }

    public var item: CatalogItem {
        CatalogItem(
            catalogID, name, category, Set(RoomType.allCases), .own(id), size,
            Dictionary(parts.map { ($0.slot, $0.finish) }) { first, _ in first }, styles: [], words: "own my",
            flex: .much, mount: mount, elevation: elevation)
    }
}

extension Catalog {
    private static let own = Mutex<[UUID: OwnPiece]>([:])

    /// Makes pieces known, so that they can be placed and drawn.
    public static func register(_ pieces: [OwnPiece]) {
        own.withLock { known in
            for piece in pieces { known[piece.id] = piece }
        }
    }

    public static func forget(_ id: OwnPiece.ID) { own.withLock { $0[id] = nil } }

    public static func ownPiece(_ id: OwnPiece.ID) -> OwnPiece? { own.withLock { $0[id] } }

    /// Newest first.
    public static var ownPieces: [OwnPiece] {
        own.withLock { Array($0.values) }.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }
}
