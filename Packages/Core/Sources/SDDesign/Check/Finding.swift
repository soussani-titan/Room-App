import SDCatalog
import SDCore
import SDPlan2D

/// Something about a design that won't work, or won't be comfortable.
public struct Finding: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case overlap, wall, height, door, doorway, window, walkway, front, seat, bedside, toiletSide
        case triangle, screen, stairs, steps, connection
    }

    public enum Severity: Int, Sendable, Comparable, CaseIterable {
        /// Can't be built or used like this.
        case problem
        /// Less space than is comfortable.
        case tight
        case hint

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public let kind: Kind
    public let severity: Severity
    public let floor: Floor.ID
    public let room: Room.ID?
    /// What is involved, the one to move first.
    public let items: [PlacedItem.ID]
    public let title: String
    /// What to look at on the plan.
    public let marks: [[PlanPoint]]
    /// How much there is, in the guidance's unit.
    public let value: Double?
    public let guidance: Guidance?
    let text: Text

    /// Explained with lengths, which depend on the units.
    enum Text: Sendable, Equatable {
        case plain(String)
        case overlap(Double)
        case free(Double, Guidance, goal: String? = nil)
        case tooHigh(Double)
        case opens(degrees: Int, String)
        case tooFar(Double, Guidance)
        case screen(Double, near: Double, far: Double)
        /// Stairs that end above or below the next floor.
        case misses(Double)
        case steps(Stairs)
    }

    public var id: String {
        ([kind.rawValue] + items.map(\.uuidString) + (items.isEmpty ? [title] : [])).joined(separator: " ")
    }

    init(
        _ kind: Kind, _ severity: Severity, in room: Room?, on floor: Floor, _ items: [PlacedItem],
        _ title: String, _ text: Text, marks: [[PlanPoint]], value: Double? = nil,
        _ guidance: Guidance? = nil
    ) {
        self.kind = kind
        self.severity = severity
        self.floor = floor.id
        self.room = room?.id
        self.items = items.map(\.id)
        self.title = title
        self.text = text
        self.marks = marks
        self.value = value
        self.guidance = guidance
    }

    /// Nobody can measure a scan to the millimetre.
    private static func rounded(_ space: Double, _ units: UnitSystem) -> String {
        units.smallLength(units == .metric ? (space * 100).rounded() / 100 : space)
    }

    /// For a list with narrow columns: what it is about, how much there is, and what is comfortable.
    public func cells(_ units: UnitSystem) -> (what: String, found: String, wanted: String) {
        switch text {
        case .plain(let text): ("\(title): \(text.dropLast())", "", "")
        case .overlap(let depth): ("\(title) overlap", Self.rounded(depth, units), "")
        case .tooHigh(let excess): ("\(title) is higher than the ceiling", Self.rounded(excess, units), "")
        case .opens(let degrees, let what): ("\(title), behind it \(what)", "\(degrees)°", "90°")
        case .free(let space, let guidance, let goal):
            (
                title + (goal.map { ", on the way to \($0)" } ?? ""), Self.rounded(space, units),
                units.smallLength(guidance.wanted)
            )
        case .tooFar(let distance, let guidance):
            (title, units.length(distance), "up to \(units.length(guidance.wanted))")
        case .screen(let distance, let near, let far):
            (title, units.length(distance), "\(units.length(near)) to \(units.length(far))")
        case .misses(let distance):
            ("\(title) miss the floor above", Self.rounded(abs(distance), units), "")
        case .steps(let stairs):
            ("\(title): " + stairs.concerns.map { $0.text(units) }.joined(separator: ", "), "", "")
        }
    }

    public func detail(_ units: UnitSystem) -> String {
        switch text {
        case .plain(let text): text
        case .overlap(let depth): "They take up the same \(Self.rounded(depth, units))."
        case .free(let space, let guidance, let goal):
            (space < 0.02 ? "There is no space" : "\(Self.rounded(space, units)) of space")
                + (goal.map { " on the way to \($0)" } ?? "")
                + ". \(units.smallLength(guidance.wanted)) is comfortable."
        case .tooHigh(let excess): "It is \(units.smallLength(excess)) higher than the ceiling there."
        case .opens(let degrees, let what):
            degrees < 10 ? "\(what) is in the way." : "It stops at \(degrees)°, because of \(what)."
        case .tooFar(let distance, let guidance):
            "\(units.length(distance)). Up to \(units.length(guidance.wanted)) is comfortable."
        case .screen(let distance, let near, let far):
            "You sit \(units.length(distance)) away. \(units.length(near)) to \(units.length(far)) suits this size."
        case .misses(let distance):
            "They end \(Self.rounded(abs(distance), units)) \(distance > 0 ? "above" : "below") the next floor. Change them to fit them again."
        case .steps(let stairs): stairs.concerns.map { $0.text(units) + "." }.joined(separator: " ")
        }
    }
}

extension [Finding] {
    /// The places on a plan, with the chosen one in front.
    /// - Parameter numbers: writes the place in this list, counted from one, next to each.
    public func drawing(on floor: Floor.ID, chosen: Finding.ID? = nil, numbers: Bool = false) -> Drawing {
        var drawing = Drawing()
        let shown = filter { $0.floor == floor }
        for finding in shown.filter({ $0.id != chosen }) + shown.filter({ $0.id == chosen }) {
            let isChosen = finding.id == chosen
            for mark in finding.marks {
                drawing.add(
                    .marks,
                    .polygon(mark, fill: .warning, stroke: .init(.warning, isChosen ? 2.5 : 1)))
            }
        }
        guard numbers else { return drawing }
        for (index, finding) in enumerated() where finding.floor == floor {
            guard let bounds = PlanGeometry.bounds(finding.marks.first ?? []) else { continue }
            drawing.add(
                .marks,
                .text(
                    .init(
                        "\(index + 1)", at: (bounds.min + bounds.max) / 2, size: 11, ink: .warning,
                        isBold: true,
                        hasBackground: true)))
        }
        return drawing
    }
}
