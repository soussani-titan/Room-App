import Foundation
import SDCatalog
import SDCore

/// Space to use things: to open a wardrobe, get into bed, or sit down at a table.
struct FurnitureCheck {
    let survey: Surveyor

    func findings(in room: Room) -> [Finding] {
        let bodies = survey.bodies(in: room.id).filter { !$0.isOpening }
        var findings = bodies.flatMap { body in
            [front(body.item, room), bedside(body.item, room), beside(toilet: body.item, room)]
                .compactMap { $0 }
        }
        findings += bodies.compactMap { seat(body: $0, bodies, room) }
        findings = Self.worst(findings) + screens(bodies, room)
        return findings + [triangle(bodies, room)].compactMap { $0 }
    }

    /// One finding for a whole kitchen or table, about its worst place.
    private static func worst(_ findings: [Finding]) -> [Finding] {
        var kept: [String: Finding] = [:]
        var order: [String] = []
        for finding in findings {
            let key = "\(finding.kind) \(finding.title)"
            if kept[key] == nil { order.append(key) }
            if let other = kept[key], (other.value ?? 0) <= (finding.value ?? 0) { continue }
            kept[key] = finding
        }
        return order.compactMap { kept[$0] }
    }

    private func finding(
        _ kind: Finding.Kind, _ items: [PlacedItem], _ room: Room, _ title: String, _ value: Double,
        _ guidance: Guidance, _ marks: [[PlanPoint]]
    ) -> Finding? {
        // A scan isn't more exact than this.
        guard value < guidance.wanted - 0.02 else { return nil }
        return Finding(
            kind, value < guidance.least - 0.02 ? .problem : .tight, in: room, on: survey.floor, items, title,
            .free(value, guidance), marks: marks, value: value, guidance)
    }

    // MARK: In front

    private func front(_ item: PlacedItem, _ room: Room) -> Finding? {
        guard let need = Self.need(of: item) else { return nil }
        let sides = need.anySide ? [item.front, item.along, -item.along] : [item.front]
        let spaces = sides.map {
            survey.space(beside: item, towards: $0, part: Self.entry(of: item)) { $0.isLight }
        }
        guard let best = spaces.max(by: { $0.distance < $1.distance }) else { return nil }
        let isKitchen = need.guidance == .kitchenAisle
        return finding(
            .front, [item] + [best.item].compactMap { $0 }, room,
            isKitchen && item.group != nil ? "In Front of the Kitchen" : "In Front of \(item.name)",
            best.distance, need.guidance, [best.mark])
    }

    /// The part of its front that people use. Stairs only start at one end.
    private static func entry(of item: PlacedItem) -> ClosedRange<Double> {
        guard let stairs = item.stairs, item.size.x > 0 else { return 0...1 }
        let share = min(stairs.width / item.size.x, 1)
        return item.isMirrored ? 1 - share...1 : 0...share
    }

    /// How much free floor something wants in front of it.
    static func spaceInFront(of item: PlacedItem) -> Guidance? {
        need(of: item)?.guidance ?? (item.mount == .floor ? .access : nil)
    }

    private static func need(of item: PlacedItem) -> (guidance: Guidance, anySide: Bool)? {
        guard item.heights.lowerBound < 1.2 else { return nil }
        switch item.shape {
        case .toilet, .bidet, .washbasin, .vanity: return (.bathFront, false)
        case .bathtub, .shower: return (.bathFront, true)
        case .worktop, .fridge, .dishwasher, .kitchenSink: return (.kitchenAisle, false)
        case .washer: return (.storageFront, false)
        case .stairs: return (.walkway, false)
        case .cabinet(let cabinet):
            // Nightstands are reached from the bed, and low cabinets from above.
            guard item.heights.upperBound > 0.65 || item.size.y > 1 else { return nil }
            if item.catalogItem?.category == .kitchen { return (.kitchenAisle, false) }
            return (cabinet.hasDoorsOrDrawers ? .storageFront : .shelfFront, false)
        default: return nil
        }
    }

    // MARK: Beds and toilets

    private func bedside(_ item: PlacedItem, _ room: Room) -> Finding? {
        switch item.shape {
        case .bed, .bunkBed: break
        default: return nil
        }
        // Beside the pillows there may be a nightstand.
        let left = survey.space(beside: item, towards: -item.along, part: 0.35...1) { $0.isLight }
        let right = survey.space(beside: item, towards: item.along, part: 0...0.65) { $0.isLight }
        let isDouble = item.size.x > 1.3
        let (best, other) = left.distance > right.distance ? (left, right) : (right, left)
        let counted = isDouble ? other : best
        let space = counted.distance
        // A double bed against the wall is a choice, one that nobody can get into isn't.
        let guidance = Guidance.bedside
        guard
            let finding = finding(
                .bedside, [item] + [counted.item].compactMap { $0 }, room, "Beside \(item.name)", space,
                guidance,
                [counted.mark])
        else { return nil }
        guard isDouble, finding.severity == .problem, best.distance >= guidance.least else { return finding }
        return Finding(
            .bedside, .tight, in: room, on: survey.floor, [item], finding.title, .free(space, guidance),
            marks: finding.marks, value: space, guidance)
    }

