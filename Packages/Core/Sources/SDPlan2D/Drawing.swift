import SDCore

/// A drawing as plain shapes, ready for any output: screen, SVG, later PDF and DXF.
///
/// Positions are in metres. Line widths and text sizes are in points, so they look the same at
/// every zoom level.
public struct Drawing: Sendable, Equatable {
    public enum Layer: String, Sendable, CaseIterable {
        case rooms, finishes, walls, openings, furniture, dimensions, labels, marks
    }

    /// What a shape means. Each output picks its own colours.
    public enum Ink: Sendable, Hashable {
        case room(RoomType)
        case wall, finish, opening, line, faint, label, secondary, underlay
        /// Lengths from the scan, and lengths someone measured.
        case estimate, measured
        case furniture, furnitureLine
        case selection, warning
    }

    public struct Stroke: Sendable, Equatable {
        public var ink: Ink
        public var width: Double
        public var dash: [Double] = []

        public init(_ ink: Ink, _ width: Double, dash: [Double] = []) {
            self.ink = ink
            self.width = width
            self.dash = dash
        }
    }

    public struct Text: Sendable, Equatable {
        public var string: String
        public var position: PlanPoint
        /// Moves the text away from its position, in points.
        public var offset: PlanPoint = .zero
        public var size: Double
        /// Radians, turning from +x towards +y.
        public var angle = 0.0
        public var ink: Ink
        public var isBold = false
        /// Keeps the text readable on top of other lines.
        public var hasBackground = false

        public init(
            _ string: String, at position: PlanPoint, offset: PlanPoint = .zero, size: Double,
            angle: Double = 0, ink: Ink, isBold: Bool = false, hasBackground: Bool = false
        ) {
            self.string = string
            self.position = position
            self.offset = offset
            self.size = size
            self.angle = angle
            self.ink = ink
            self.isBold = isBold
            self.hasBackground = hasBackground
        }
    }

    public enum Shape: Sendable, Equatable {
        case polygon([PlanPoint], fill: Ink?, stroke: Stroke?)
        case line(PlanPoint, PlanPoint, Stroke)
        /// From one angle to the other, in the turning direction of the sign of their difference.
        case arc(center: PlanPoint, radius: Double, from: Double, to: Double, Stroke)
        /// A handle or end point. The radius is in points.
        case dot(PlanPoint, radius: Double, Ink)
        case text(Text)
    }

    public struct Item: Sendable, Equatable {
        public var layer: Layer
        public var shape: Shape

        public init(layer: Layer, shape: Shape) {
            self.layer = layer
            self.shape = shape
        }
    }

    public var items: [Item] = []

    public init() {}

    public mutating func add(_ layer: Layer, _ shape: Shape) {
        items.append(Item(layer: layer, shape: shape))
    }

    /// Every point that decides how large the drawing is.
    public var points: [PlanPoint] {
        var points: [PlanPoint] = []
        for item in items {
            switch item.shape {
            case .polygon(let corners, _, _): points += corners
            case .line(let a, let b, _): points += [a, b]
            case .arc(let center, let radius, _, _, _):
                points += [center - PlanPoint(repeating: radius), center + PlanPoint(repeating: radius)]
            case .dot(let center, _, _): points.append(center)
            case .text(let text): points.append(text.position)
            }
        }
        return points
    }
}
