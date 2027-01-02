import Foundation
import SDCatalog
import SDCore

extension Shaper {
    mutating func table(_ table: Shape.Table, _ w: Double, _ h: Double, _ d: Double) {
        let thick = min(max(min(w, d) * 0.035, 0.018), 0.04)
        let under = h - thick
        tableTop(.top, table.top, w, d, under...h)
        let leg = min(max(min(w, d, h) * 0.05, 0.016), 0.06)
        let isRound = table.top == .oval
        // Legs of a round table stand where its edge is, not in the corners.
        let inset = isRound ? min(w, d) * 0.16 : leg * 0.9
        switch table.legs {
        case .straight:
            for x in [-1.0, 1] {
                for z in [-1.0, 1] {
                    let (x, z) = (x * (w / 2 - inset - leg / 2), z * (d / 2 - inset - leg / 2))
                    box(.legs, x - leg / 2...x + leg / 2, 0...under, z - leg / 2...z + leg / 2)
                }
            }
            if h > 0.6, table.drawers == 0, !isRound {
                // The rails under the top.
                let (x, z) = (w / 2 - inset - leg / 2, d / 2 - inset - leg / 2)
                for side in [-1.0, 1] {
                    box(.legs, -x...x, under - 0.08...under, side * z - 0.01...side * z + 0.01)
                    box(.legs, side * x - 0.01...side * x + 0.01, under - 0.08...under, -z...z)
                }
            }
        case .splayed:
            legs(
                width: w, depth: d, height: under, inset: isRound ? inset * 0.75 : inset, radius: leg * 0.45,
                foot: leg * 0.28, splay: min(h * 0.14, min(w, d) * 0.15))
        case .pedestal:
            let foot = min(w, d) * 0.3
            let copies = w > d * 1.7 ? [-w * 0.27, w * 0.27] : [0]
            for x in copies {
                lathe(
                    .legs, x: x,
                    [
                        (0, 0), (foot - 0.004, 0), (foot, 0.006), (foot, 0.014), (foot * 0.9, 0.022),
                        (foot * 0.3, 0.045), (leg * 0.8, 0.1), (leg * 0.7, h * 0.5), (leg * 0.8, h * 0.86),
                        (foot * 0.5, under), (0, under),
                    ], segments: 32)
            }
        case .frame:
            let bar = leg * 0.7
            for side in [-1.0, 1] {
                let x = side * (w / 2 - bar - 0.02)
                let z = d / 2 - bar - 0.02
                for end in [-1.0, 1] {
                    box(.legs, x - bar / 2...x + bar / 2, 0...under, end * z - bar / 2...end * z + bar / 2)
                }
                box(.legs, x - bar / 2...x + bar / 2, 0...bar, -z...z)
                box(.legs, x - bar / 2...x + bar / 2, under - bar...under, -z...z)
            }
        case .trestle:
            for side in [-1.0, 1] {
                let x = side * w * 0.34
                let z = d / 2 - leg - 0.03
                for end in [-1.0, 1] {
                    rod(.legs, [x, 0.008, end * z], [x, under, end * z * 0.35], radius: leg * 0.42)
                }
                box(.legs, x - leg * 0.45...x + leg * 0.45, h * 0.3...h * 0.3 + leg * 0.8, -z * 0.8...z * 0.8)
            }
            box(.legs, -w * 0.34...w * 0.34, h * 0.3...h * 0.3 + leg * 0.8, -leg * 0.3...leg * 0.3)
        case .block:
            for side in [-1.0, 1] {
                let x = side * (w / 2 - thick)
                box(.legs, min(x, side * w / 2)...max(x, side * w / 2), 0...under, -d / 2...d / 2)
            }
        }
        if table.hasShelf {
            let y = h * 0.28
            let gap = table.legs == .block ? thick : inset + leg * 0.3
            tableTop(.top, table.top, w - 2 * gap, d - 2 * gap, y - thick * 0.7...y)
        }
        guard table.drawers > 0 else { return }
        let tall = min(0.13, under * 0.35)
        let half = w / 2 - (table.legs == .block ? thick : inset + leg)
        box(.body, -half...half, under - tall...under, -d / 2 + 0.03...d / 2 - 0.03)
        let width = half * 2 / Double(table.drawers)
        for index in 0..<table.drawers {
            let left = -half + Double(index) * width
            box(
                .front, left + 0.002...left + width - 0.002, under - tall + 0.004...under - 0.004,
                d / 2 - 0.03...d / 2 - 0.016)
            sphere(.handles, [left + width / 2, under - tall / 2, d / 2 - 0.01], radius: 0.009, segments: 10)
        }
    }

