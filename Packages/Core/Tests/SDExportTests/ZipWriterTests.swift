import Foundation
import Testing

@testable import SDExport

private func temporaryFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).zip")
}

@Test func crcMatchesTheStandardCheckValue() {
    #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
    #expect(CRC32.checksum(Data()) == 0)
}

@Test(arguments: 1...130)
func paddingAlwaysReachesTheBoundary(start: Int) {
    let extra = ZipWriter.padding(dataStart: start, alignment: 64)
    #expect((start + extra.count) % 64 == 0)
    #expect(extra.isEmpty || extra.count >= 4)
}

@Test func alignedArchivePutsEveryPayloadOnTheBoundary() throws {
    let url = temporaryFile()
    defer { try? FileManager.default.removeItem(at: url) }
    let payloads = ["a", "bb.usda", "textures/ccc.jpg"].map { ($0, Data("<\($0)>".utf8)) }
    let writer = try ZipWriter(url: url, alignment: 64)
    for (name, data) in payloads { try writer.add(name, data: data) }
    try writer.finish()
    let archive = try Data(contentsOf: url)
    for (_, data) in payloads {
        let range = try #require(archive.range(of: data))
        #expect(range.lowerBound % 64 == 0)
    }
}

@Test func misuseIsRejected() throws {
    let url = temporaryFile()
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = try ZipWriter(url: url)
    try writer.add("a", data: Data())
    #expect(throws: ZipWriter.ZipError.duplicateEntry("a")) { try writer.add("a", data: Data()) }
    try writer.finish()
    #expect(throws: ZipWriter.ZipError.finished) { try writer.add("b", data: Data()) }
}

#if os(Linux) || os(macOS)
    /// Independent check: a second implementation must read both shapes we produce.
    @Test(
        .enabled(if: FileManager.default.isExecutableFile(atPath: "/usr/bin/unzip")),
        arguments: [("комната/план.txt", 1), ("textures/oak.jpg", 64)])
    func unzipAcceptsTheArchive(name: String, alignment: Int) throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try ZipWriter(url: url, alignment: alignment)
        try writer.add("report.json", data: Data("{}".utf8))
        try writer.add(name, data: Data(repeating: 7, count: 5000))
        try writer.finish()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-tqq", url.path]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
#endif
