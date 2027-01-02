import SDCore
import SDExport
import SDPlan2D
import UIKit

/// Draws pages with UIKit: into a PDF, a picture or a preview.
struct PagePainter {
    let page: Page

    private static func color(_ ink: Drawing.Ink) -> UIColor {
        let hex = ink.onPaper
        return UIColor(
            red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }

    /// Draws one point of the page as one unit of the context.
    func draw(in context: CGContext) {
        context.setLineJoin(.round)
        for item in page.drawing.inOrder { draw(item.shape, in: context) }
    }

    private func draw(_ shape: Drawing.Shape, in context: CGContext) {
        func stroke(_ stroke: Drawing.Stroke, _ path: CGPath) {
            context.saveGState()
            context.setStrokeColor(Self.color(stroke.ink).cgColor)
            context.setLineWidth(stroke.width)
            context.setLineDash(phase: 0, lengths: stroke.dash.map { CGFloat($0) })
            context.addPath(path)
            context.strokePath()
            context.restoreGState()
        }
        switch shape {
        case .polygon(let corners, let fill, let line):
            let path = CGMutablePath()
            path.addLines(between: corners.map { CGPoint($0) })
            path.closeSubpath()
            if let fill {
                context.setFillColor(Self.color(fill).withAlphaComponent(fill.fillOpacity).cgColor)
                context.addPath(path)
                context.fillPath()
            }
            if let line { stroke(line, path) }
        case .line(let a, let b, let line):
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(a), CGPoint(b)])
            stroke(line, path)
        case .arc(let center, let radius, let from, let to, let line):
            let path = CGMutablePath()
            // Growing angles turn clockwise on paper, because y points down.
            path.addArc(
                center: CGPoint(center), radius: radius, startAngle: from, endAngle: to, clockwise: to < from)
            stroke(line, path)
        case .dot(let center, let radius, let ink):
            context.setFillColor(Self.color(ink).cgColor)
            context.fillEllipse(
                in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        case .text(let text): draw(text, in: context)
        }
    }

    private func draw(_ text: Drawing.Text, in context: CGContext) {
        let string = NSAttributedString(
            string: text.string,
            attributes: [
                .font: UIFont.systemFont(ofSize: text.size, weight: text.isBold ? .semibold : .regular),
                .foregroundColor: Self.color(text.ink),
            ])
        let size = string.size()
        let left =
            switch text.alignment {
            case .leading: 0.0
            case .center: -size.width / 2
            case .trailing: -size.width
            }
        context.saveGState()
        context.translateBy(x: text.position.x + text.offset.x, y: text.position.y + text.offset.y)
        context.rotate(by: text.angle)
        if text.hasBackground {
            context.setFillColor(UIColor.white.withAlphaComponent(0.85).cgColor)
            context.addPath(
                CGPath(
                    roundedRect: CGRect(
                        x: left - 2, y: -size.height / 2, width: size.width + 4, height: size.height),
                    cornerWidth: 2, cornerHeight: 2, transform: nil))
            context.fillPath()
        }
        string.draw(at: CGPoint(x: left, y: -size.height / 2))
        context.restoreGState()
    }
}

extension CGPoint {
    fileprivate init(_ point: PlanPoint) { self.init(x: point.x, y: point.y) }
}