    private mutating func tableTop(
        _ slot: Slot, _ shape: Shape.Table.Top, _ w: Double, _ d: Double, _ y: Span
    ) {
        switch shape {
        case .rectangle: box(slot, -w / 2...w / 2, y, -d / 2...d / 2, round: 0.004)
        case .rounded: plate(slot, Self.roundedRectangle(w, d, radius: min(w, d) * 0.2), y: y)
        case .oval:
            plate(
                slot,
                (0..<48).map { step in
                    let angle = 2 * .pi * Double(step) / 48
                    return [cos(angle) * w / 2, sin(angle) * d / 2]
                }, y: y)
        }
    }

    // MARK: Cabinets

    mutating func cabinet(_ cabinet: Shape.Cabinet, _ w: Double, _ h: Double, _ d: Double) {
        let board = min(0.018, w * 0.05)
        let handle = cabinet.hasHandles ? Cabinet.handleDepth : 0
        let front = d / 2 - handle
        let caseFront = front - (cabinet.doorDepth > 0 ? max(cabinet.doorDepth, board) : 0)
        let lid = cabinet.hasTop ? Cabinet.topThickness : 0
        let base = cabinet.standHeight(h)
        let top = h - lid
        if lid > 0 { box(.top, -w / 2...w / 2, top...h, -d / 2...d / 2 - handle * 0.3) }
        let side = cabinet.hasTop ? w / 2 - 0.004 : w / 2
        let low = base + board
        let high = top - board
        for (left, right) in solidParts(of: cabinet, side: side) {
            let isWhole = right - left > side * 2 - 1e-6
            stand(
                cabinet, isWhole ? -w / 2...w / 2 : left...right, base, d: d, handle: handle,
                caseFront: caseFront)
            box(.body, left...right, base...low, -d / 2...caseFront, round: 0.001)
        }
        if cabinet.isOpenAbove == true {
            box(.body, -side...side, high...top, caseFront - 0.06...caseFront, round: 0.001)
        } else {
            box(.body, -side...side, high...top, -d / 2...caseFront, round: 0.001)
        }
        let columns = cabinet.columns
        for (x, isOnFloor) in [
            (-side, columns.first?.hasSpace == true), (side - board, columns.last?.hasSpace == true),
        ] {
            box(
                .body, x...x + board,
                (isOnFloor ? 0 : low)...high + (cabinet.isOpenAbove == true ? board : 0),
                -d / 2...caseFront, round: 0.001)
        }
        if cabinet.hasBack, !columns.contains(where: \.hasSpace) {
            box(.body, -side + board...side - board, low...high, -d / 2...(-d / 2 + 0.006), round: 0)
        }

        let total = columns.reduce(0) { $0 + $1.width }
        var left = -side
        for (index, column) in columns.enumerated() {
            let right = left + column.width / total * side * 2
            if index > 0 {
                box(.body, left - board / 2...left + board / 2, low...high, -d / 2...caseFront, round: 0.001)
            }
            let share = column.rows.reduce(0) { $0 + $1.height }
            var above = top
            for (row, cell) in column.rows.enumerated() {
                let below = above - cell.height / share * (top - base)
                if row > 0 {
                    box(
                        .body, left + board...right - board, above - board / 2...above + board / 2,
                        -d / 2...caseFront - 0.002, round: 0.001)
                }
                if cabinet.hasBack, columns.contains(where: \.hasSpace), cell.fill != .space {
                    box(
                        .body, left + board / 2...right - board / 2, below...above,
                        -d / 2...(-d / 2 + 0.006), round: 0)
                }
                fill(cabinet, cell.fill, x: left...right, y: below...above, d: d, caseFront, front, index)
                above = below
            }
            left = right
        }
        if cabinet.isShownOpen != true {
            doors(cabinet, side: side, y: base...top, z: caseFront...front)
        }
    }

