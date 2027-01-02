import Foundation
import SDCore
import SDDesign
import SDParametric
import SDPlan2D
import Testing

@testable import SDExport

private let home = DemoHome.apartment.makeFurnishedProject()

/// Set EXPORT_SAMPLES to a folder to keep the files and open them elsewhere.
private func keep(_ data: Data, _ name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["EXPORT_SAMPLES"] else { return }
    try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
}

/// With small pictures, unless somebody wants to look at the files.
private func makeModel() -> ExportModel {
    var model = ExportModel(home)
    if ProcessInfo.processInfo.environment["EXPORT_SAMPLES"] == nil { model.pictureDetail = 64 }
    return model
}

private func temporary(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(name)")
}

@Test func theModelHasEveryPartOnce() {
    let model = ExportModel(home)
    let furniture = model.nodes.filter { $0.group.last == "Furniture" }
    #expect(furniture.count == home.items.count { !$0.isHidden })
    #expect(model.nodes.allSatisfy { !$0.pieces.isEmpty && !$0.name.isEmpty })
    #expect(!model.nodes.contains { $0.group.last == "Ceilings" })
    var selection = ExportModel.Selection()
    selection.includesCeilings = true
    selection.includesFurniture = false
    let shell = ExportModel(home, selection)
    #expect(shell.nodes.contains { $0.group.last == "Ceilings" })
    #expect(!shell.nodes.contains { $0.group.last == "Furniture" })
}

@Test func oneRoomComesWithItsWallsAndThings() throws {
    let floor = home.building.floors[0]
    let room = try #require(floor.rooms.first { $0.name == "Bedroom" })
    var selection = ExportModel.Selection()
    selection.rooms = [room.id]
    let model = ExportModel(home, selection)
    #expect(model.nodes.count { $0.group.last == "Floors" } == 1)
    let inside = home.items.filter {
        PlanGeometry.contains(floor.outline(of: room, .centerline), $0.position)
    }
    #expect(!inside.isEmpty)
    #expect(model.nodes.count { $0.group.last == "Furniture" } == inside.count)
    // Around zero, so it lands in front of whoever opens it.
    let ground = try #require(model.nodes.first { $0.group.last == "Floors" })
    let xs = ground.pieces[0].mesh.positions.map { Double($0.x) + ground.position.x }
    #expect(abs((xs.min() ?? 1) + (xs.max() ?? 1)) < 0.01)
    selection.rooms = []
    #expect(ExportModel(home, selection).nodes.isEmpty)
}

@Test func usdzHoldsOneAlignedModel() throws {
    let url = temporary("home.usdz")
    defer { try? FileManager.default.removeItem(at: url) }
    try USDWriter.write(makeModel(), to: url)
    let data = try Data(contentsOf: url)
    try keep(data, "home.usdz")
    // The first local header is at zero: 30 bytes, the name and the padding come before the data.
    let name = Int(data[26]) | Int(data[27]) << 8
    let extra = Int(data[28]) | Int(data[29]) << 8
    #expect((30 + name + extra) % 64 == 0)
    #expect(data[30 + name + extra..<30 + name + extra + 9] == Data("#usda 1.0".utf8))
    #expect(data.count < 20_000_000)
}

