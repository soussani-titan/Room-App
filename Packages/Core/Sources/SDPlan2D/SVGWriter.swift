import Foundation
import SDCore

/// Writes a drawing as SVG.
public enum SVGWriter {
    /// - Parameters:
    ///   - scale: points per metre.
    ///   - frame: the part to show. Nil for all of it with some space around.
    public static func svg(
        _ drawing: Drawing, scale: Double, frame: (min: PlanPoint, max: PlanPoint)? = nil
    ) -> String {
        let bounds = frame ?? PlanGeometry.bounds(drawing.points) ?? (.zero, .zero)
        let margin = frame == nil ? 20.0 : 0
        let size = (bounds.max - bounds.min) * scale + PlanPoint(repeating: 2 * margin)
        func place(_ point: PlanPoint) -> PlanPoint {
            (point - bounds.min) * scale + PlanPoint(repeating: margin)
        }
        func pair(_ point: PlanPoint) -> String { "\(number(point.x)),\(number(point.y))" }

        var lines = [
            #"<svg xmlns="http://www.w3.org/2000/svg" width="\#(number(size.x))" height="\#(number(size.y))" viewBox="0 0 \#(number(size.x)) \#(number(size.y))" font-family="Helvetica, Arial, sans-serif">"#,
            ##"<rect width="100%" height="100%" fill="#ffffff"/>"##,
        ]
        for layer in Drawing.Layer.allCases {
            let items = drawing.items.filter { $0.layer == layer }
            guard !items.isEmpty else { continue }
            lines.append(#"<g id="\#(layer.rawValue)">"#)
            for item in items {
                switch item.shape {
                case .polygon(let corners, let fill, let stroke):
                    let list = corners.map { pair(place($0)) }.joined(separator: " ")
                    let opacity = fill?.fillOpacity ?? 1
                    let see = opacity < 1 ? #" fill-opacity="\#(number(opacity))""# : ""
                    lines.append(
                        #"<polygon points="\#(list)" fill="\#(fill.map(color) ?? "none")"\#(see)\#(attributes(stroke))/>"#
                    )
                case .line(let a, let b, let stroke):
                    let (a, b) = (place(a), place(b))
                    lines.append(
                        #"<line x1="\#(number(a.x))" y1="\#(number(a.y))" x2="\#(number(b.x))" y2="\#(number(b.y))"\#(attributes(stroke))/>"#
                    )
                case .arc(let center, let radius, let from, let to, let stroke):
                    let a = place(center + [cos(from), sin(from)] * radius)
                    let b = place(center + [cos(to), sin(to)] * radius)
                    let r = number(radius * scale)
                    let flags = "\(abs(to - from) > .pi ? 1 : 0) \(to > from ? 1 : 0)"
                    lines.append(
                        #"<path d="M \#(pair(a)) A \#(r) \#(r) 0 \#(flags) \#(pair(b))" fill="none"\#(attributes(stroke))/>"#
                    )
                case .dot(let center, let radius, let ink):
                    let at = place(center)
                    lines.append(
                        #"<circle cx="\#(number(at.x))" cy="\#(number(at.y))" r="\#(number(radius))" fill="\#(color(ink))"/>"#
                    )
                case .text(let text):
                    let at = place(text.position) + text.offset
                    let turn =
                        text.angle == 0
                        ? "" : #" transform="rotate(\#(number(text.angle * 180 / .pi)) \#(pair(at)))""#
                    // A white edge around the letters keeps lines behind them away.
                    let halo =
                        text.hasBackground
                        ? ##" stroke="#ffffff" stroke-width="5" stroke-linejoin="round" paint-order="stroke""##
                        : ""
                    lines.append(
                        #"<text x="\#(number(at.x))" y="\#(number(at.y))" font-size="\#(number(text.size))" text-anchor="\#(anchor(text.alignment))" dominant-baseline="central" fill="\#(color(text.ink))"\#(text.isBold ? #" font-weight="bold""# : "")\#(halo)\#(turn)>\#(escape(text.string))</text>"#
                    )
                }
            }
            lines.append("</g>")
        }
        return (lines + ["</svg>", ""]).joined(separator: "\n")
    }

    private static func anchor(_ alignment: Drawing.Alignment) -> String {
        switch alignment {
        case .leading: "start"
        case .center: "middle"
        case .trailing: "end"
        }
    }

    private static func attributes(_ stroke: Drawing.Stroke?) -> String {
        guard let stroke else { return "" }
        let dash =
            stroke.dash.isEmpty
            ? "" : #" stroke-dasharray="\#(stroke.dash.map(number).joined(separator: " "))""#
        return #" stroke="\#(color(stroke.ink))" stroke-width="\#(number(stroke.width))"\#(dash)"#
    }

    private static func number(_ value: Double) -> String {
        let text = String(format: "%.2f", value)
        return text == "-0.00" ? "0.00" : text
    }

    static func escape(_ text: String) -> String {
        text.filter { $0 == "\t" || !$0.unicodeScalars.contains { $0.value < 32 } }
            .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func color(_ ink: Drawing.Ink) -> String {
        let digits = String(ink.onPaper, radix: 16)
        return "#" + String(repeating: "0", count: 6 - digits.count) + digits
    }
}

extension Drawing.Ink {
    /// Its colour on white paper, as 0xRRGGBB.
    public var onPaper: UInt32 {
        switch self {
        case .room(let type):
            switch type {
            case .kitchen, .bathroom, .toilet, .laundry: 0xe8eff1
            case .hallway, .storage: 0xf1eee8
            case .balcony: 0xecefe8
            case .living, .bedroom, .office, .kids, .other: 0xf6efe4
            }
        case .wall, .line, .label: 0x2b2f33
        case .finish: 0xb9a68c
        case .opening: 0xffffff
        case .faint: 0x9aa0a6
        case .underlay: 0xd9dde1
        case .furniture: 0xfdfdfc
        case .furnitureLine: 0x7b848c
        case .secondary, .estimate: 0x6b7177
        case .measured, .selection: 0x1f6f73
        case .warning: 0xc0392b
        case .connection(let trade):
            switch trade {
            case .electricity: 0xb35c00
            case .network: 0x7b4fa3
            case .water: 0x2a6fb0
            case .gas: 0x7a6a12
            case .heating: 0xb8433a
            }
        }
    }
}