    /// Columns that stand on the floor, as far as they are next to each other.
    private func solidParts(of cabinet: Shape.Cabinet, side: Double) -> [(Double, Double)] {
        let total = cabinet.columns.reduce(0) { $0 + $1.width }
        var parts: [(Double, Double)] = []
        var left = -side
        var isJoined = false
        for column in cabinet.columns {
            let right = left + column.width / total * side * 2
            if column.hasSpace {
                isJoined = false
            } else if isJoined {
                parts[parts.count - 1].1 = right
            } else {
                parts.append((left, right))
                isJoined = true
            }
            left = right
        }
        return parts
    }

    /// What a cabinet stands on.
    private mutating func stand(
        _ cabinet: Shape.Cabinet, _ x: Span, _ base: Double, d: Double, handle: Double, caseFront: Double
    ) {
        let width = x.upperBound - x.lowerBound
        switch cabinet.base {
        case .none: break
        case .plinth:
            // Plinths of cabinets in a row look like one.
            let inset = cabinet.baseHeight == nil ? 0.01 : 0
            box(
                cabinet.baseHeight == nil ? .body : .legs, x.lowerBound + inset...x.upperBound - inset,
                0...base, -d / 2...caseFront - (cabinet.baseHeight == nil ? 0.03 : 0.045), round: 0.001)
        case .legs:
            guard x.lowerBound + x.upperBound < 1e-6 else {
                // Only a part of a cabinet, such as the drawers of a desk.
                for x in [x.lowerBound + 0.05, x.upperBound - 0.05] {
                    for z in [-d / 2 + 0.05, caseFront - 0.05] {
                        cylinder(.legs, x: x, z: z, y: 0...base, radius: 0.014)
                    }
                }
                return
            }
            legs(
                width: width, depth: d - handle, height: base, inset: 0.05, radius: 0.016, foot: 0.01,
                splay: 0.015, z: -handle / 2)
            if width > 1.4 { rod(.legs, [0, 0, 0], [0, base, 0], radius: 0.014) }
        case .castors:
            for x in [x.lowerBound + 0.04, x.upperBound - 0.04] {
                for z in [-d / 2 + 0.04, d / 2 - handle - 0.04] {
                    sphere(.legs, [x, 0.025, z], radius: 0.022, height: 0.05, segments: 12)
                    cylinder(.legs, x: x, z: z, y: 0.04...base, radius: 0.006)
                }
            }
        }
    }

    /// What is in one compartment.
    private mutating func fill(
        _ cabinet: Shape.Cabinet, _ fill: Shape.Cabinet.Fill, x: Span, y: Span, d: Double,
        _ caseFront: Double,
        _ front: Double, _ column: Int
    ) {
        switch fill {
        case .open, .space: break
        case .rail:
            let height = y.upperBound - 0.07
            rod(
                .metal, [x.lowerBound + 0.018, height, 0], [x.upperBound - 0.018, height, 0], radius: 0.0125,
                segments: 12)
        case .door, .glassDoor, .drawer, .panel:
            guard cabinet.doors != nil else {
                fronts(cabinet, fill, x: x, y: y, z: caseFront...front, opensRight: column % 2 == 1)
                return
            }
            // Behind doors, drawers stand back and have no handles.
            var inside = cabinet
            inside.handle = .none
            fronts(
                inside, fill, x: x.lowerBound + 0.02...x.upperBound - 0.02,
                y: y.lowerBound + 0.012...y.upperBound - 0.012, z: caseFront - 0.03...caseFront - 0.012,
                opensRight: false)
        }
    }

