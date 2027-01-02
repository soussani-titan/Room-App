/// The compression of PNG and zip files (RFC 1951), small enough to have no dependency.
struct Deflate {
    /// A raw deflate stream.
    static func compress(_ bytes: [UInt8]) -> [UInt8] {
        var deflate = Deflate(bytes)
        deflate.run()
        return deflate.out
    }

    private let bytes: [UInt8]
    private var out: [UInt8] = []
    private var pending: UInt64 = 0
    private var pendingCount = 0
    /// Literals as they are, repeats as length << 16 | distance.
    private var symbols: [UInt32] = []

    private init(_ bytes: [UInt8]) { self.bytes = bytes }

    private static let blockSize = 60_000
    private static let window = 32_768

    private mutating func run() {
        symbols.reserveCapacity(Self.blockSize)
        let hashBits = 15
        var heads = [Int32](repeating: -1, count: 1 << hashBits)
        var previous = [Int32](repeating: -1, count: Self.window)
        let count = bytes.count
        bytes.withUnsafeBufferPointer { bytes in
            func hash(_ at: Int) -> Int {
                let value = UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16
                return Int((value &* 0x9E37_79B1) >> UInt32(32 - hashBits))
            }
            func remember(_ at: Int) {
                guard at + 2 < count else { return }
                let key = hash(at)
                previous[at & (Self.window - 1)] = heads[key]
                heads[key] = Int32(at)
            }
            var at = 0
            while at < count {
                var (length, distance) = (0, 0)
                if at + 2 < count {
                    var candidate = Int(heads[hash(at)])
                    var tries = 12
                    let most = min(258, count - at)
                    while candidate >= 0, at - candidate <= Self.window - 1, tries > 0 {
                        var same = 0
                        while same < most, bytes[candidate + same] == bytes[at + same] { same += 1 }
                        if same > length { (length, distance) = (same, at - candidate) }
                        if length == most { break }
                        let next = Int(previous[candidate & (Self.window - 1)])
                        guard next < candidate else { break }
                        candidate = next
                        tries -= 1
                    }
                }
                // Three bytes from far away cost more than the bytes themselves.
                if length > 3 || (length == 3 && distance < 4096) {
                    symbols.append(UInt32(length) << 16 | UInt32(distance))
                    for step in 0..<length { remember(at + step) }
                    at += length
                } else {
                    symbols.append(UInt32(bytes[at]))
                    remember(at)
                    at += 1
                }
                if symbols.count == Self.blockSize { writeBlock(isLast: at == count) }
            }
        }
        if !symbols.isEmpty || bytes.isEmpty { writeBlock(isLast: true) }
        if pendingCount > 0 { out.append(UInt8(pending & 0xff)) }
    }

    // MARK: Writing

    private mutating func put(_ value: Int, _ count: Int) {
        pending |= UInt64(value) << UInt64(pendingCount)
        pendingCount += count
        while pendingCount >= 8 {
            out.append(UInt8(pending & 0xff))
            pending >>= 8
            pendingCount -= 8
        }
    }

    private static func lengthCode(_ length: Int) -> (code: Int, bits: Int, rest: Int) {
        if length == 258 { return (285, 0, 0) }
        let value = length - 3
        if value < 8 { return (257 + value, 0, 0) }
        let bits = value.bitWidth - value.leadingZeroBitCount - 3
        return (257 + 4 * bits + (value >> bits), bits, value & ((1 << bits) - 1))
    }

    private static func distanceCode(_ distance: Int) -> (code: Int, bits: Int, rest: Int) {
        let value = distance - 1
        if value < 4 { return (value, 0, 0) }
        let bits = value.bitWidth - value.leadingZeroBitCount - 2
        return (2 * bits + (value >> bits), bits, value & ((1 << bits) - 1))
    }

