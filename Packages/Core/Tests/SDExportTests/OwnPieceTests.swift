import Foundation
import SDCatalog
import SDCore
import SDPlan2D
import Testing

@testable import SDExport
@testable import SDParametric

struct OwnPieceTests {
    /// A ball on a flat box: round and sharp at once.
    private func ball(_ steps: Int, _ finish: Finish = Finish(.fabric, 0x336699)) -> RawModel.Part {
        var (points, triangles): ([SIMD3<Double>], [UInt32]) = ([], [])
        for row in 0...steps {
            for column in 0...steps * 2 {
                let (up, around) = (
                    Double(row) / Double(steps) * .pi, Double(column) / Double(steps) * .pi
                )
                points.append([sin(up) * cos(around), 1 + cos(up), sin(up) * sin(around)])
            }
        }
        let width = UInt32(steps * 2 + 1)
        for row in 0..<UInt32(steps) {
            for column in 0..<UInt32(steps * 2) {
                let (a, b) = (row * width + column, (row + 1) * width + column)
                triangles += [a, a + 1, b, a + 1, b + 1, b]
            }
        }
        return .init(finish: finish, points: points, triangles: triangles)
    }

    private func area(_ meshes: [MeshData]) -> Double {
        meshes.reduce(0) { sum, mesh in
            sum
                + stride(from: 0, to: mesh.indices.count, by: 3).reduce(0) { sum, start in
                    let c = (0..<3).map { SIMD3<Double>(mesh.positions[Int(mesh.indices[start + $0])]) }
                    return sum + length(cross(c[1] - c[0], c[2] - c[0])) / 2
                }
        }
    }

    private func file(with item: CatalogItem) throws -> Data { try GLBWriter.data(ExportModel(item)) }

    @Test func manyTrianglesBecomeFewThatLookTheSame() throws {
        let raw = RawModel(parts: [ball(200)])
        #expect(raw.triangleCount == 160_000)
        let clock = ContinuousClock()
        var model: PreparedModel?
        let time = try clock.measure { model = try PreparedModel(raw, limit: 2000) }
        print("Simplified 160,000 triangles in \(time)")
        let prepared = try #require(model)
        #expect(prepared.triangleCount <= 2000 && prepared.triangleCount > 1500)
        let piece = prepared.piece(
            name: "Ball", category: .decor, mount: .floor, elevation: 0, turn: .init(), size: [2, 2, 2])
        let meshes = piece.meshes(size: [2, 2, 2])
        let mesh = try #require(meshes.first?.mesh)
        for (point, normal) in zip(mesh.positions, mesh.normals) {
            let away = SIMD3<Double>(point) - [0, 1, 0]
            #expect(abs(length(away) - 1) < 0.01)
            #expect((unit(away) * SIMD3<Double>(normal)).sum() > 0.97)
        }
        #expect(abs(area(meshes.map(\.mesh)) - 4 * .pi) < 0.1)
        #expect(abs(mesh.volume - 4 * .pi / 3) < 0.05)
        // A circle on the plan.
        #expect(piece.outline.count > 12)
        for point in piece.outline {
            #expect(abs(((point - [0.5, 0.5]) * (point - [0.5, 0.5])).sum().squareRoot() - 0.5) < 0.01)
        }
    }