    /// Doors over the whole height.
    private mutating func doors(_ cabinet: Shape.Cabinet, side: Double, y: Span, z: Span) {
        switch cabinet.doors {
        case nil: break
        case .hinged:
            let total = cabinet.columns.reduce(0) { $0 + $1.width }
            var left = -side
            for (index, column) in cabinet.columns.enumerated() {
                let right = left + column.width / total * side * 2
                fronts(cabinet, .door, x: left...right, y: y, z: z, opensRight: index % 2 == 1)
                left = right
            }
        case .sliding:
            let count = Cabinet.slidingDoors(side * 2)
            let overlap = 0.03
            let width = (side * 2 + overlap * Double(count - 1)) / Double(count)
            for index in 0..<count {
                let left = -side + Double(index) * (width - overlap)
                // Every second one runs behind the others.
                let back = index % 2 == 0 ? z.upperBound - 0.022 : z.lowerBound + 0.008
                box(
                    .front, left + 0.001...left + width - 0.001, y.lowerBound + 0.006...y.upperBound - 0.006,
                    back...back + 0.018, round: 0.002)
                for edge in [left + 0.001, left + width - 0.019] {
                    box(
                        .handles, edge...edge + 0.018, y.lowerBound + 0.006...y.upperBound - 0.006,
                        back...back + 0.022, round: 0.002)
                }
            }
            for height in [y.lowerBound...y.lowerBound + 0.006, y.upperBound - 0.006...y.upperBound] {
                box(.handles, -side...side, height, z, round: 0)
            }
        }
    }

    private mutating func fronts(
        _ cabinet: Shape.Cabinet, _ fill: Shape.Cabinet.Fill, x: Span, y: Span, z: Span, opensRight: Bool
    ) {
        let width = x.upperBound - x.lowerBound
        let leaves = fill == .door || fill == .glassDoor ? Cabinet.leaves(width) : 1
        for leaf in 0..<leaves {
            let left = x.lowerBound + Double(leaf) * width / Double(leaves)
            let x = left + 0.0015...left + width / Double(leaves) - 0.0015
            let y = y.lowerBound + 0.0015...y.upperBound - 0.0015
            if fill == .glassDoor {
                let rim = 0.045
                box(.front, x, y.lowerBound...y.lowerBound + rim, z)
                box(.front, x, y.upperBound - rim...y.upperBound, z)
                box(.front, x.lowerBound...x.lowerBound + rim, y, z)
                box(.front, x.upperBound - rim...x.upperBound, y, z)
                let middle = (z.lowerBound + z.upperBound) / 2
                box(
                    .glass, x.lowerBound + rim...x.upperBound - rim, y.lowerBound + rim...y.upperBound - rim,
                    middle - 0.002...middle + 0.002, round: 0)
            } else {
                box(.front, x, y, z, round: 0.002)
            }
            guard cabinet.handle != .none, fill != .panel else { continue }
            let center = (x.lowerBound + x.upperBound) / 2
            let out = z.upperBound + 0.018
            if fill == .drawer {
                let tall = y.upperBound - y.lowerBound
                let height = tall > 0.3 ? y.upperBound - 0.06 : (y.lowerBound + y.upperBound) / 2
                let half = min(0.09, width * 0.22)
                if cabinet.handle == .knob {
                    sphere(.handles, [center, height, z.upperBound + 0.01], radius: 0.01, segments: 10)
                } else {
                    pull([center - half, height, out], [center + half, height, out], z.upperBound)
                }
            } else {
                // Handles of a pair of doors are next to each other.
                let isRight = leaves == 2 ? leaf == 0 : !opensRight
                let edge = isRight ? x.upperBound - 0.035 : x.lowerBound + 0.035
                let half = min(0.08, (y.upperBound - y.lowerBound) * 0.2)
                let height: Double
                if cabinet.base == .none, y.upperBound < 1.2 {
                    height = y.lowerBound + 0.05 + half
                } else if y.upperBound < 1.1 {
                    height = y.upperBound - 0.05 - half
                } else {
                    height = min(max(1.05, y.lowerBound + 0.05 + half), y.upperBound - 0.05 - half)
                }
                if cabinet.handle == .knob {
                    sphere(.handles, [edge, height, z.upperBound + 0.01], radius: 0.01, segments: 10)
                } else {
                    pull([edge, height - half, out], [edge, height + half, out], z.upperBound)
                }
            }
        }
    }

    /// A bar handle with two short posts.
    mutating func pull(
        _ start: SIMD3<Double>, _ end: SIMD3<Double>, _ surface: Double, radius: Double = 0.004
    ) {
        let inset = (end - start) * 0.1
        rod(.handles, start, end, radius: radius, segments: 8)
        for point in [start + inset, end - inset] {
            rod(.handles, [point.x, point.y, surface], point, radius: radius * 0.8, segments: 6)
        }
    }

