import Foundation
import Testing

@testable import SDExport

/// Undoes what `Deflate` does, following RFC 1951 and nothing else.
private struct Inflate {
    struct Broken: Error {}
    private let bytes: [UInt8]
    private var bit = 0

    static func expand(_ bytes: [UInt8]) throws -> [UInt8] {
        var inflate = Inflate(bytes: bytes)
        return try inflate.run()
    }

    private init(bytes: [UInt8]) { self.bytes = bytes }

    private mutating func take(_ count: Int) throws -> Int {
        var value = 0
        for index in 0..<count {
            guard bit / 8 < bytes.count else { throw Broken() }
            value |= Int(bytes[bit / 8] >> UInt8(bit % 8) & 1) << index
            bit += 1
        }
        return value
    }

    /// Code and length to symbol.
    private func table(_ lengths: [Int]) throws -> [Int: Int] {
        var (code, table) = (0, [Int: Int]())
        for length in 1...15 {
            for (symbol, own) in lengths.enumerated() where own == length {
                guard code < 1 << length else { throw Broken() }
                table[code << 4 | length] = symbol
                code += 1
            }
            code <<= 1
        }
        return table
    }

    private mutating func symbol(_ table: [Int: Int]) throws -> Int {
        var code = 0
        for length in 1...15 {
            code = code << 1 | (try take(1))
            if let symbol = table[code << 4 | length] { return symbol }
        }
        throw Broken()
    }

    private mutating func run() throws -> [UInt8] {
        let lengthBases = [
            3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131,
            163, 195, 227, 258,
        ]
        var out: [UInt8] = []
        var isLast = false
        while !isLast {
            isLast = try take(1) == 1
            guard try take(2) == 2 else { throw Broken() }
            let counts = (try take(5) + 257, try take(5) + 1, try take(4) + 4)
            var codeLengths = [Int](repeating: 0, count: 19)
            for place in [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15].prefix(counts.2) {
                codeLengths[place] = try take(3)
            }
            let codes = try table(codeLengths)
            var lengths: [Int] = []
            while lengths.count < counts.0 + counts.1 {
                switch try symbol(codes) {
                case 16: lengths += Array(repeating: lengths.last ?? 0, count: try take(2) + 3)
                case 17: lengths += Array(repeating: 0, count: try take(3) + 3)
                case 18: lengths += Array(repeating: 0, count: try take(7) + 11)
                case let length: lengths.append(length)
                }
            }
            let literals = try table(Array(lengths[..<counts.0]))
            let distances = try table(Array(lengths[counts.0...]))
            while true {
                let value = try symbol(literals)
                if value == 256 { break }
                if value < 256 {
                    out.append(UInt8(value))
                    continue
                }
                let extra = value < 265 || value == 285 ? 0 : (value - 261) / 4
                let length = lengthBases[value - 257] + (try take(extra))
                let code = try symbol(distances)
                let bits = max(code / 2 - 1, 0)
                let distance = (code < 2 ? code : (2 + code % 2) << bits) + 1 + (try take(bits))
                guard distance <= out.count else { throw Broken() }
                for _ in 0..<length { out.append(out[out.count - distance]) }
            }
        }
        return out
    }
}

@Test func compressedBytesComeBackTheSame() throws {
    var number: UInt64 = 7
    func random() -> Int {
        number = number &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int(number >> 40)
    }
    var samples: [[UInt8]] = [
        [], [5], [5, 5], Array("abcabcabcabcabcabd".utf8), [UInt8](repeating: 0, count: 100_000),
        (0..<200_000).map { _ in UInt8(random() & 0xff) },
        (0..<150_000).map { _ in UInt8(min(random() & 0xff, random() & 0xff, random() & 0xff) / 8) },
        (0..<70_000).map { UInt8($0 / 7 & 0xff) },
    ]
    // Uses that double each time ask for codes longer than allowed.
    samples.append((0..<22).flatMap { [UInt8](repeating: UInt8($0), count: 1 << min($0, 16)) }.shuffled())
    for sample in samples {
        let small = Deflate.compress(sample)
        #expect(try Inflate.expand(small) == sample)
        #expect(small.count <= sample.count + sample.count / 50 + 120)
    }
    #expect(Deflate.compress(samples[4]).count < 300)
}
