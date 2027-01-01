import Foundation

/// Writes uncompressed zip archives straight to disk.
///
/// Used for diagnostics and backups, and for USDZ, which requires stored entries
/// whose data starts on a 64-byte boundary.
public final class ZipWriter {
    public enum ZipError: Error, Equatable {
        case tooLarge
        case duplicateEntry(String)
        case nameTooLong(String)
        case finished
    }

    private struct Entry {
        let name: [UInt8]
        let crc: UInt32
        let size: UInt32
        let offset: UInt32
    }

    private let handle: FileHandle
    private let alignment: Int
    private var entries: [Entry] = []
    private var names: Set<String> = []
    private var offset = 0
    private var isFinished = false

    /// - Parameter alignment: byte boundary for entry data. Use 64 for USDZ.
    ///   Keep names ASCII when aligning: Info-ZIP warns about other names next to the padding field.
    public init(url: URL, alignment: Int = 1) throws {
        precondition(alignment > 0 && alignment <= 4096)
        try Data().write(to: url)
        handle = try FileHandle(forWritingTo: url)
        self.alignment = alignment
    }

    deinit { try? handle.close() }

    public func add(_ name: String, data: Data) throws {
        guard !isFinished else { throw ZipError.finished }
        let nameBytes = Array(name.utf8)
        guard nameBytes.count <= Int(UInt16.max) else { throw ZipError.nameTooLong(name) }
        guard names.insert(name).inserted else { throw ZipError.duplicateEntry(name) }
        guard entries.count < Int(UInt16.max) - 1,
            offset + data.count + nameBytes.count + 8192 < Int(UInt32.max)
        else { throw ZipError.tooLarge }

        let extra = Self.padding(
            dataStart: offset + 30 + nameBytes.count, alignment: alignment)
        let entry = Entry(
            name: nameBytes, crc: CRC32.checksum(data), size: UInt32(data.count),
            offset: UInt32(offset))

        var header = ByteBuffer()
        header.u32(0x0403_4b50)
        header.fileFields(crc: entry.crc, size: entry.size, nameLength: nameBytes.count)
        header.u16(UInt16(extra.count))
        header.bytes += nameBytes
        header.bytes += extra
        try write(Data(header.bytes))
        try write(data)
        entries.append(entry)
    }

    /// Writes the directory and closes the file. Nothing can be added afterwards.
    public func finish() throws {
        guard !isFinished else { throw ZipError.finished }
        isFinished = true
        let start = offset
        for entry in entries {
            var record = ByteBuffer()
            record.u32(0x0201_4b50)
            record.u16(3 << 8 | 20)  // made on Unix; "DOS" makes some tools re-encode names
            record.fileFields(crc: entry.crc, size: entry.size, nameLength: entry.name.count)
            record.u16(0)  // extra
            record.u16(0)  // comment
            record.u16(0)  // disk
            record.u16(0)  // internal attributes
            record.u32(0o100644 << 16)  // regular file, rw-r--r--
            record.u32(entry.offset)
            record.bytes += entry.name
            try write(Data(record.bytes))
        }
        var end = ByteBuffer()
        end.u32(0x0605_4b50)
        end.u16(0)
        end.u16(0)
        end.u16(UInt16(entries.count))
        end.u16(UInt16(entries.count))
        end.u32(UInt32(offset - start))
        end.u32(UInt32(start))
        end.u16(0)
        try write(Data(end.bytes))
        try handle.close()
    }

    private func write(_ data: Data) throws {
        try handle.write(contentsOf: data)
        offset += data.count
    }

    /// A well-formed extra field that pushes the data to the next boundary.
    static func padding(dataStart: Int, alignment: Int) -> [UInt8] {
        let gap = (alignment - dataStart % alignment) % alignment
        guard gap > 0 else { return [] }
        // An extra field needs a 4-byte header, so small gaps wrap to a later boundary.
        var length = gap
        while length < 4 { length += alignment }
        var extra = ByteBuffer()
        extra.u16(0x1986)
        extra.u16(UInt16(length - 4))
        extra.bytes += [UInt8](repeating: 0, count: length - 4)
        return extra.bytes
    }
}

private struct ByteBuffer {
    var bytes: [UInt8] = []

    mutating func u16(_ value: UInt16) {
        bytes.append(UInt8(truncatingIfNeeded: value))
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
    }

    mutating func u32(_ value: UInt32) {
        u16(UInt16(truncatingIfNeeded: value))
        u16(UInt16(truncatingIfNeeded: value >> 16))
    }

    /// The fields shared by local headers and directory records.
    mutating func fileFields(crc: UInt32, size: UInt32, nameLength: Int) {
        u16(20)  // version needed
        u16(0x0800)  // names are UTF-8
        u16(0)  // stored
        u16(0)  // time
        u16(0x21)  // 1980-01-01, so output is reproducible
        u32(crc)
        u32(size)
        u32(size)
        u16(UInt16(nameLength))
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in
            value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1
        }
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        table.withUnsafeBufferPointer { table in
            for byte in data { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        }
        return crc ^ 0xFFFF_FFFF
    }
}