    mutating func coatRack(_ w: Double, _ h: Double, _ d: Double) {
        let radius = min(w, d) / 2
        for leg in 0..<3 {
            let angle = Double(leg) * 2 * .pi / 3
            let out: SIMD3<Double> = [sin(angle) * (radius - 0.02), 0.006, cos(angle) * (radius - 0.02)]
            rod(.frame, out, [0, h * 0.22, 0], radius: 0.013, to: 0.016)
        }
        cylinder(.frame, y: h * 0.15...h, radius: 0.019, top: 0.014)
        for (level, count) in [(h * 0.94, 4), (h * 0.74, 3)] {
            for hook in 0..<count {
                let angle = (Double(hook) + 0.5) * 2 * .pi / Double(count)
                let reach = radius - 0.016
                let out: SIMD3<Double> = [sin(angle) * reach, h * 0.05, cos(angle) * reach]
                rod(.frame, [0, level, 0], [0, level, 0] + out, radius: 0.009)
                sphere(.frame, [0, level, 0] + out, radius: 0.014, segments: 10)
            }
        }
    }

    // MARK: Beds

    mutating func bed(_ bed: Shape.Bed, _ w: Double, _ h: Double, _ d: Double) {
        let hasHead = bed.headboard != .none
        let top = hasHead ? min(0.54, h - 0.15) : h - 0.1
        let head = hasHead ? (bed.headboard == .upholstered ? 0.1 : 0.045) : 0.0
        let back = -d / 2 + head
        switch bed.headboard {
        case .none: break
        case .panel: box(.frame, -w / 2...w / 2, 0...h, -d / 2...back, round: 0.006)
        case .upholstered:
            let panels = w > 1.3 ? 2 : 1
            for panel in 0..<panels {
                let left = -w / 2 + Double(panel) * w / Double(panels)
                cushion(
                    .frame, left...left + w / Double(panels), 0.05...h, -d / 2 + 0.005...back - 0.01,
                    radius: 0.03,
                    puff: 0.008)
            }
        case .slats:
            for x in [-w / 2 + 0.022, w / 2 - 0.022] {
                box(.frame, x - 0.022...x + 0.022, 0...h, -d / 2...back)
            }
            box(.frame, -w / 2...w / 2, h - 0.07...h - 0.01, -d / 2 + 0.008...back - 0.008)
            let count = Int(w / 0.11)
            for index in 1..<count {
                let x = -w / 2 + w * Double(index) / Double(count)
                box(.frame, x - 0.016...x + 0.016, 0.3...h - 0.05, -d / 2 + 0.014...back - 0.014)
            }
        }
        let leg = bed.hasDrawers ? 0.03 : 0.15
        let rail = top - 0.2
        box(.frame, -w / 2...w / 2, leg...rail, back...d / 2, round: 0.008)
        if bed.hasDrawers {
            box(.frame, -w / 2 + 0.03...w / 2 - 0.03, 0...leg, back...d / 2 - 0.03)
            for side in [-1.0, 1] {
                for end in [0.0, 1] {
                    let long = (d / 2 - back) / 2
                    let z = back + end * long + long / 2
                    let (x, y) = (side * (w / 2 - 0.002), rail - 0.05)
                    rod(.handles, [x, y, z - 0.08], [x, y, z + 0.08], radius: 0.002)
                }
            }
        } else {
            legs(
                width: w, depth: d / 2 - back, height: leg, inset: 0.08, radius: 0.024, z: (d / 2 + back) / 2)
        }
        bedding(
            x: -w / 2 + 0.015...w / 2 - 0.015, y: rail - 0.02...top, z: back + 0.005...d / 2 - 0.015,
            pillows: bed.pillows)
    }

    private mutating func bedding(x: Span, y: Span, z: Span, pillows: Int) {
        let width = x.upperBound - x.lowerBound
        let top = y.upperBound
        cushion(.bedding, x, y.lowerBound...top - 0.04, z, radius: 0.05, puff: 0.004)
        let fold = z.lowerBound + min((z.upperBound - z.lowerBound) * 0.32, 0.62)
        cushion(
            .blanket, x.lowerBound - 0.008...x.upperBound + 0.008, top - 0.15...top - 0.008,
            fold...z.upperBound + 0.008,
            radius: 0.04, puff: 0.007)
        cushion(
            .bedding, x.lowerBound - 0.01...x.upperBound + 0.01, top - 0.14...top - 0.002,
            fold - 0.02...fold + 0.17,
            radius: 0.03, puff: 0.002)
        for pillow in 0..<pillows {
            let each = width / Double(pillows)
            let center = x.lowerBound + each * (Double(pillow) + 0.5)
            let half = min(each * 0.45, 0.36)
            at([center, top - 0.035, z.lowerBound + 0.25], tilted: -0.16) {
                $0.cushion(.bedding, -half...half, 0.01...0.085, -0.2...0.2, radius: 0.042, puff: 0.025)
            }
        }
    }

