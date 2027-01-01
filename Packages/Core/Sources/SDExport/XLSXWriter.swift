import Foundation
import SDCore

/// Writes tables as an Excel workbook with one sheet each.
public enum XLSXWriter {
    public static func write(_ tables: [Table], units: UnitSystem, to url: URL) throws {
        let zip = try ZipWriter(url: url)
        func add(_ name: String, _ lines: [String]) throws {
            let text = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n" + lines.joined()
            try zip.add(name, data: Data(text.utf8))
        }
        let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let links = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let packages = "http://schemas.openxmlformats.org/package/2006"
        let types = "application/vnd.openxmlformats-officedocument.spreadsheetml"
        let numbers = Array(1...max(tables.count, 1))

        try add(
            "[Content_Types].xml",
            [
                #"<Types xmlns="\#(packages)/content-types">"#,
                #"<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>"#,
                #"<Default Extension="xml" ContentType="application/xml"/>"#,
                #"<Override PartName="/xl/workbook.xml" ContentType="\#(types).sheet.main+xml"/>"#,
                #"<Override PartName="/xl/styles.xml" ContentType="\#(types).styles+xml"/>"#,
            ]
                + numbers.map {
                    #"<Override PartName="/xl/worksheets/sheet\#($0).xml" ContentType="\#(types).worksheet+xml"/>"#
                } + ["</Types>"])
        try add(
            "_rels/.rels",
            [
                #"<Relationships xmlns="\#(packages)/relationships">"#,
                #"<Relationship Id="rId1" Type="\#(links)/officeDocument" Target="xl/workbook.xml"/>"#,
                "</Relationships>",
            ])
        try add(
            "xl/_rels/workbook.xml.rels",
            [#"<Relationships xmlns="\#(packages)/relationships">"#]
                + numbers.map {
                    #"<Relationship Id="rId\#($0)" Type="\#(links)/worksheet" Target="worksheets/sheet\#($0).xml"/>"#
                } + [
                    #"<Relationship Id="rId\#(numbers.count + 1)" Type="\#(links)/styles" Target="styles.xml"/>"#,
                    "</Relationships>",
                ])
        var used: Set<String> = []
        let names = numbers.map { number in
            sheetName(tables.indices.contains(number - 1) ? tables[number - 1].title : "Empty", &used)
        }
        try add(
            "xl/workbook.xml",
            [#"<workbook xmlns="\#(main)" xmlns:r="\#(links)"><sheets>"#]
                + numbers.map {
                    #"<sheet name="\#(escape(names[$0 - 1]))" sheetId="\#($0)" r:id="rId\#($0)"/>"#
                } + ["</sheets></workbook>"])
        try add(
            "xl/styles.xml",
            [
                // Styles 0-3: plain, bold, two decimals, three decimals.
                #"<styleSheet xmlns="\#(main)"><numFmts count="1"><numFmt numFmtId="164" formatCode="0.000"/></numFmts>"#,
                #"<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>"#,
                #"<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>"#,
                #"<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>"#,
                #"<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>"#,
                #"<cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>"#,
                #"<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>"#,
                #"<xf numFmtId="2" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>"#,
                #"<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>"#,
                #"<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>"#,
                "</styleSheet>",
            ])
        for number in numbers {
            let plain =
                tables.indices.contains(number - 1)
                ? tables[number - 1].plain(units) : .init(headings: [], rows: [])
            try add("xl/worksheets/sheet\(number).xml", sheet(plain, main))
        }
        try zip.finish()
    }

    private static func sheet(_ plain: Table.Plain, _ main: String) -> [String] {
        var lines = [
            #"<worksheet xmlns="\#(main)"><sheetViews><sheetView workbookViewId="0">"#,
            #"<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>"#,
        ]
        if !plain.headings.isEmpty {
            lines.append("<cols>")
            for (index, heading) in plain.headings.enumerated() {
                let longest = plain.rows.map { row in
                    if case .text(let text) = row[index] { text.count } else { 8 }
                }
                let width = min(max(longest.max() ?? 0, heading.count) + 2, 50)
                lines.append(
                    #"<col min="\#(index + 1)" max="\#(index + 1)" width="\#(width)" customWidth="1"/>"#)
            }
            lines.append("</cols>")
        }
        lines.append("<sheetData>")
        let heading = plain.headings.enumerated().map { text($1, at: $0, row: 1, style: 1) }
        lines.append(#"<row r="1">\#(heading.joined())</row>"#)
        for (index, row) in plain.rows.enumerated() {
            let cells = row.enumerated().map { column, value in
                switch value {
                case .text(let string): text(string, at: column, row: index + 2, style: 0)
                case .number(let number, let digits):
                    #"<c r="\#(name(column))\#(index + 2)" s="\#(digits == 0 ? 0 : digits == 2 ? 2 : 3)"><v>\#(short(number))</v></c>"#
                case .none: ""
                }
            }
            lines.append(#"<row r="\#(index + 2)">\#(cells.joined())</row>"#)
        }
        return lines + ["</sheetData></worksheet>"]
    }

    private static func text(_ text: String, at column: Int, row: Int, style: Int) -> String {
        #"<c r="\#(name(column))\#(row)" s="\#(style)" t="inlineStr"><is><t xml:space="preserve">\#(escape(text))</t></is></c>"#
    }

    /// A, B, ... Z, AA.
    private static func name(_ column: Int) -> String {
        let letter = String(UnicodeScalar(UInt8(65 + column % 26)))
        return column < 26 ? letter : name(column / 26 - 1) + letter
    }

    private static func sheetName(_ title: String, _ used: inout Set<String>) -> String {
        let plain = String(title.map { "[]:*?/\\'".contains($0) ? " " : $0 }.prefix(28))
        var name = plain
        var number = 2
        while !used.insert(name.lowercased()).inserted {
            name = "\(plain) \(number)"
            number += 1
        }
        return name
    }

    private static func escape(_ text: String) -> String {
        text.filter { !$0.unicodeScalars.contains { $0.value < 32 } }
            .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