@Test func patternsComeWithTheirPictures() throws {
    let model = makeModel()
    let count = model.looks.count { $0.covering != nil }
    #expect(count > 3)
    let url = temporary("home.zip")
    defer { try? FileManager.default.removeItem(at: url) }
    try USDWriter.write(model, to: url)
    let text = USDWriter.text(model)
    let pictures = try ZipReader(url: url).entries.map(\.name).filter { $0.hasSuffix(".png") }
    #expect(pictures.count == count)
    for picture in pictures { #expect(text.contains("@\(picture)@")) }
    try OBJWriter.write(model, to: url)
    try keep(Data(contentsOf: url), "home-obj.zip")
    let materials = OBJWriter.texts(model).materials
    let beside = try ZipReader(url: url).entries.map(\.name).filter { $0.hasSuffix(".png") }
    #expect(beside.count == count)
    for picture in beside { #expect(materials.contains("map_Kd \(picture)\n")) }
    // A covered wall is still one thing to pick up.
    #expect(
        model.nodes.count { $0.group.last == "Walls" }
            == home.building.floors.reduce(0) { $0 + $1.walls.count { $0.kind == .solid } })
}

@Test func usdNamesAreValid() {
    var project = home
    project.building.floors[0].name = "1. Этаж \"A\""
    let text = USDWriter.text(ExportModel(project))
    #expect(text.contains("def Xform \"_1________A_\""))
    #expect(!text.contains("nan") && !text.contains("inf,") && !text.contains("inf)"))
}

@Test func objCountsFromOne() throws {
    let model = ExportModel(home)
    let (obj, materials) = OBJWriter.texts(model)
    try keep(Data(obj.utf8), "home.obj")
    try keep(Data(materials.utf8), "home.mtl")
    let lines = obj.split(separator: "\n")
    let count = lines.count { $0.hasPrefix("v ") }
    let used = lines.filter { $0.hasPrefix("f ") }.flatMap { $0.split(separator: " ").dropFirst() }
        .compactMap { Int($0.split(separator: "/")[0]) }
    #expect(used.min() == 1)
    #expect((used.max() ?? 0) <= count)
    #expect(lines.count { $0.hasPrefix("f ") } == model.triangleCount)
    for name in lines.filter({ $0.hasPrefix("usemtl ") }).map({ $0.dropFirst(7) }) {
        #expect(materials.contains("newmtl \(name)\n"))
    }
}

@Test func glbIsWellFormed() throws {
    let data = try GLBWriter.data(makeModel())
    try keep(data, "home.glb")
    #expect(data.prefix(4) == Data("glTF".utf8))
    let length = (0..<4).reduce(0) { $0 | Int(data[8 + $1]) << (8 * $1) }
    #expect(length == data.count)
    #expect(try GLBWriter.data(ExportModel(Project(name: "Empty"))).count > 20)
}

@Test func dxfIsFullSize() throws {
    let floor = home.building.floors[0]
    var options = FloorPlan.Options(scale: 50)
    options.items = home.items
    let text = DXFWriter.dxf(FloorPlan.drawing(of: floor, options), scale: 50)
    try keep(Data(text.utf8), "plan.dxf")
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    #expect(lines.count.isMultiple(of: 2) == false)  // Pairs, and the end of the last line.
    #expect(text.utf8.allSatisfy { $0 < 128 })
    let bounds = try #require(PlanGeometry.bounds(floor.walls.flatMap { [$0.start, $0.end] }))
    let xs = stride(from: 0, to: lines.count - 1, by: 2).filter { lines[$0] == "10" }
        .compactMap { Double(lines[$0 + 1]) }
    #expect(abs((xs.max() ?? 0) - (bounds.max.x + 0.15) * 1000) < 200)
    #expect(text.contains("m\\U+00B2"))
}

@Test func pageHoldsEverything() throws {
    var project = DemoHome.house.makeFurnishedProject()
    project.name = "Anna & <b>Ben</b> {{BYTES}} </script>"
    let isForLooking = ProcessInfo.processInfo.environment["EXPORT_SAMPLES"] != nil
    let page = try HomePage.html(project, ExportPlan(.preview), pictureDetail: isForLooking ? 512 : 64)
    try keep(Data(page.utf8), "home.html")
    #expect(page.contains("<title>Anna &amp; &lt;b&gt;Ben&lt;/b&gt; {{BYTES}} &lt;/script&gt;</title>"))
    // Nothing is loaded, and nothing in the home ends a script early.
    #expect(page.components(separatedBy: "</script>").count == 4)
    #expect(!page.contains("src=\"") && !page.contains("url(") && !page.contains("fetch("))
    #expect(page.components(separatedBy: "<figure>").count == 1 + project.building.floors.count)

    func part(_ id: String) throws -> Substring {
        let start = try #require(page.range(of: "id=\"\(id)\">"))
        return page[
            start.upperBound..<(try #require(page[start.upperBound...].range(of: "</script>"))).lowerBound]
    }
    let scene = try #require(
        try JSONSerialization.jsonObject(with: Data(part("scene").utf8)) as? [String: Any])
    let bytes = try #require(Data(base64Encoded: String(part("bytes"))))
    let shapes = try #require(scene["shapes"] as? [Int])
    let pictures = try #require(scene["pictures"] as? [Int])
    #expect(bytes.count == shapes[0] + pictures.reduce(0, +))
    let meshes = try #require(scene["meshes"] as? [[Double]])
    let length = meshes.reduce(0) { sum, mesh in
        let (corners, indices) = (Int(mesh[0]), Int(mesh[1]))
        return sum + corners * (mesh[2] == 1 ? 20 : 12)
            + (corners <= 65536 ? (indices + indices % 2) * 2 : indices * 4)
    }
    #expect(length == shapes[1])
    let nodes = try #require(scene["nodes"] as? [[String: Any]])
    let used = Set(nodes.flatMap { $0["pieces"] as? [[Int]] ?? [] }.map { $0[0] })
    #expect(used == Set(meshes.indices))
    let floors = try #require(scene["floors"] as? [[String: Any]])
    for (floor, entry) in zip(project.building.floors, floors) {
        #expect((entry["rooms"] as? [Any])?.count == floor.rooms.count)
    }
    #expect(try HomePage.html(Project(name: "Empty"), ExportPlan(.preview)).contains("<title>Empty</title>"))
}