    private mutating func writeBlock(isLast: Bool) {
        var literals = [Int](repeating: 0, count: 286)
        var distances = [Int](repeating: 0, count: 30)
        literals[256] = 1
        for symbol in symbols {
            if symbol < 256 {
                literals[Int(symbol)] += 1
            } else {
                literals[Self.lengthCode(Int(symbol >> 16)).code] += 1
                distances[Self.distanceCode(Int(symbol & 0xffff)).code] += 1
            }
        }
        // Some readers want two codes even where none is used.
        if distances.count(where: { $0 > 0 }) < 2 { for index in 0..<2 { distances[index] += 1 } }
        let (literal, distance) = (Codes(literals, limit: 15), Codes(distances, limit: 15))

        // The lengths of all codes, themselves compressed. Repeats: 16 = the one before, 17 and 18 = zeros.
        let literalCount = max((literal.lengths.lastIndex { $0 > 0 } ?? 256) + 1, 257)
        let distanceCount = (distance.lengths.lastIndex { $0 > 0 } ?? 0) + 1
        let lengths = Array(literal.lengths[..<literalCount] + distance.lengths[..<distanceCount])
        var steps: [(code: Int, rest: Int, bits: Int)] = []
        var index = 0
        while index < lengths.count {
            let value = lengths[index]
            var run = 1
            while index + run < lengths.count, lengths[index + run] == value { run += 1 }
            if value == 0, run >= 3 {
                run = min(run, 138)
                steps.append(run < 11 ? (17, run - 3, 3) : (18, run - 11, 7))
            } else if value != 0, run >= 4 {
                run = min(run, 7)
                steps.append((value, 0, 0))
                steps.append((16, run - 4, 2))
            } else {
                run = 1
                steps.append((value, 0, 0))
            }
            index += run
        }
        var uses = [Int](repeating: 0, count: 19)
        for step in steps { uses[step.code] += 1 }
        if uses.count(where: { $0 > 0 }) < 2 { uses[uses[0] == 0 ? 0 : 1] += 1 }
        let code = Codes(uses, limit: 7)
        let order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
        let codeCount = max((order.lastIndex { code.lengths[$0] > 0 } ?? 3) + 1, 4)

        put(isLast ? 1 : 0, 1)
        put(2, 2)
        put(literalCount - 257, 5)
        put(distanceCount - 1, 5)
        put(codeCount - 4, 4)
        for place in order[..<codeCount] { put(code.lengths[place], 3) }
        for step in steps {
            put(code.values[step.code], code.lengths[step.code])
            if step.bits > 0 { put(step.rest, step.bits) }
        }
        for symbol in symbols {
            if symbol < 256 {
                put(literal.values[Int(symbol)], literal.lengths[Int(symbol)])
                continue
            }
            let long = Self.lengthCode(Int(symbol >> 16))
            put(literal.values[long.code], literal.lengths[long.code])
            put(long.rest, long.bits)
            let far = Self.distanceCode(Int(symbol & 0xffff))
            put(distance.values[far.code], distance.lengths[far.code])
            put(far.rest, far.bits)
        }
        put(literal.values[256], literal.lengths[256])
        symbols.removeAll(keepingCapacity: true)
    }
}

/// Huffman codes: the more often something is used, the shorter.
private struct Codes {
    private(set) var lengths: [Int]
    /// Ready to write, with the first bit lowest.
    private(set) var values: [Int]

    init(_ uses: [Int], limit: Int) {
        var uses = uses
        lengths = Self.lengths(uses)
        while let longest = lengths.max(), longest > limit {
            // Rare things become less rare until every code is short enough.
            uses = uses.map { $0 == 0 ? 0 : $0 / 4 + 1 }
            lengths = Self.lengths(uses)
        }
        var next = [Int](repeating: 0, count: limit + 2)
        var code = 0
        for length in 1...limit {
            code = (code + (length == 1 ? 0 : lengths.count { $0 == length - 1 })) << 1
            next[length] = code
        }
        values = lengths.map { length in
            guard length > 0 else { return 0 }
            defer { next[length] += 1 }
            return (0..<length).reduce(0) { $0 | (next[length] >> $1 & 1) << (length - 1 - $1) }
        }
    }

    private static func lengths(_ uses: [Int]) -> [Int] {
        var lengths = [Int](repeating: 0, count: uses.count)
        // Leaves from rare to common. Joined pairs come out in the same order.
        let leaves = uses.indices.filter { uses[$0] > 0 }.sorted { (uses[$0], $0) < (uses[$1], $1) }
        guard leaves.count > 1 else {
            for leaf in leaves { lengths[leaf] = 1 }
            return lengths
        }
        var weights = leaves.map { uses[$0] }
        var parents = [Int](repeating: -1, count: leaves.count)
        var (leaf, pair) = (0, leaves.count)
        for _ in 1..<leaves.count {
            var sum = 0
            for _ in 0..<2 {
                let takesLeaf =
                    leaf < leaves.count && (pair >= weights.count || weights[leaf] <= weights[pair])
                let index = takesLeaf ? leaf : pair
                if takesLeaf { leaf += 1 } else { pair += 1 }
                sum += weights[index]
                parents[index] = weights.count
            }
            weights.append(sum)
            parents.append(-1)
        }
        var depths = [Int](repeating: 0, count: weights.count)
        for index in weights.indices.reversed() where parents[index] >= 0 {
            depths[index] = depths[parents[index]] + 1
            if index < leaves.count { lengths[leaves[index]] = depths[index] }
        }
        return lengths
    }
}
