import Foundation
import SDCatalog
import SDCore

/// A drawing as plain shapes, ready for any output: screen, SVG, later PDF and DXF.
///
/// Positions are in metres. Line widths and text sizes are in points, so they look the same at
/// every zoom level.
public struct Drawing: Sendable, Equatable {
    public enum Layer: String, Sendable, CaseIterable {
        case rooms, finishes, walls, openings, furniture, ceilings, connections, dimensions, labels, marks
    }

    /// What a shape means. Each output picks its own colours.
    public enum Ink: Sendable, Hashable {
        case room(RoomType)
        case wall, finish, opening, line, faint, label, secondary, underlay
        /// Lengths from the scan, and lengths someone measured.
        case estimate, measured
        case furniture, furnitureLine
        case selection, warning
        /// Wires and pipes.
        case connection(Connection.Trade)

        /// Of a filled shape. What is marked must stay visible underneath.
        public var fillOpacity: Double {
            switch self {
            case .selection: 0.35
            case .warning: 0.25
            default: 1
            }
        }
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

    public enum Alignment: Sendable { case leading, center, trailing }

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
        /// Which end of the text sits at its position.
        public var alignment = Alignment.center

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

    /// Adds another drawing, `scale` times as large and with its zero at `origin`.
    ///
    /// - Parameter weight: how much larger its text and lines become.
    public mutating func add(_ other: Drawing, at origin: PlanPoint, scale: Double, weight: Double = 1) {
        func place(_ point: PlanPoint) -> PlanPoint { origin + point * scale }
        func weigh(_ stroke: Stroke) -> Stroke {
            Stroke(stroke.ink, stroke.width * weight, dash: stroke.dash.map { $0 * weight })
        }
        for item in other.items {
            switch item.shape {
            case .polygon(let corners, let fill, let stroke):
                add(item.layer, .polygon(corners.map(place), fill: fill, stroke: stroke.map(weigh)))
            case .line(let a, let b, let stroke):
                add(item.layer, .line(place(a), place(b), weigh(stroke)))
            case .arc(let center, let radius, let from, let to, let stroke):
                add(
                    item.layer,
                    .arc(center: place(center), radius: radius * scale, from: from, to: to, weigh(stroke)))
            case .dot(let center, let radius, let ink):
                add(item.layer, .dot(place(center), radius: radius * weight, ink))
            case .text(var text):
                text.position = place(text.position)
                text.offset *= weight
                text.size *= weight
                add(item.layer, .text(text))
            }
        }
    }

    /// The shapes from bottom to top.
    public var inOrder: [Item] { Layer.allCases.flatMap { layer in items.filter { $0.layer == layer } } }

    /// Every point that decides how large the drawing is.
    public var points: [PlanPoint] {
        var points: [PlanPoint] = []
        for item in items {
            switch item.shape {
            case .polygon(let corners, _, _): points += corners
            case .line(let a, let b, _): points += [a, b]
            case .arc(let center, let radius, let from, let to, _):
                // Its ends, and where it passes the top, bottom, left or right of its circle.
                let quarter = Double.pi / 2
                let (low, high) = (min(from, to), max(from, to))
                let passed = stride(from: (low / quarter).rounded(.up), through: high / quarter, by: 1)
                points += ([low, high] + passed.map { $0 * quarter }).map {
                    center + PlanPoint(x: cos($0), y: sin($0)) * radius
                }
            case .dot(let center, _, _): points.append(center)
            case .text(let text): points.append(text.position)
            }
        }
        return points
    }
}
