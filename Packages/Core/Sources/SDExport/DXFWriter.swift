import Foundation
import SDCore
import SDPlan2D

/// Writes a drawing as DXF R12, which every CAD program reads. Full size, in millimetres.
public enum DXFWriter {
    /// - Parameter scale: the points per metre the drawing was made for. Sets the size of text.
    public static func dxf(_ drawing: Drawing, scale: Double) -> String {
        var codes: [(Int, String)] = []
        func put(_ code: Int, _ value: String) { codes.append((code, value)) }
        func put(_ code: Int, _ value: Double) { put(code, short(value, digits: 1000)) }
        /// CAD counts up the page.
        func put(_ point: PlanPoint, at code: Int = 10) {
            put(code, point.x * 1000)
            put(code + 10, -point.y * 1000)
            put(code + 20, 0)
        }
        func start(_ kind: String, _ layer: Drawing.Layer, _ stroke: Drawing.Stroke? = nil) {
            put(0, kind)
            put(8, name(layer))
            if let stroke, !stroke.dash.isEmpty { put(6, "DASHED") }
        }

        let points = drawing.points
        let bounds = PlanGeometry.bounds(points) ?? (.zero, .zero)
        put(0, "SECTION")
        put(2, "HEADER")
        put(9, "$ACADVER")
        put(1, "AC1009")
        put(9, "$EXTMIN")
        put([bounds.min.x, bounds.max.y])
        put(9, "$EXTMAX")
        put([bounds.max.x, bounds.min.y])
        put(0, "ENDSEC")

        put(0, "SECTION")
        put(2, "TABLES")
        put(0, "TABLE")
        put(2, "LTYPE")
        put(70, "2")
        for (name, pattern) in [("CONTINUOUS", []), ("DASHED", [100.0, -60])] {
            put(0, "LTYPE")
            put(2, name)
            put(70, "0")
            put(3, name)
            put(72, "65")
            put(73, "\(pattern.count)")
            put(40, pattern.reduce(0) { $0 + abs($1) })
            for length in pattern { put(49, length) }
        }
        put(0, "ENDTAB")
        put(0, "TABLE")
        put(2, "LAYER")
        put(70, "\(Drawing.Layer.allCases.count)")
        for layer in Drawing.Layer.allCases {
            put(0, "LAYER")
            put(2, name(layer))
            put(70, "0")
            put(62, "\(color(layer))")
            put(6, "CONTINUOUS")
        }
        put(0, "ENDTAB")
        put(0, "ENDSEC")

        put(0, "SECTION")
        put(2, "ENTITIES")
        for item in drawing.items {
            switch item.shape {
            case .polygon(let corners, let fill, let stroke):
                // R12 has no fills, so walls and plaster become outlines.
                guard stroke != nil || fill == .wall || fill == .finish, corners.count > 2 else { continue }
                start("POLYLINE", item.layer, stroke)
                put(66, "1")
                put(.zero)
                put(70, "1")
                for corner in corners {
                    start("VERTEX", item.layer)
                    put(corner)
                }
                start("SEQEND", item.layer)
            case .line(let a, let b, let stroke):
                start("LINE", item.layer, stroke)
                put(a)
                put(b, at: 11)
            case .arc(let center, let radius, let from, let to, let stroke):
                start("ARC", item.layer, stroke)
                put(center)
                put(40, radius * 1000)
                // Counter-clockwise, which is the other way around when y points up.
                func degrees(_ angle: Double) -> Double {
                    let value = (-angle * 180 / .pi).truncatingRemainder(dividingBy: 360)
                    return value < 0 ? value + 360 : value
                }
                put(50, degrees(max(from, to)))
                put(51, degrees(min(from, to)))
            case .dot(let center, let radius, _):
                start("CIRCLE", item.layer)
                put(center)
                put(40, radius / scale * 1000)
            case .text(let text):
                let place = text.position + text.offset / scale
                start("TEXT", item.layer)
                put(place)
                // Letters are about 0.7 times as high as the size of their font.
                put(40, text.size * 0.7 / scale * 1000)
                put(1, escape(text.string))
                if text.angle != 0 { put(50, -text.angle * 180 / .pi) }
                put(72, text.alignment == .leading ? "0" : text.alignment == .center ? "1" : "2")
                put(place, at: 11)
                put(73, "2")
            }
        }
        put(0, "ENDSEC")
        put(0, "EOF")
        return codes.map { "\($0.0)\n\($0.1)\n" }.joined()
    }

    private static func name(_ layer: Drawing.Layer) -> String { layer.rawValue.uppercased() }

    /// CAD's numbered colours. 7 is black on white and white on black.
    private static func color(_ layer: Drawing.Layer) -> Int {
        switch layer {
        case .walls, .labels: 7
        case .rooms, .finishes: 9
        case .openings: 5
        case .furniture: 8
        case .dimensions: 3
        case .ceilings: 6
        case .connections: 30
        case .marks: 1
        }
    }

    private static func escape(_ text: String) -> String {
        text.unicodeScalars.map { scalar in
            if scalar.value < 32 { return " " }
            if scalar.isASCII { return scalar == "%" ? "%%%" : String(scalar) }
            let hex = String(scalar.value, radix: 16, uppercase: true)
            return "\\U+" + String(repeating: "0", count: max(4 - hex.count, 0)) + hex
        }.joined()
    }
}
