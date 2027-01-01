import Foundation

/// Writes a PNG file without compression: larger, but exact and with nothing to depend on.
public enum PNGWriter {
    /// - Parameter pixels: red, green, blue and alpha for each pixel, multiplied by alpha.
    public static func write(width: Int, height: Int, pixels: [UInt8]) -> Data {
        precondition(pixels.count == width * height * 4)
        var rows: [UInt8] = []
        rows.reserveCapacity(height * (width * 4 + 1))
        for y in 0..<height {
            rows.append(0)
            for x in 0..<width {
                let index = (y * width + x) * 4
                let alpha = Int(pixels[index + 3])
                for channel in 0..<3 {
                    rows.append(alpha == 0 ? 0 : UInt8(min(Int(pixels[index + channel]) * 255 / alpha, 255)))
                }
                rows.append(UInt8(alpha))
            }
        }
        var data = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
        chunk("IHDR", big(UInt32(width)) + big(UInt32(height)) + [8, 6, 0, 0, 0], &data)
        chunk("IDAT", stored(rows), &data)
        chunk("IEND", [], &data)
        return data
    }

    private static func big(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24), UInt8(value >> 16 & 0xff), UInt8(value >> 8 & 0xff), UInt8(value & 0xff)]
    }

    private static func chunk(_ name: String, _ body: [UInt8], _ data: inout Data) {
        let content = Data(name.utf8) + body
        data.append(contentsOf: big(UInt32(body.count)))
        data.append(content)
        data.append(contentsOf: big(CRC32.checksum(content)))
    }

    private static func stored(_ bytes: [UInt8]) -> [UInt8] {
        var result: [UInt8] = [0x78, 0x01]
        var (a, b): (UInt32, UInt32) = (1, 0)
        for byte in bytes {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        for start in stride(from: 0, to: bytes.count, by: 65535) {
            let end = min(start + 65535, bytes.count)
            let count = UInt16(end - start)
            result.append(end == bytes.count ? 1 : 0)
            result += [UInt8(count & 0xff), UInt8(count >> 8), UInt8(~count & 0xff), UInt8(~count >> 8)]
            result += bytes[start..<end]
        }
        return result + big(b << 16 | a)
    }
}
