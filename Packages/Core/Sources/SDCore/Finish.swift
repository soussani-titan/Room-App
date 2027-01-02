import Foundation

/// A colour in sRGB. Stored as "#rrggbb".
public struct Tint: Sendable, Hashable, Codable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(_ hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
            blue: Double(hex & 0xff) / 255)
    }

    public var hex: UInt32 {
        func byte(_ value: Double) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard text.count == 7, text.first == "#", let hex = UInt32(text.dropFirst(), radix: 16) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not a colour: \(text)"))
        }
        self.init(hex)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        let digits = String(hex, radix: 16)
        try container.encode("#" + String(repeating: "0", count: 6 - digits.count) + digits)
    }
}

/// What something is made of, and its colour.
public struct Finish: Sendable, Hashable, Codable {
    public enum Material: String, Sendable, Codable, CaseIterable {
        case wood, fabric, leather, lacquer, metal, chrome, glass, mirror, ceramic, plastic, stone, plaster,
            plant
        case screen
        /// Gives off light.
        case glow
    }

    public var material: Material
    public var tint: Tint

    public init(_ material: Material, _ hex: UInt32) {
        self.material = material
        tint = Tint(hex)
    }

    public init(_ material: Material, tint: Tint) {
        self.material = material
        self.tint = tint
    }
}

/// A part of a piece of furniture that has its own finish.
public enum Slot: String, Sendable, Codable, CaseIterable, CodingKeyRepresentable {
    case body, front, top, legs, frame, seat, cushions, bedding, blanket, handles, shade, light, glass
    case screen, metal, basin, leaves, pot, accent
}
