import SDCore

/// Whether stairs fit the floors they connect, and whether people can climb them.
struct StairCheck {
    let survey: Surveyor
    /// Of the whole home.
    let wells: [StairWell]

    var findings: [Finding] {
        wells.filter { $0.below == survey.floor.id }.flatMap(atTheBottom)
            + survey.arriving.compactMap(atTheTop)
    }

    private func atTheBottom(_ well: StairWell) -> [Finding] {
        guard let stairs = well.item.stairs else { return [] }
        let room = survey.around.room(at: well.item.position)
        var findings: [Finding] = []
        let miss = well.bottom + stairs.rise - well.top
        if abs(miss) > 0.015 {
            findings.append(
                Finding(
                    .height, .problem, in: room, on: survey.floor, [well.item], well.item.name, .misses(miss),
                    marks: [well.item.footprint], value: miss))
        }
        let concerns = stairs.concerns
        if !concerns.isEmpty {
            findings.append(
                Finding(
                    .steps, concerns.contains(where: \.isSerious) ? .problem : .tight, in: room,
                    on: survey.floor, [well.item], well.item.name, .steps(stairs),
                    marks: [well.item.footprint]))
        }
        return findings
    }

    /// Whoever comes up needs room to step off.
    private func atTheTop(_ well: StairWell) -> Finding? {
        let room = survey.around.room(at: well.exit + well.exitDirection * 0.3)
        guard let room, let (space, item) = Self.space(above: well, survey),
            space < Guidance.walkway.wanted - 0.02
        else { return nil }
        let side = well.exitDirection.perpendicular * ((well.item.stairs?.width ?? 0.9) / 2)
        let depth = well.exitDirection * max(space, 0.04)
        return Finding(
            .stairs, space < Guidance.walkway.least - 0.02 ? .problem : .tight, in: room, on: survey.floor,
            [well.item] + [item].compactMap { $0 }, "At the Top of the \(well.item.name)",
            .free(space, .walkway),
            marks: [
                [
                    well.exit - side, well.exit + side, well.exit + side + depth, well.exit - side + depth,
                ]
            ], value: space, .walkway)
    }

    /// Free floor where the stairs arrive, and what ends it.
    static func space(above well: StairWell, _ survey: Surveyor) -> (distance: Double, item: PlacedItem?)? {
        guard let width = well.item.stairs?.width else { return nil }
        let side = well.exitDirection.perpendicular
        return [-0.4, -0.2, 0, 0.2, 0.4].map { share in
            // From just inside, because a wall may touch them.
            let start = well.exit + side * (share * width) - well.exitDirection * 0.03
            var reach = survey.reach(from: start, along: well.exitDirection) {
                $0.id == well.item.id || $0.isLight
            }
            reach.distance = max(reach.distance - 0.03, 0)
            return reach
        }.min { $0.distance < $1.distance }
    }
}

extension Stairs {
    /// What makes them hard to climb.
    public enum Concern: Sendable, Hashable {
        case high(Double)
        case shallow(Double)
        case stride(Double)
        case narrow(Double)

        /// Hardly anybody is allowed to build this.
        var isSerious: Bool {
            switch self {
            case .high(let step): step > 0.205
            case .shallow(let tread): tread < 0.225
            case .stride, .narrow: false
            }
        }

        public func text(_ units: UnitSystem) -> String {
            func length(_ value: Double) -> String { units.smallLength(value) }
            return switch self {
            case .high(let step): "Each step is \(length(step)) high, and \(length(0.2)) is the usual limit"
            case .shallow(let tread):
                "Each step is only \(length(tread)) deep, and \(length(0.23)) is the usual minimum"
            case .stride(let stride):
                stride > 0.63
                    ? "The steps are long for a normal stride" : "The steps are short for a normal stride"
            case .narrow(let width):
                "The stairs are only \(length(width)) wide, and \(length(0.8)) is the usual minimum"
            }
        }
    }

    /// Measured against what is usual in homes: DIN 18065 asks for steps up to 20 cm high and at least
    /// 23 cm deep, 80 cm of width, and 59 to 65 cm for two steps up and one ahead.
    public var concerns: [Concern] {
        var concerns: [Concern] = []
        if step > 0.2005 { concerns.append(.high(step)) }
        if tread < 0.2295 { concerns.append(.shallow(tread)) }
        if concerns.isEmpty, stride < 0.5895 || stride > 0.6505 { concerns.append(.stride(stride)) }
        if width < 0.7995 { concerns.append(.narrow(width)) }
        return concerns
    }
}

extension StairWell {
    /// The parts of the opening as if they were things on the floor.
    var openings: [PlacedItem] {
        holes.compactMap { hole in
            guard hole.count == 4 else { return nil }
            return PlacedItem(
                catalogID: "", floor: above, position: hole.reduce(.zero, +) / 4, angle: item.angle,
                size: [(hole[1] - hole[0]).length, 2, (hole[2] - hole[1]).length])
        }
    }
}
