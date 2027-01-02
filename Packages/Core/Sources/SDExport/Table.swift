import Foundation
import SDCore

/// A list with columns, for PDF, CSV and spreadsheets alike.
public struct Table: Sendable, Equatable {
    public enum Cell: Sendable, Equatable {
        case text(String)
        case count(Int)
        /// Metres.
        case length(Double)
        /// Metres of something made to measure, where millimetres count.
        case exact(Double)
        /// Square metres.
        case area(Double)
        /// Anything else, with its unit beside it.
        case number(Double)
        /// Its currency is in the heading.
        case money(Double)
        /// An address, short on paper.
        case link(String)
        case none
    }

    public enum Kind: Sendable { case text, count, length, area, number, money }

    public struct Column: Sendable, Equatable {
        public var title: String
        public var kind: Kind
        /// Its share of the width of a page.
        public var width: Double

        init(_ title: String, _ kind: Kind = .text, width: Double = 1) {
            self.title = title
            self.kind = kind
            self.width = width
        }
    }

    /// Rows that belong together, such as those of one room.
    public struct Section: Sendable, Equatable {
        public var title: String?
        public var rows: [[Cell]]
    }

    public var title: String
    /// What the sections are, for a heading.
    public var sectionKind = "Room"
    public var columns: [Column]
    public var sections: [Section]
    /// The last row, in bold.
    public var total: [Cell]?

    public var isEmpty: Bool { sections.allSatisfy(\.rows.isEmpty) }
}

// MARK: - As plain values

extension Table {
    /// Where numbers must be numbers: with the unit in the heading, and every section as a column.
    struct Plain {
        enum Value: Equatable {
            case text(String)
            case number(Double, digits: Int)
            case none
        }
        var headings: [String]
        var rows: [[Value]]
    }

    func plain(_ units: UnitSystem) -> Plain {
        let (metre, squareMetre) = units == .metric ? (1, 1) : (1 / 0.3048, 1 / 0.09290304)
        let hasSections = sections.contains { $0.title != nil }
        var headings = columns.map { column in
            switch column.kind {
            case .text, .count, .number, .money: column.title
            case .length: "\(column.title) (\(units == .metric ? "m" : "ft"))"
            case .area: "\(column.title) (\(units == .metric ? "m²" : "sq ft"))"
            }
        }
        if hasSections { headings.insert(sectionKind, at: 0) }
        let rows = sections.flatMap { section in
            section.rows.map { row -> [Plain.Value] in
                let values = row.map { cell -> Plain.Value in
                    switch cell {
                    case .text(let text): .text(text)
                    case .count(let count): .number(Double(count), digits: 0)
                    case .length(let length), .exact(let length): .number(length * metre, digits: 3)
                    case .area(let area): .number(area * squareMetre, digits: 2)
                    case .number(let number): .number(number, digits: number == number.rounded() ? 0 : 2)
                    case .money(let money): .number(money, digits: 2)
                    case .link(let link): .text(link)
                    case .none: .none
                    }
                }
                return hasSections ? [.text(section.title ?? "")] + values : values
            }
        }
        return Plain(headings: headings, rows: rows)
    }

    static func string(_ cell: Cell, _ units: UnitSystem) -> String {
        switch cell {
        case .text(let text): text
        case .count(let count): "\(count)"
        case .length(let length): units.length(length)
        case .exact(let length): units.smallLength(length)
        case .area(let area): units.area(area)
        case .number(let number): ShoppingList.number(number)
        case .money(let money): String(format: "%.2f", money)
        case .link(let link):
            (URL(string: link)?.host() ?? link).replacingOccurrences(of: "www.", with: "")
        case .none: ""
        }
    }
}

// MARK: - CSV

public enum CSVWriter {
    /// Comma separated, with a mark at the start that makes Excel read it as UTF-8.
    public static func csv(_ table: Table, units: UnitSystem) -> String {
        let plain = table.plain(units)
        let lines = [plain.headings.map(quoted)] + plain.rows.map { $0.map(field) }
        return "\u{feff}" + lines.map { $0.joined(separator: ",") + "\r\n" }.joined()
    }

    private static func field(_ value: Table.Plain.Value) -> String {
        switch value {
        case .text(let text): quoted(text)
        case .number(let number, let digits): String(format: "%.\(digits)f", number)
        case .none: ""
        }
    }

    private static func quoted(_ text: String) -> String {
        // A name like "=1+1" must stay a name when a spreadsheet opens it.
        let text = text.first.map { "=+-@\t\r".contains($0) } == true ? "'" + text : text
        guard text.contains(where: { ",\"\n\r".contains($0) || $0 == "\r\n" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
