import Foundation
import SDCatalog
import SDCore
import SDPlan2D

/// What sets two designs of the same home apart.
public struct DesignComparison: Sendable, Equatable {
    /// What can be counted or measured about one design.
    public struct Side: Sendable, Equatable {
        public var pieces = 0
        /// Floor without furniture on it, in square metres. Rugs count as free.
        public var freeFloor = 0.0
        /// Places where something doesn't fit or is too narrow.
        public var problems = 0
        /// Outlines of pieces that the other design doesn't have like this, by floor.
        public var marks: [Floor.ID: [[PlanPoint]]] = [:]

        public func drawing(on floor: Floor.ID) -> Drawing {
            var drawing = Drawing()
            for mark in marks[floor] ?? [] {
                drawing.add(.marks, .polygon(mark, fill: .selection, stroke: .init(.selection, 1)))
            }
            return drawing
        }
    }

    public struct Difference: Sendable, Equatable, Identifiable {
        public enum Kind: Int, Sendable, CaseIterable { case onlyFirst, onlySecond, moved, changed, covered }
        public let kind: Kind
        /// Of the piece, or of the room that looks different.
        public let name: String
        public var count = 1
        public var id: String { "\(kind) \(name)" }
    }

    public private(set) var first = Side()
    public private(set) var second = Side()
    public private(set) var differences: [Difference] = []

    /// - Parameter room: nil for the whole home.
    public init(_ project: Project, _ first: Design, _ second: Design, in room: Room.ID? = nil) {
        let floors = project.building.floors
        let isShown = { (item: PlacedItem) in
            guard !item.isHidden, !item.isConnection, let floor = floors.first(where: { $0.id == item.floor })
            else {
                return false
            }
            return room == nil || floor.room(at: item.position)?.id == room
        }
        let (mine, others) = (first.items.filter(isShown), second.items.filter(isShown))
        self.first = Self.side(mine, first.surfaces, floors, room)
        self.second = Self.side(others, second.surfaces, floors, room)

        let (pairs, onlyMine, onlyOthers) = Self.match(mine, others)
        for item in onlyMine { note(.onlyFirst, item.name) }
        for item in onlyOthers { note(.onlySecond, item.name) }
        self.first.mark(onlyMine)
        self.second.mark(onlyOthers)
        for (old, new) in pairs {
            guard let kind = Self.difference(old, new) else { continue }
            note(kind, new.name)
            self.first.mark([old])
            self.second.mark([new])
        }
        for shown in floors.flatMap(\.rooms) where room == nil || shown.id == room {
            let looks = [first, second].map { $0.surfaces?.first { $0.id == shown.id } }
            if looks[0] != looks[1] { note(.covered, shown.name) }
        }
        differences.sort { ($0.kind.rawValue, $0.name) < ($1.kind.rawValue, $1.name) }
    }

    private mutating func note(_ kind: Difference.Kind, _ name: String) {
        if let index = differences.firstIndex(where: { $0.kind == kind && $0.name == name }) {
            differences[index].count += 1
        } else {
            differences.append(.init(kind: kind, name: name))
        }
    }

    private static func side(
        _ items: [PlacedItem], _ surfaces: [RoomSurfaces]?, _ floors: [Floor], _ room: Room.ID?
    ) -> Side {
        var side = Side(pieces: items.count)
        for floor in floors {
            let own = items.filter { $0.floor == floor.id }
            let onFloor = own.filter { !$0.isSoft && $0.mount == .floor }.flatMap(\.solids)
                .filter { $0.heights.lowerBound < 0.3 }
            for shown in floor.rooms where room == nil || shown.id == room {
                let outline = floor.outline(of: shown, .finished)
                side.freeFloor += freeArea(of: outline, among: onFloor.map(\.polygon))
            }
            side.problems += DesignChecker.findings(on: floor, own, surfaces ?? [])
                .count { $0.severity != .hint && (room == nil || $0.room == room) }
        }
        return side
    }

    /// Counted in squares of 5 cm, because furniture can overlap: chairs stand under tables.
    private static func freeArea(of outline: [PlanPoint], among taken: [[PlanPoint]]) -> Double {
        guard let bounds = PlanGeometry.bounds(outline) else { return 0 }
        let step = 0.05
        let near = taken.compactMap { polygon in PlanGeometry.bounds(polygon).map { (polygon, $0) } }
        var covered = 0
        for x in stride(from: bounds.min.x + step / 2, to: bounds.max.x, by: step) {
            let column = near.filter { $0.1.min.x <= x && $0.1.max.x >= x }
            guard !column.isEmpty else { continue }
            for y in stride(from: bounds.min.y + step / 2, to: bounds.max.y, by: step) {
                let point = PlanPoint(x: x, y: y)
                if column.contains(where: {
                    $0.1.min.y <= y && $0.1.max.y >= y && PlanGeometry.contains($0.0, point)
                }), PlanGeometry.contains(outline, point) {
                    covered += 1
                }
            }
        }
        return max(abs(PlanGeometry.signedArea(outline)) - Double(covered) * step * step, 0)
    }

    private typealias Pair = (PlacedItem, PlacedItem)

    /// Pairs pieces that are the same one, then those that are at least the same thing.
    private static func match(
        _ first: [PlacedItem], _ second: [PlacedItem]
    ) -> (pairs: [Pair], onlyFirst: [PlacedItem], onlySecond: [PlacedItem]) {
        var pairs: [Pair] = []
        var (mine, others) = (first, second)
        let isSame: [(PlacedItem, PlacedItem) -> Bool] = [
            { $0.id == $1.id },
            { $0.catalogID == $1.catalogID && $0.floor == $1.floor && difference($0, $1) == nil },
            { $0.catalogID == $1.catalogID },
        ]
        for rule in isSame {
            mine = mine.filter { item in
                guard let index = others.firstIndex(where: { rule(item, $0) }) else { return true }
                pairs.append((item, others.remove(at: index)))
                return false
            }
        }
        return (pairs, mine, others)
    }

    private static func difference(_ old: PlacedItem, _ new: PlacedItem) -> Difference.Kind? {
        let looksSame =
            old.size == new.size && old.colors == new.colors && old.materials == new.materials
            && old.joinery == new.joinery && old.isMirrored == new.isMirrored
            && old.catalogID == new.catalogID
        guard looksSame else { return .changed }
        let turn = abs((old.angle - new.angle).remainder(dividingBy: 2 * .pi))
        let stays =
            old.floor == new.floor && (old.position - new.position).length < 0.01
            && abs(old.elevation - new.elevation) < 0.01 && turn < 0.01
        return stays ? nil : .moved
    }
}

extension DesignComparison.Side {
    fileprivate mutating func mark(_ items: [PlacedItem]) {
        for item in items { marks[item.floor, default: []].append(item.footprint) }
    }
}