    @Test func openSheetsKeepTheirEdges() throws {
        // A square of 2 x 2, cut into 5000 triangles.
        let side = 50
        var part = RawModel.Part(finish: Finish(.fabric, 0xffffff), points: [], triangles: [])
        for row in 0...side {
            for column in 0...side {
                part.points.append([Double(column) / 25, 0, Double(row) / 25])
            }
        }
        for row in 0..<UInt32(side) {
            for column in 0..<UInt32(side) {
                let (a, b) = (row * 51 + column, (row + 1) * 51 + column)
                part.triangles += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        let simple = Simplifier.simplified(part, to: 20)
        #expect(simple.triangles.count / 3 <= 20)
        #expect(abs(Simplifier.area(simple) - 4) < 1e-6)
    }

    @Test func aFileComesBackAsItWasWritten() throws {
        let sofa = try #require(Catalog.items.first { $0.name == "Two-Seat Sofa" })
        let file = try file(with: sofa)
        let raw = try GLBReader.read(file) { _ in Tint(0x808080) }
        let parts = FurnitureMesher.parts(sofa.shape, size: sofa.size)
        #expect(raw.triangleCount == parts.reduce(0) { $0 + $1.mesh.triangleCount })
        let model = try PreparedModel(raw)
        #expect(length(model.extent - sofa.size) < 0.002)
        #expect(model.likelyScale == 1)
        let piece = model.piece(
            name: "Mine", category: .seating, mount: .floor, elevation: 0, turn: .init(), size: sofa.size)
        #expect(piece.parts.contains { $0.finish.tint == sofa.finishes[.body]?.tint })
        let (old, new) = (area(parts.map(\.mesh)), area(piece.meshes(size: sofa.size).map(\.mesh)))
        #expect(abs(old - new) / old < 0.01)
    }

    @Test func aPieceIsPlacedLikeAnyOther() throws {
        let model = try PreparedModel(RawModel(parts: [ball(20), ball(8, Finish(.metal, 0x111111))]))
        var turn = PreparedModel.Turn()
        turn.around = 1
        let piece = model.piece(
            name: "Lamp", category: .lighting, mount: .surface, elevation: 0.7, turn: turn,
            size: [0.3, 0.5, 0.2])
        #expect(Catalog.item(piece.catalogID) == nil)
        Catalog.register([piece])
        defer { Catalog.forget(piece.id) }
        let item = try #require(Catalog.item(piece.catalogID))
        #expect(item.name == "Lamp" && item.size == [0.3, 0.5, 0.2] && item.mount == .surface)
        let placed = item.placed(on: UUID(), at: [1, 1])
        #expect(placed.finish(.body).tint == Tint(0x336699))
        let parts = FurnitureMesher.parts(placed)
        #expect(parts.map(\.slot) == [.body, .front])
        for part in parts {
            #expect(part.mesh.positions.allSatisfy { abs($0.x) <= 0.1501 && $0.y >= 0 && $0.y <= 0.5001 })
        }
        // Files keep it as it is.
        let copy = try JSONDecoder().decode(OwnPiece.self, from: JSONEncoder().encode(piece))
        #expect(copy.parts == piece.parts && copy.outline == piece.outline)
        #expect(copy.parts[0].triangles.count == piece.parts[0].triangleCount * 3)
    }

    @Test func materialsAreGuessed() {
        func guess(_ name: String, _ metallic: Double? = nil, _ roughness: Double? = nil) -> Finish.Material {
            .guess(name: name, metallic: metallic, roughness: roughness, opacity: 1)
        }
        #expect(guess("M_Oak_Legs") == .wood && guess("Brushed Steel", 0) == .metal)
        #expect(guess("Material.001", 1) == .metal && guess("Material.001", 0, 0.2) == .lacquer)
        #expect(guess("Material.001") == .fabric)
        #expect(Finish.Material.guess(name: "Oak", metallic: 0, roughness: 1, opacity: 0.2) == .glass)
    }

    @Test func turningMovesTheSides() throws {
        var part = ball(6)
        part.points = part.points.map { $0 * [3, 1, 0.5] }
        let model = try PreparedModel(RawModel(parts: [part]))
        #expect(length(model.extent - [6, 2, 1]) < 0.01)
        var turn = PreparedModel.Turn()
        turn.around = 1
        #expect(length(model.extent(turn) - [1, 2, 6]) < 0.01)
        turn = .init()
        turn.forward = 1
        #expect(length(model.extent(turn) - [6, 1, 2]) < 0.01)
        // What was up now points to the viewer, and the front down.
        #expect(turn.apply([0, 1, 0]) == [0, 0, 1])
        #expect(turn.apply([0, 0, 1]) == [0, -1, 0])
    }

    @Test func damagedFilesDoNotCrash() throws {
        let file = try file(with: Catalog.items[0])
        #expect(throws: RawModel.ReadError.unreadable) { try GLBReader.read(Data("glTF".utf8)) { _ in nil } }
        #expect(throws: RawModel.ReadError.unreadable) { try GLBReader.read(file.prefix(300)) { _ in nil } }
        var random = SystemRandomNumberGenerator()
        for _ in 0..<60 {
            var broken = file
            // In the description, where the numbers are that point to places.
            let end = 20 + Int(file[12]) + Int(file[13]) << 8
            for _ in 0..<4 {
                broken[Int.random(in: 20..<end, using: &random)] = UInt8.random(in: 48...57, using: &random)
            }
            _ = try? GLBReader.read(broken) { _ in nil }
        }
        #expect(throws: RawModel.ReadError.empty) { try PreparedModel(RawModel(parts: [])) }
    }

    @Test func manyColorsAreJoinedToEight() throws {
        let parts = (0..<20).map { index in
            var part = ball(4, Finish(.lacquer, UInt32(index * 12) << 16 | 0x4040))
            part.points = part.points.map { $0 + [Double(index) * 2, 0, 0] }
            return part
        }
        let model = try PreparedModel(RawModel(parts: parts))
        let piece = model.piece(
            name: "Row", category: .decor, mount: .floor, elevation: 0, turn: .init(), size: [4, 0.2, 0.2])
        #expect(piece.parts.count == 8)
        #expect(Set(piece.parts.map(\.slot)).count == 8)
        #expect(piece.parts.reduce(0) { $0 + $1.triangleCount } == model.triangleCount)
    }
}
