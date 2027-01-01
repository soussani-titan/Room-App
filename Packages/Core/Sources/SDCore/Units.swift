import Foundation

/// How lengths are shown and typed. The model always uses metres.
public enum UnitSystem: String, Codable, Sendable, CaseIterable {
    case metric, imperial

    private static let inch = 0.0254
    private static let fractions = ["", "¼", "½", "¾"]

    /// "3.45 m" or "11′ 4″".
    public func length(_ metres: Double) -> String {
        self == .metric ? "\(number(metres, 2)) m" : feet(metres)
    }

    /// For plans, where the unit is clear: "3.45" or "11′ 4″".
    public func shortLength(_ metres: Double) -> String {
        self == .metric ? number(metres, 2) : feet(metres)
    }

    /// For thicknesses: "12 cm", "1.5 cm" or "4¾″".
    public func smallLength(_ metres: Double) -> String {
        guard self == .metric else { return inches(metres) }
        let tenths = (metres * 1000).rounded() / 10
        return "\(number(tenths, tenths == tenths.rounded() ? 0 : 1)) cm"
    }

    public func area(_ squareMetres: Double) -> String {
        self == .metric
            ? "\(number(squareMetres, squareMetres < 10 ? 1 : 0)) m²"
            : "\(number(squareMetres / 0.09290304, 0)) sq ft"
    }

    private func number(_ value: Double, _ digits: Int) -> String {
        let text = String(format: "%.\(digits)f", value)
        return text.hasPrefix("-") && Double(text) == 0 ? String(text.dropFirst()) : text
    }

    /// Half inches: about as fine as a scan can honestly claim.
    private func feet(_ metres: Double) -> String {
        let halves = Int((abs(metres) / Self.inch * 2).rounded())
        let sign = metres < 0 && halves > 0 ? "-" : ""
        return "\(sign)\(halves / 24)′ \(halves % 24 / 2)\(halves % 2 == 1 ? "½" : "")″"
    }

    private func inches(_ metres: Double) -> String {
        let quarters = Int((abs(metres) / Self.inch * 4).rounded())
        let whole = quarters / 4
        let fraction = Self.fractions[quarters % 4]
        return
            "\(metres < 0 && quarters > 0 ? "-" : "")\(whole == 0 && !fraction.isEmpty ? "" : "\(whole)")\(fraction)″"
    }

    public enum Scale: Sendable {
        /// Room sizes. A bare number means metres, or centimetres when that is the only sensible reading.
        case room
        /// Thicknesses. A bare number means centimetres or inches.
        case small
    }

    /// Reads what someone typed, in either system when a unit is given. Returns metres.
    public func parse(_ text: String, _ scale: Scale) -> Double? {
        let text = text.lowercased().replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "″", with: "\"").replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "''", with: "\"").replacingOccurrences(of: "′", with: "'")
            .replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespaces)
        for (suffix, factor) in [("mm", 0.001), ("cm", 0.01), ("m", 1)] where text.hasSuffix(suffix) {
            return Self.positive(String(text.dropLast(suffix.count))).map { $0 * factor }
        }
        if text.contains("'") || text.contains("\"") || text.contains("ft") || text.contains("in") {
            return Self.feetAndInches(text)
        }
        if self == .imperial {
            let parts = text.split(separator: " ").map(String.init)
            if scale == .room, parts.count > 1 {
                return Self.feetAndInches("\(parts[0])' \(parts.dropFirst().joined(separator: " "))\"")
            }
            return Self.mixed(text).map { $0 * (scale == .room ? 12 : 1) * Self.inch }
        }
        guard let value = Self.positive(text) else { return nil }
        if scale == .small { return value / 100 }
        return value >= 1000 ? value / 1000 : value >= 50 ? value / 100 : value
    }

    private static func feetAndInches(_ text: String) -> Double? {
        let text = text.replacingOccurrences(of: "ft", with: "'").replacingOccurrences(of: "in", with: "\"")
        var rest = text[...]
        var total = 0.0
        if let mark = rest.firstIndex(of: "'") {
            guard let feet = positive(String(rest[..<mark]), orZero: true) else { return nil }
            total = feet * 12
            rest = rest[rest.index(after: mark)...]
        }
        let inches = rest.replacingOccurrences(of: "\"", with: "").trimmingCharacters(in: .whitespaces)
        if !inches.isEmpty {
            guard let value = mixed(inches, orZero: true) else { return nil }
            total += value
        }
        return total > 0 ? total * inch : nil
    }

    /// "4", "4.5", "4 1/2", "1/2" or "4½".
    private static func mixed(_ text: String, orZero: Bool = false) -> Double? {
        var text = text
        for (index, sign) in fractions.enumerated() where index > 0 {
            text = text.replacingOccurrences(of: sign, with: " \(index)/4")
        }
        var total = 0.0
        for part in text.split(separator: " ") {
            let sides = part.split(separator: "/", omittingEmptySubsequences: false)
            guard sides.count <= 2, let top = positive(String(sides[0]), orZero: true) else { return nil }
            if sides.count == 2 {
                guard let bottom = positive(String(sides[1])) else { return nil }
                total += top / bottom
            } else {
                total += top
            }
        }
        return total > 0 || orZero ? total : nil
    }

    private static func positive(_ text: String, orZero: Bool = false) -> Double? {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard let first = text.first, first.isNumber || first == "." else { return nil }
        return Double(text).flatMap { $0.isFinite && ($0 > 0 || orZero) ? $0 : nil }
    }
}
