import SDCore
import SDPlan2D
import SDUIKit
import SwiftUI

// How the shapes of a drawing look on screen.

extension Drawing.Ink {
    var color: Color {
        switch self {
        case .room(let type):
            switch type {
            case .kitchen, .bathroom, .toilet, .laundry: .cyan.opacity(0.12)
            case .hallway, .storage: .gray.opacity(0.14)
            case .balcony: .green.opacity(0.12)
            case .living, .bedroom, .office, .kids, .other: .orange.opacity(0.1)
            }
        case .wall, .line, .label: .primary
        case .finish: .brown
        case .opening: Color(.systemBackground)
        case .furniture: Color(.secondarySystemGroupedBackground)
        case .furnitureLine: Color(.secondaryLabel)
        case .faint: Color(.tertiaryLabel)
        case .underlay: .gray.opacity(0.3)
        case .secondary, .estimate: .secondary
        case .measured, .selection: .accentColor
        case .warning: .red
        case .connection(let trade):
            switch trade {
            case .electricity: .orange
            case .network: .purple
            case .water: .blue
            case .gas: .brown
            case .heating: .pink
            }
        }
    }
}

extension GraphicsContext {
    func draw(_ shape: Drawing.Shape, _ viewport: PlanViewport) {
        func place(_ point: PlanPoint) -> CGPoint {
            let screen = viewport.toScreen(point)
            return CGPoint(x: screen.x, y: screen.y)
        }
        func stroke(_ path: Path, _ line: Drawing.Stroke) {
            self.stroke(
                path, with: .color(line.ink.color),
                style: StrokeStyle(
                    lineWidth: line.width, lineJoin: .round, dash: line.dash.map { CGFloat($0) }))
        }
        switch shape {
        case .polygon(let corners, let fill, let line):
            var path = Path()
            path.addLines(corners.map(place))
            path.closeSubpath()
            if let fill { self.fill(path, with: .color(fill.color.opacity(fill.fillOpacity))) }
            if let line { stroke(path, line) }
        case .line(let a, let b, let line):
            stroke(Path { $0.addLines([place(a), place(b)]) }, line)
        case .arc(let center, let radius, let from, let to, let line):
            stroke(
                Path {
                    // `clockwise: false` means growing angles, which look clockwise because y points down.
                    $0.addArc(
                        center: place(center), radius: radius * viewport.scale, startAngle: .radians(from),
                        endAngle: .radians(to), clockwise: to < from)
                }, line)
        case .dot(let center, let radius, let ink):
            let middle = place(center)
            fill(
                Path(
                    ellipseIn: CGRect(
                        x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)),
                with: .color(ink.color))
        case .text(let text):
            let label = resolve(
                Text(text.string).font(.system(size: text.size, weight: text.isBold ? .semibold : .regular))
                    .foregroundStyle(text.ink.color))
            var turned = self
            turned.translateBy(
                x: place(text.position).x + text.offset.x, y: place(text.position).y + text.offset.y)
            turned.rotate(by: .radians(text.angle))
            if text.hasBackground {
                let size = label.measure(in: CGSize(width: 400, height: 100))
                turned.fill(
                    Path(
                        roundedRect: CGRect(
                            x: -size.width / 2 - 6, y: -size.height / 2 - 3, width: size.width + 12,
                            height: size.height + 6), cornerRadius: 8),
                    with: .color(Color(.systemBackground)))
            }
            turned.draw(label, at: .zero)
        }
    }
}
