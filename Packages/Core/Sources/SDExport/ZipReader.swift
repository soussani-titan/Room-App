import Foundation

/// Reads uncompressed zip archives, such as the ones `ZipWriter` makes.
///
/// Backups can come from anywhere, so every offset, size and checksum is checked.
public struct ZipReader {
    public enum ReadError: Error, Equatable {
        case notAnArchive
        case damaged(String)
        case compressed(String)
    }

    public struct Entry: Sendable, Equatable {
        public let name: String
        fileprivate let crc: UInt32
        fileprivate let size: Int
        fileprivate let offset: Int
    }

    public let entries: [Entry]
    private let data: Data

    public init(url: URL) throws { try self.init(data: Data(contentsOf: url, options: .mappedIfSafe)) }

    public init(data: Data) throws {
        self.data = data.startIndex == 0 ? data : Data(data)
        entries = try Self.directory(self.data)
    }

    public func contents(of entry: Entry) throws -> Data {
        guard Self.u32(data, entry.offset) == 0x0403_4b50,
            let nameLength = Self.u16(data, entry.offset + 26),
            let extraLength = Self.u16(data, entry.offset + 28)
        else { throw ReadError.damaged(entry.name) }
        let start = entry.offset + 30 + nameLength + extraLength
        guard start + entry.size <= data.count else { throw ReadError.damaged(entry.name) }
        let contents = data.subdata(in: start..<start + entry.size)
        guard CRC32.checksum(contents) == entry.crc else { throw ReadError.damaged(entry.name) }
        return contents
    }

    private static func directory(_ data: Data) throws -> [Entry] {
        // The end record is 22 bytes plus an optional comment of up to 65,535.
        let earliest = max(0, data.count - 22 - 65_535)
        guard data.count >= 22,
            let end = stride(from: data.count - 22, through: earliest, by: -1)
                .first(where: { u32(data, $0) == 0x0605_4b50 }),
            let count = u16(data, end + 10), var position = u32(data, end + 16).map(Int.init)
        else { throw ReadError.notAnArchive }
        var entries: [Entry] = []
        for _ in 0..<count {
            guard u32(data, position) == 0x0201_4b50, let method = u16(data, position + 10),
                let crc = u32(data, position + 16), let size = u32(data, position + 24),
                let nameLength = u16(data, position + 28), let extraLength = u16(data, position + 30),
                let commentLength = u16(data, position + 32), let offset = u32(data, position + 42),
                position + 46 + nameLength <= data.count,
                let name = String(
                    data: data.subdata(in: position + 46..<position + 46 + nameLength), encoding: .utf8)
            else { throw ReadError.damaged("directory") }
            guard method == 0 else { throw ReadError.compressed(name) }
            entries.append(Entry(name: name, crc: crc, size: Int(size), offset: Int(offset)))
            position += 46 + nameLength + extraLength + commentLength
        }
        return entries
    }

    private static func u16(_ data: Data, _ offset: Int) -> Int? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        return Int(data[offset]) | Int(data[offset + 1]) << 8
    }

    private static func u32(_ data: Data, _ offset: Int) -> UInt32? {
        guard let low = u16(data, offset), let high = u16(data, offset + 2) else { return nil }
        return UInt32(low) | UInt32(high) << 16
    }
}
