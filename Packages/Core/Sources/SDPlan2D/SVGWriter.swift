import Foundation
import SDCore

/// Writes a drawing as SVG.
public enum SVGWriter {
    /// - Parameter scale: points per metre.
    public static func svg(_ drawing: Drawing, scale: Double) -> String {
        var points: [PlanPoint] = []
        for item in drawing.items {
            switch item.shape {
            case .polygon(let corners, _, _): points += corners
            case .line(let a, let b, _): points += [a, b]
            case .arc(let center, let radius, _, _, _):
                points += [center - PlanPoint(repeating: radius), center + PlanPoint(repeating: radius)]
            case .dot(let center, _, _): points.append(center)
            case .text(let text): points.append(text.position)
            }
        }
        let bounds = PlanGeometry.bounds(points) ?? (.zero, .zero)
        let margin = 20.0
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
                    lines.append(
                        #"<polygon points="\#(list)" fill="\#(fill.map(color) ?? "none")"\#(attributes(stroke))/>"#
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
                        #"<text x="\#(number(at.x))" y="\#(number(at.y))" font-size="\#(number(text.size))" text-anchor="middle" dominant-baseline="central" fill="\#(color(text.ink))"\#(text.isBold ? #" font-weight="bold""# : "")\#(halo)\#(turn)>\#(escape(text.string))</text>"#
                    )
                }
            }
            lines.append("</g>")
        }
        return (lines + ["</svg>", ""]).joined(separator: "\n")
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
        switch ink {
        case .room(let type):
            switch type {
            case .kitchen, .bathroom, .toilet, .laundry: "#e8eff1"
            case .hallway, .storage: "#f1eee8"
            case .balcony: "#ecefe8"
            case .living, .bedroom, .office, .kids, .other: "#f6efe4"
            }
        case .wall, .line, .label: "#2b2f33"
        case .finish: "#b9a68c"
        case .opening: "#ffffff"
        case .faint: "#9aa0a6"
        case .underlay: "#d9dde1"
        case .furniture: "#fdfdfc"
        case .furnitureLine: "#7b848c"
        case .secondary, .estimate: "#6b7177"
        case .measured, .selection: "#1f6f73"
        case .warning: "#c0392b"
        }
    }
}
