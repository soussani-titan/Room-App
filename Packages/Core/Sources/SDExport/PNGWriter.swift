import Foundation

/// Writes a PNG file, with nothing to depend on.
public enum PNGWriter {
    /// - Parameter pixels: red, green, blue and alpha for each pixel, multiplied by alpha.
    public static func write(width: Int, height: Int, pixels: [UInt8]) -> Data {
        precondition(pixels.count == width * height * 4)
        let isOpaque = stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 255 }
        let channels = isOpaque ? 3 : 4
        var above = [UInt8](repeating: 0, count: width * channels)
        var rows: [UInt8] = []
        rows.reserveCapacity(height * (width * channels + 1))
        for y in 0..<height {
            var row: [UInt8] = []
            row.reserveCapacity(width * channels)
            for x in 0..<width {
                let index = (y * width + x) * 4
                if isOpaque {
                    row.append(pixels[index])
                    row.append(pixels[index + 1])
                    row.append(pixels[index + 2])
                    continue
                }
                let alpha = Int(pixels[index + 3])
                for channel in 0..<3 {
                    row.append(alpha == 0 ? 0 : UInt8(min(Int(pixels[index + channel]) * 255 / alpha, 255)))
                }
                row.append(UInt8(alpha))
            }
            rows += filtered(row, above: above, channels)
            above = row
        }
        var data = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
        chunk("IHDR", big(UInt32(width)) + big(UInt32(height)) + [8, isOpaque ? 2 : 6, 0, 0, 0], &data)
        chunk("IDAT", compressed(rows), &data)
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

    /// Differences to the pixels beside or above are smaller numbers, which take less space. Of
    /// three ways to take them, and none, the one with the smallest sum wins.
    private static func filtered(_ row: [UInt8], above: [UInt8], _ channels: Int) -> [UInt8] {
        var ways = [[UInt8]](repeating: [], count: 4)
        for way in ways.indices { ways[way].reserveCapacity(row.count + 1) }
        for (way, number) in [0, 1, 2, 4].enumerated() { ways[way].append(UInt8(number)) }
        var sums = [0, 0, 0, 0]
        for index in row.indices {
            let value = row[index]
            let (left, corner) =
                index >= channels ? (row[index - channels], above[index - channels]) : (0, 0)
            let up = above[index]
            let guess = Int(left) + Int(up) - Int(corner)
            let (a, b, c) = (abs(guess - Int(left)), abs(guess - Int(up)), abs(guess - Int(corner)))
            let best = a <= b && a <= c ? left : b <= c ? up : corner
            let results = (value, value &- left, value &- up, value &- best)
            ways[0].append(results.0)
            ways[1].append(results.1)
            ways[2].append(results.2)
            ways[3].append(results.3)
            sums[0] += min(Int(results.0), 256 - Int(results.0))
            sums[1] += min(Int(results.1), 256 - Int(results.1))
            sums[2] += min(Int(results.2), 256 - Int(results.2))
            sums[3] += min(Int(results.3), 256 - Int(results.3))
        }
        return ways[sums.indices.min { sums[$0] < sums[$1] } ?? 0]
    }

    private static func compressed(_ bytes: [UInt8]) -> [UInt8] {
        var (a, b): (UInt32, UInt32) = (1, 0)
        for byte in bytes {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return [0x78, 0x9c] + Deflate.compress(bytes) + big(b << 16 | a)
    }
}
