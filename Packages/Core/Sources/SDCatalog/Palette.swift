import SDCore

/// Finishes the catalog uses, so that items go well together.
enum Palette {
    static let oak = Finish(.wood, 0xC9A67C)
    static let ash = Finish(.wood, 0xDCC6A4)
    static let walnut = Finish(.wood, 0x75503A)
    static let blackWood = Finish(.wood, 0x2E2B29)
    static let teak = Finish(.wood, 0xA8744A)

    static let white = Finish(.lacquer, 0xF1F0EC)
    static let cream = Finish(.lacquer, 0xE8E0D2)
    static let gray = Finish(.lacquer, 0x9A9C9D)
    static let graphite = Finish(.lacquer, 0x3B3E42)
    static let sage = Finish(.lacquer, 0x8C9A86)
    static let navy = Finish(.lacquer, 0x36455C)

    static let linen = Finish(.fabric, 0xD6CBB9)
    static let wool = Finish(.fabric, 0xB7B4AE)
    static let charcoal = Finish(.fabric, 0x4C4E52)
    static let forest = Finish(.fabric, 0x54665A)
    static let blue = Finish(.fabric, 0x4A5F7C)
    static let rust = Finish(.fabric, 0xB06A4C)
    static let mustard = Finish(.fabric, 0xC79A45)
    static let blush = Finish(.fabric, 0xD5AFA2)
    static let cotton = Finish(.fabric, 0xF0EDE7)
    static let cognac = Finish(.leather, 0x9A6140)
    static let blackLeather = Finish(.leather, 0x2C2B2A)

    static let black = Finish(.metal, 0x2A2B2D)
    static let steel = Finish(.metal, 0xB9BCBF)
    static let brass = Finish(.metal, 0xC1A063)
    static let whiteMetal = Finish(.lacquer, 0xEDEDEA)
    static let chrome = Finish(.chrome, 0xE2E5E8)

    static let marble = Finish(.stone, 0xE9E7E3)
    static let concrete = Finish(.stone, 0xA9A7A2)
    static let darkStone = Finish(.stone, 0x4A4846)
    static let terracotta = Finish(.stone, 0xBE7B5B)
    static let ceramic = Finish(.ceramic, 0xF6F6F4)

    static let clear = Finish(.glass, 0xCFE0E2)
    static let darkGlass = Finish(.screen, 0x17181A)
    static let mirror = Finish(.mirror, 0xE6ECEE)
    static let screen = Finish(.screen, 0x0D0E10)
    static let plastic = Finish(.plastic, 0x3A3B3D)
    static let whitePlastic = Finish(.plastic, 0xEFEFEC)
    static let green = Finish(.plant, 0x4F7A45)
    static let darkGreen = Finish(.plant, 0x3B6443)
    static let paleGreen = Finish(.plant, 0x86A37C)
    static let soil = Finish(.stone, 0x4B3A2E)
    static let warmLight = Finish(.glow, 0xFFE3B5)
    static let paper = Finish(.fabric, 0xF3EBDD)
}