    private func beside(toilet item: PlacedItem, _ room: Room) -> Finding? {
        guard case .toilet = item.shape else { return nil }
        let sides = [-item.along, item.along].map {
            survey.space(beside: item, towards: $0) { $0.isLight }
        }
        guard let least = sides.min(by: { $0.distance < $1.distance }) else { return nil }
        return finding(
            .toiletSide, [item] + [least.item].compactMap { $0 }, room, "Beside \(item.name)",
            least.distance + item.size.x / 2, .toiletSide, [least.mark])
    }

    // MARK: Seats

    /// Space to get up from a table.
    private func seat(body: Surveyor.Body, _ bodies: [Surveyor.Body], _ room: Room) -> Finding? {
        let chair = body.item
        guard chair.isLight, chair.mount == .floor else { return nil }
        // The table it faces.
        let table = bodies.first { other in
            guard case .table = other.item.shape, other.item.size.y > 0.6 else { return false }
            return other.item.contains(chair.position + chair.front * (chair.size.z / 2 + 0.2))
        }
        guard let table = table?.item else { return nil }
        let back = survey.space(beside: chair, towards: -chair.front) { $0.id == table.id || $0.isLight }
        let edge = (chair.position - table.position).dot(-chair.front) - table.reach(along: chair.front)
        let space = back.distance + edge + chair.size.z / 2
        return finding(
            .seat, [table] + [back.item].compactMap { $0 }, room, "Behind the Chairs at \(table.name)", space,
            .seat, [back.mark])
    }

    // MARK: Distances

    private func screens(_ bodies: [Surveyor.Body], _ room: Room) -> [Finding] {
        let seats = bodies.map(\.item).filter {
            switch $0.shape {
            case .sofa: true
            default: false
            }
        }
        return bodies.map(\.item).compactMap { screen in
            guard case .television = screen.shape else { return nil }
            // People look at it from about where their shoulders are.
            let places = seats.filter { $0.front.dot(screen.front) < -0.5 }.map {
                $0.position - $0.front * ($0.size.z / 2 - 0.35)
            }.filter { (screen.front).dot($0 - screen.position) > 0.3 }
            guard let eyes = places.min(by: { ($0 - screen.position).length < ($1 - screen.position).length })
            else { return nil }
            let distance = (eyes - screen.position).length
            let diagonal = screen.size.x * 1.147
            let (near, far) = (diagonal * Guidance.screen.least, diagonal * Guidance.screen.wanted)
            guard distance < near - 0.1 || distance > far + 0.1 else { return nil }
            return Finding(
                .screen, .hint, in: room, on: survey.floor, [screen],
                distance > far ? "\(screen.name) Is Small for This Distance" : "\(screen.name) Is Very Close",
                .screen(distance, near: near, far: far), marks: [strip(screen.position, eyes)],
                value: distance / diagonal, .screen)
        }
    }

    /// Long ways between sink, hob and fridge. Short ones can't be helped in a small kitchen.
    private func triangle(_ bodies: [Surveyor.Body], _ room: Room) -> Finding? {
        func first(_ matches: (Shape) -> Bool) -> PlacedItem? {
            bodies.map(\.item).first { matches($0.shape) }
        }
        let sink = first {
            if case .insetSink = $0 { true } else if case .kitchenSink = $0 { true } else { false }
        }
        let hob = first { if case .hob = $0 { true } else if case .cooker = $0 { true } else { false } }
        let fridge = first { if case .fridge = $0 { true } else { false } }
        guard let sink, let hob, let fridge else { return nil }
        let corners = [sink, hob, fridge]
        let legs = zip(corners, [hob, fridge, sink]).map { ($0, $1, ($0.position - $1.position).length) }
        let total = legs.map(\.2).reduce(0, +)
        guard let longest = legs.max(by: { $0.2 < $1.2 }) else { return nil }
        let isLong = longest.2 > Guidance.triangleLeg.wanted + 0.1
        guard isLong || total > Guidance.triangle.wanted else { return nil }
        let guidance = isLong ? Guidance.triangleLeg : .triangle
        let value = isLong ? longest.2 : total
        return Finding(
            .triangle, .hint, in: room, on: survey.floor, corners,
            isLong ? "From \(longest.0.name) to \(longest.1.name)" : "Between Sink, Hob and Fridge",
            .tooFar(value, guidance), marks: legs.map { strip($0.0.position, $0.1.position) }, value: value,
            guidance)
    }

    /// A line wide enough to see.
    private func strip(_ a: PlanPoint, _ b: PlanPoint) -> [PlanPoint] {
        let side = (b - a).normalized.perpendicular * 0.03
        return [a + side, b + side, b - side, a - side]
    }
}

extension Cabinet {
    fileprivate var hasDoorsOrDrawers: Bool {
        doors != nil || columns.contains { $0.rows.contains { $0.fill.hasFront } }
    }
}

extension PlacedItem {
    /// Comfortable free floor in front of it, in metres. Nil when it needs none.
    public var spaceInFront: Double? { FurnitureCheck.spaceInFront(of: self)?.wanted }
}