    mutating func bunkBed(_ w: Double, _ h: Double, _ d: Double) {
        let post = 0.06
        for x in [-w / 2, w / 2 - post] {
            for z in [-d / 2, d / 2 - post] { box(.frame, x...x + post, 0...h, z...z + post) }
        }
        let upper = h - 0.45
        for base in [0.22, upper] {
            for x in [-w / 2 + 0.015, w / 2 - 0.045] {
                box(.frame, x...x + 0.03, base...base + 0.14, -d / 2 + post...d / 2 - post)
            }
            for z in [-d / 2 + 0.015, d / 2 - 0.045] {
                box(.frame, -w / 2 + post...w / 2 - post, base...base + 0.14, z...z + 0.03)
                box(.frame, -w / 2 + post...w / 2 - post, base + 0.27...base + 0.35, z...z + 0.03)
            }
            bedding(
                x: -w / 2 + 0.06...w / 2 - 0.06, y: base + 0.05...base + 0.24,
                z: -d / 2 + 0.06...d / 2 - 0.06,
                pillows: 1)
        }
        for x in [-w / 2 + 0.015, w / 2 - 0.045] {
            for y in [0.24, 0.36] {
                box(
                    .frame, x...x + 0.03, upper + y...upper + y + 0.06,
                    -d / 2 + post...d / 2 - post - (x > 0 ? 0.45 : 0))
            }
        }
        // The ladder is on the open part of the long side.
        for z in [d / 2 - post - 0.42, d / 2 - post - 0.04] {
            box(.legs, w / 2 - 0.03...w / 2, 0...h - 0.05, z...z + 0.035)
        }
        for step in 1...5 {
            let y = Double(step) * (upper + 0.14) / 5.5
            box(.legs, w / 2 - 0.03...w / 2, y...y + 0.03, d / 2 - post - 0.4...d / 2 - post - 0.02)
        }
    }

    mutating func crib(_ w: Double, _ h: Double, _ d: Double) {
        let post = 0.045
        for x in [-w / 2, w / 2 - post] {
            for z in [-d / 2, d / 2 - post] { box(.frame, x...x + post, 0...h, z...z + post) }
        }
        func side(from a: SIMD3<Double>, to b: SIMD3<Double>) {
            let count = Int(length(b - a) / 0.085)
            for index in 1..<count {
                let p = a + (b - a) * Double(index) / Double(count)
                rod(.frame, [p.x, 0.22, p.z], [p.x, h - 0.05, p.z], radius: 0.007, segments: 8)
            }
            for y in [0.2, h - 0.055] {
                let (low, high) = (pointwiseMin(a, b), pointwiseMax(a, b))
                box(.frame, low.x - 0.013...high.x + 0.013, y...y + 0.045, low.z - 0.013...high.z + 0.013)
            }
        }
        let (x, z) = (w / 2 - post / 2, d / 2 - post / 2)
        side(from: [-x, 0, -z], to: [x, 0, -z])
        side(from: [-x, 0, z], to: [x, 0, z])
        side(from: [-x, 0, -z], to: [-x, 0, z])
        side(from: [x, 0, -z], to: [x, 0, z])
        cushion(.bedding, -x + 0.02...x - 0.02, 0.24...0.35, -z + 0.02...z - 0.02, radius: 0.03, puff: 0.004)
        cushion(
            .blanket, -x + 0.015...x - 0.015, 0.31...0.365, -z * 0.1...z - 0.015, radius: 0.02, puff: 0.006)
        cushion(.bedding, -x * 0.6...x * 0.6, 0.35...0.39, -z + 0.06...(-z + 0.32), radius: 0.02, puff: 0.012)
    }
}
