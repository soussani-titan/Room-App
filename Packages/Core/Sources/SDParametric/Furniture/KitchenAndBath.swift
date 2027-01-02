import Foundation
import SDCatalog
import SDCore

extension Shaper {
    // MARK: Appliances

    mutating func fridge(_ style: Shape.FridgeStyle, _ w: Double, _ h: Double, _ d: Double) {
        let door = 0.06
        let handle = 0.035
        let front = d / 2 - handle
        box(.body, -w / 2...w / 2, 0.02...h, -d / 2...front - door - 0.004, round: 0.006)
        box(.legs, -w / 2 + 0.02...w / 2 - 0.02, 0...0.03, -d / 2 + 0.03...front - door - 0.03)
        let z = front - door...front
        func leaf(_ x: Span, _ y: Span) {
            box(
                .front, x.lowerBound + 0.002...x.upperBound - 0.002,
                y.lowerBound + 0.003...y.upperBound - 0.003, z, round: 0.01)
        }
        func bar(_ x: Double, _ y: Span) {
            pull([x, y.lowerBound, d / 2 - 0.008], [x, y.upperBound, d / 2 - 0.008], front, radius: 0.0075)
        }
        let low = 0.04
        switch style {
        case .single:
            leaf(-w / 2...w / 2, low...h)
            bar(-w / 2 + 0.05, h * 0.5...h * 0.5 + min(0.4, h * 0.3))
        case .combined:
            let split = h * 0.38
            leaf(-w / 2...w / 2, low...split)
            leaf(-w / 2...w / 2, split...h)
            bar(-w / 2 + 0.05, split - 0.34...split - 0.06)
            bar(-w / 2 + 0.05, split + 0.06...split + 0.46)
        case .sideBySide:
            let split = -w * 0.07
            leaf(-w / 2...split, low...h)
            leaf(split...w / 2, low...h)
            bar(split - 0.035, h * 0.35...h * 0.8)
            bar(split + 0.035, h * 0.35...h * 0.8)
            let x = (-w / 2 + split) / 2
            box(.screen, x - 0.08...x + 0.08, h * 0.52...h * 0.68, front - 0.002...front + 0.002)
        case .frenchDoor:
            let split = h * 0.42
            leaf(-w / 2...0, split...h)
            leaf(0...w / 2, split...h)
            leaf(-w / 2...w / 2, low...split * 0.52)
            leaf(-w / 2...w / 2, split * 0.52...split)
            bar(-0.035, split + 0.1...split + 0.6)
            bar(0.035, split + 0.1...split + 0.6)
            for y in [split - 0.06, split * 0.52 - 0.06] {
                pull([-w * 0.38, y, d / 2 - 0.008], [w * 0.38, y, d / 2 - 0.008], front, radius: 0.0075)
            }
        }
    }

    mutating func oven(_ w: Double, _ h: Double, _ d: Double) {
        let front = d / 2 - 0.04
        box(.body, -w / 2 + 0.01...w / 2 - 0.01, 0.005...h - 0.005, -d / 2...front - 0.02)
        let panel = h * 0.17
        box(.front, -w / 2...w / 2, h - panel...h, front - 0.022...front)
        box(.front, -w / 2...w / 2, 0...h - panel - 0.004, front - 0.022...front)
        box(
            .glass, -w / 2 + 0.06...w / 2 - 0.06, 0.06...h - panel - 0.11, front - 0.01...front + 0.001,
            round: 0)
        box(
            .screen, -0.07...0.07, h - panel * 0.72...h - panel * 0.28, front - 0.01...front + 0.001, round: 0
        )
        for x in [-w * 0.35, w * 0.35] {
            cylinderForward(
                .handles, at: [x, h - panel / 2, front], length: 0.022, radius: min(0.022, panel * 0.3))
        }
        let y = h - panel - 0.055
        pull([-w * 0.42, y, d / 2 - 0.007], [w * 0.42, y, d / 2 - 0.007], front, radius: 0.007)
    }

    mutating func hob(_ zones: Int, _ w: Double, _ h: Double, _ d: Double) {
        // Most of a hob is inside of the worktop. Only the glass is above it.
        let glass = min(h, 0.006)
        if h > glass { box(.body, -w / 2 + 0.02...w / 2 - 0.02, 0...h - glass, -d / 2 + 0.02...d / 2 - 0.02) }
        plate(.glass, Self.roundedRectangle(w, d, radius: 0.012, steps: 3), y: h - glass...h - 0.0006)
        let columns = (zones + 1) / 2
        func ring(_ x: Double, _ z: Double, _ r: Double) {
            lathe(
                .metal, x: x, z: z, [(r, h - 0.0008), (r, h), (r - 0.003, h), (r - 0.003, h - 0.0008)],
                segments: 40)
        }
        for index in 0..<zones {
            let column = index / 2
            let x = (Double(column) + 0.5 - Double(columns) / 2) * w / Double(columns) * 0.94
            let isAlone = zones % 2 == 1 && index == zones - 1
            let z = isAlone ? -d * 0.04 : index % 2 == 0 ? -d * 0.24 : d * 0.16
            ring(
                x, z,
                min(
                    w / Double(columns) * 0.4,
                    d * (isAlone ? 0.27 : index % 4 == 0 || index % 4 == 3 ? 0.19 : 0.15)))
        }
        box(.metal, -w * 0.18...w * 0.18, h - 0.0008...h, d * 0.42...d * 0.42 + 0.003, round: 0)
    }

    mutating func hood(_ w: Double, _ h: Double, _ d: Double) {
        let skirt = min(0.05, h * 0.15)
        box(.body, -w / 2...w / 2, 0...skirt, -d / 2...d / 2, round: 0.004)
        let chimney = (w: min(0.28, w * 0.45), d: min(0.26, d * 0.55))
        let neck = skirt + min(0.2, h * 0.3)
        // The sloping part between the skirt and the chimney.
        let low: [SIMD3<Double>] = [
            [-w / 2 + 0.004, skirt, -d / 2], [w / 2 - 0.004, skirt, -d / 2],
            [w / 2 - 0.004, skirt, d / 2 - 0.004],
            [-w / 2 + 0.004, skirt, d / 2 - 0.004],
        ]
        let high: [SIMD3<Double>] = [
            [-chimney.w / 2, neck, -d / 2], [chimney.w / 2, neck, -d / 2],
            [chimney.w / 2, neck, -d / 2 + chimney.d], [-chimney.w / 2, neck, -d / 2 + chimney.d],
        ]
        for index in 0..<4 {
            let next = (index + 1) % 4
            let corners = [low[index], low[next], high[next], high[index]]
            let middle = corners.reduce(SIMD3<Double>.zero, +) / 4
            var out = unit(cross(low[next] - low[index], high[index] - low[index]))
            if (out * (middle - [0, skirt, -d / 2 + 0.1])).sum() < 0 { out = -out }
            add(.body, corners.map { ($0, out, [$0.x, $0.y]) }, [0, 1, 2, 0, 2, 3])
        }
        box(.body, -chimney.w / 2...chimney.w / 2, neck...h, -d / 2...(-d / 2 + chimney.d))
        box(.screen, -0.09...0.09, skirt * 0.3...skirt * 0.7, d / 2 - 0.002...d / 2, round: 0)
        for x in [-w * 0.3, w * 0.3] { cylinder(.light, x: x, z: d * 0.15, y: -0.0...0.003, radius: 0.03) }
    }

    mutating func dishwasher(_ w: Double, _ h: Double, _ d: Double) {
        let front = d / 2 - 0.035
        box(.body, -w / 2...w / 2, 0.02...h, -d / 2...front - 0.03, round: 0.004)
        box(.legs, -w / 2 + 0.02...w / 2 - 0.02, 0...0.09, -d / 2 + 0.03...front - 0.07)
        box(.front, -w / 2 + 0.002...w / 2 - 0.002, 0.1...h - 0.125, front - 0.03...front, round: 0.004)
        box(.front, -w / 2 + 0.002...w / 2 - 0.002, h - 0.121...h - 0.004, front - 0.03...front, round: 0.004)
        box(.screen, w * 0.08...w * 0.3, h - 0.085...h - 0.045, front - 0.004...front + 0.0008, round: 0)
        pull(
            [-w * 0.38, h - 0.17, d / 2 - 0.007], [w * 0.38, h - 0.17, d / 2 - 0.007], front, radius: 0.007)
    }

    mutating func microwave(_ w: Double, _ h: Double, _ d: Double) {
        let front = d / 2 - 0.03
        box(.body, -w / 2...w / 2, 0.01...h, -d / 2...front - 0.015, round: 0.005)
        for x in [-w * 0.4, w * 0.4] { box(.legs, x - 0.015...x + 0.015, 0...0.012, -d * 0.35...d * 0.35) }
        let split = w * 0.26
        box(.front, -w / 2...split - 0.002, 0.01...h, front - 0.017...front)
        box(.front, split + 0.002...w / 2, 0.01...h, front - 0.017...front)
        box(.glass, -w / 2 + 0.035...split - 0.06, 0.05...h - 0.045, front - 0.005...front + 0.001, round: 0)
        pull(
            [split - 0.03, 0.06, d / 2 - 0.006], [split - 0.03, h - 0.05, d / 2 - 0.006], front, radius: 0.006
        )
        let middle = (split + w / 2) / 2
        box(
            .screen, middle - w * 0.08...middle + w * 0.08, h * 0.72...h * 0.86,
            front - 0.005...front + 0.001, round: 0)
        cylinderForward(.handles, at: [middle, h * 0.35, front], length: 0.018, radius: min(0.025, w * 0.06))
    }

    mutating func washer(_ w: Double, _ h: Double, _ d: Double) {
        let front = d / 2 - 0.04
        box(.body, -w / 2...w / 2, 0.015...h, -d / 2...front, round: 0.012)
        for x in [-w / 2 + 0.06, w / 2 - 0.06] {
            for z in [-d / 2 + 0.06, front - 0.06] { cylinder(.legs, x: x, z: z, y: 0...0.02, radius: 0.02) }
        }
        let r = w * 0.27
        at([0, h * 0.5, front - 0.002], tilted: -.pi / 2) {
            $0.lathe(
                .metal, [(r + 0.03, 0), (r + 0.026, 0.018), (r, 0.03), (r - 0.022, 0.026), (r - 0.03, 0.01)],
                segments: 48)
            $0.lathe(
                .glass, [(r - 0.026, 0.016), (r * 0.72, 0.026), (r * 0.4, 0.03), (0, 0.031)], segments: 48)
        }
        box(
            .handles, r + 0.005...r + 0.03, h * 0.5 - 0.04...h * 0.5 + 0.04, front + 0.01...front + 0.036,
            round: 0.006)
        let line = h - 0.13
        box(
            .metal, -w / 2 + 0.012...w / 2 - 0.012, line...line + 0.002, front - 0.002...front + 0.0008,
            round: 0)
        box(.screen, w * 0.1...w * 0.4, h - 0.095...h - 0.045, front - 0.002...front + 0.001, round: 0)
        cylinderForward(.metal, at: [0, h - 0.07, front], length: 0.02, radius: 0.028)
        box(.metal, -w * 0.43...(-w * 0.16), h - 0.1...h - 0.04, front - 0.002...front + 0.0008, round: 0)
    }

    // MARK: Water

    /// A tap that stands at `origin` and reaches forward.
    private mutating func tap(_ origin: SIMD3<Double>, height: Double, reach: Double) {
        let r = min(0.013, height * 0.09)
        cylinderAt(.metal, origin, height: 0.012, radius: r * 1.8)
        let arch = reach / 2
        let straight = max(height - arch - r, 0.02)
        var path: [SIMD3<Double>] = [origin, origin + [0, straight, 0]]
        for step in 1...10 {
            let angle = Double(step) / 10 * .pi
            path.append(origin + [0, straight + sin(angle) * arch, arch - cos(angle) * arch])
        }
        path.append(path[path.count - 1] - [0, min(0.03, straight * 0.4), 0])
        tube(.metal, path, radius: r)
        rod(.metal, origin + [0, 0.05, 0], origin + [r * 4.5, 0.075, 0], radius: r * 0.5)
    }

    private mutating func cylinderAt(_ slot: Slot, _ p: SIMD3<Double>, height: Double, radius: Double) {
        cylinder(slot, x: p.x, z: p.z, y: p.y...p.y + height, radius: radius)
    }

    /// A worktop with a rectangular hole for each bowl, and the bowls.
    private mutating func worktop(
        _ slot: Slot, bowls: [Span], depth: Span, x: Span, z: Span, y: Span, deep: Double, bowl: Slot
    ) {
        box(slot, x, y, z.lowerBound...depth.lowerBound, round: 0.002)
        box(slot, x, y, depth.upperBound...z.upperBound, round: 0.002)
        var left = x.lowerBound
        for span in bowls {
            box(slot, left...span.lowerBound, y, depth, round: 0)
            left = span.upperBound
            let rim = 0.006
            let low = y.upperBound - deep
            let tall = low...y.upperBound + 0.002
            box(
                bowl, span.lowerBound - rim...span.lowerBound + rim, tall,
                depth.lowerBound - rim...depth.upperBound + rim, round: 0.002)
            box(
                bowl, span.upperBound - rim...span.upperBound + rim, tall,
                depth.lowerBound - rim...depth.upperBound + rim, round: 0.002)
            box(bowl, span, tall, depth.lowerBound - rim...depth.lowerBound + rim, round: 0.002)
            box(bowl, span, tall, depth.upperBound - rim...depth.upperBound + rim, round: 0.002)
            box(bowl, span, low...low + 0.006, depth, round: 0)
            cylinder(
                .metal, x: (span.lowerBound + span.upperBound) / 2,
                z: (depth.lowerBound + depth.upperBound) / 2,
                y: low...low + 0.009, radius: 0.035)
        }
        box(slot, left...x.upperBound, y, depth, round: 0)
    }

    mutating func worktop(_ worktop: Shape.Worktop, _ w: Double, _ h: Double, _ d: Double) {
        let holes = worktop.holes.map { hole in
            (
                x: hole.x.lowerBound - w / 2...hole.x.upperBound - w / 2,
                z: hole.z.lowerBound - d / 2...hole.z.upperBound - d / 2
            )
        }.filter { $0.x.lowerBound > -w / 2 && $0.x.upperBound < w / 2 }
        var left = -w / 2
        for hole in holes {
            let (back, front) = (max(hole.z.lowerBound, -d / 2), min(hole.z.upperBound, d / 2))
            guard hole.x.lowerBound > left, back < front else { continue }
            box(.top, left...hole.x.lowerBound, 0...h, -d / 2...d / 2, round: 0.001)
            if back > -d / 2 { box(.top, hole.x, 0...h, -d / 2...back, round: 0.001) }
            if front < d / 2 { box(.top, hole.x, 0...h, front...d / 2, round: 0.001) }
            left = hole.x.upperBound
        }
        box(.top, left...w / 2, 0...h, -d / 2...d / 2, round: 0.001)
    }

    /// Hangs in a hole: the rim lies on the worktop, the bowls are below, and the tap is above.
    mutating func insetSink(_ bowls: Int, _ w: Double, _ h: Double, _ d: Double) {
        let tapHeight = min(0.32, h * 0.62)
        let rim = h - tapHeight
        let back = -d / 2 + 0.075
        let wall = 0.014
        let wide = (w - wall * Double(bowls + 1)) / Double(bowls)
        let depth = back...d / 2 - wall
        let top = rim - 0.002...rim
        box(.basin, -w / 2...w / 2, top, -d / 2...back, round: 0.0005)
        box(.basin, -w / 2...w / 2, top, depth.upperBound...d / 2, round: 0.0005)
        for index in 0...bowls {
            let x = -w / 2 + Double(index) * (wide + wall)
            box(.basin, x...x + wall, top, depth, round: 0.0005)
        }
        for index in 0..<bowls {
            let x = -w / 2 + wall + Double(index) * (wide + wall)
            let span = x...x + wide
            let tall = 0...rim
            let side = 0.003
            box(.basin, span.lowerBound - side...span.lowerBound, tall, depth, round: 0)
            box(.basin, span.upperBound...span.upperBound + side, tall, depth, round: 0)
            box(.basin, span, tall, depth.lowerBound - side...depth.lowerBound, round: 0)
            box(.basin, span, tall, depth.upperBound...depth.upperBound + side, round: 0)
            box(.basin, span, 0...0.004, depth, round: 0)
            cylinder(
                .metal, x: x + wide / 2, z: (depth.lowerBound + depth.upperBound) / 2, y: 0.002...0.007,
                radius: 0.04)
        }
        tap([0, rim, -d / 2 + 0.035], height: tapHeight, reach: min(0.2, d * 0.42))
    }

    mutating func kitchenSink(_ bowls: Int, _ w: Double, _ h: Double, _ d: Double) {
        let counter = min(0.9, h * 0.75)
        let top = 0.038
        at([0, 0, -0.01]) {
            $0.cabinet(
                Shape.Cabinet.grid(max(Int((w / 0.6).rounded()), 1), [.init(.door)], handle: .bar), w,
                counter - top, d - 0.02)
        }
        let wide = min(0.4, (w - 0.16) / Double(bowls) - 0.03)
        let spans = (0..<bowls).map { index -> Span in
            let x = (Double(index) - Double(bowls - 1) / 2) * (wide + 0.04)
            return x - wide / 2...x + wide / 2
        }
        worktop(
            .top, bowls: spans, depth: -d * 0.24...d * 0.34, x: -w / 2...w / 2, z: -d / 2...d / 2,
            y: counter - top...counter, deep: 0.19, bowl: .basin)
        tap([0, counter, -d * 0.36], height: h - counter, reach: min(0.22, d * 0.4))
    }

    mutating func toilet(_ isWallHung: Bool, _ w: Double, _ h: Double, _ d: Double) {
        let seat = isWallHung ? h : min(0.42, h * 0.55)
        let tank = isWallHung ? 0.0 : min(0.17, d * 0.27)
        let back = -d / 2 + tank
        let long = d / 2 - back
        let z = (back + d / 2) / 2
        let low = 0.0
        func ring(_ wide: Double, _ deep: Double, _ y: Double, _ shift: Double = 0) -> Ring {
            Ring(width: w * wide, depth: long * deep, y: y, z: z + shift, power: 2.5)
        }
        loft(
            .basin,
            [
                ring(0.01, 0.01, low),
                ring(
                    isWallHung ? 0.5 : 0.62, isWallHung ? 0.55 : 0.78, low,
                    isWallHung ? -long * 0.2 : -long * 0.1),
                ring(
                    isWallHung ? 0.68 : 0.64, isWallHung ? 0.72 : 0.8, low + 0.06,
                    isWallHung ? -long * 0.13 : -long * 0.095),
                ring(0.84, 0.9, seat - 0.13, -long * 0.045), ring(0.98, 0.99, seat - 0.045),
                ring(0.98, 0.99, seat - 0.03),
                ring(0.7, 0.72, seat - 0.03), ring(0.5, 0.5, seat - 0.14), ring(0.01, 0.01, seat - 0.18),
            ], segments: 40)
        // Seat and lid, closed.
        loft(
            .seat,
            [
                ring(0.5, 0.5, seat - 0.03), ring(1, 0.97, seat - 0.03, long * 0.012),
                ring(1, 0.97, seat - 0.008, long * 0.012),
                ring(0.9, 0.87, seat, long * 0.01), ring(0.01, 0.01, seat),
            ], segments: 40)
        guard !isWallHung else {
            box(.basin, -w * 0.3...w * 0.3, low + 0.02...seat - 0.04, -d / 2...(-d / 2 + 0.12), round: 0.02)
            return
        }
        cushion(.basin, -w / 2...w / 2, seat - 0.05...h - 0.03, -d / 2...back + 0.005, radius: 0.025, puff: 0)
        cushion(.basin, -w / 2...w / 2, h - 0.032...h - 0.006, -d / 2...back + 0.006, radius: 0.01, puff: 0)
        cylinder(.metal, z: -d / 2 + tank / 2, y: h - 0.01...h, radius: 0.022)
    }

    mutating func bidet(_ w: Double, _ h: Double, _ d: Double) {
        let rim = h - 0.1
        func ring(_ wide: Double, _ deep: Double, _ y: Double, _ shift: Double = 0) -> Ring {
            Ring(width: w * wide, depth: d * deep, y: y, z: d * shift, power: 2.5)
        }
        loft(
            .basin,
            [
                ring(0.01, 0.01, 0), ring(0.62, 0.78, 0, -0.1), ring(0.64, 0.8, 0.06, -0.095),
                ring(0.86, 0.91, rim - 0.1, -0.04),
                ring(1, 1, rim - 0.02), ring(0.99, 0.99, rim), ring(0.8, 0.66, rim, 0.08),
                ring(0.72, 0.58, rim - 0.06, 0.08),
                ring(0.4, 0.3, rim - 0.11, 0.06), ring(0.01, 0.01, rim - 0.115, 0.06),
            ], segments: 40)
        tap([0, rim - 0.002, -d * 0.36], height: 0.095, reach: 0.09)
    }

    /// A basin that stands on or hangs under `rim`.
    private mutating func bowl(
        x: Double, z: Double, width: Double, depth: Double, rim: Double, deep: Double, power: Double = 3
    ) {
        func ring(_ share: Double, _ y: Double) -> Ring {
            Ring(width: width * share, depth: depth * share, y: y, x: x, z: z, power: power)
        }
        loft(
            .basin,
            [
                ring(0.01, rim - deep), ring(0.6, rim - deep), ring(0.8, rim - deep * 0.75),
                ring(0.96, rim - deep * 0.2),
                ring(1, rim - 0.006), ring(0.99, rim), ring(0.95, rim), ring(0.92, rim - deep * 0.22),
                ring(0.75, rim - deep * 0.68), ring(0.45, rim - deep * 0.84), ring(0.01, rim - deep * 0.86),
            ], segments: 40)
        cylinder(.metal, x: x, z: z, y: rim - deep * 0.87...rim - deep * 0.83, radius: 0.022)
    }

    mutating func washbasin(_ hasTap: Bool, _ w: Double, _ h: Double, _ d: Double) {
        let rim = hasTap ? h * 0.55 : h
        let shelf = d * 0.22
        bowl(x: 0, z: shelf / 2, width: w, depth: d - shelf, rim: rim, deep: rim - 0.005, power: 3.5)
        cushion(
            .basin, -w / 2 + 0.01...w / 2 - 0.01, rim * 0.3...rim, -d / 2...(-d / 2 + shelf + d * 0.1),
            radius: 0.02, puff: 0)
        guard hasTap else { return }
        tap([0, rim, -d / 2 + shelf * 0.5], height: h - rim, reach: d * 0.28)
    }

    mutating func vanity(_ basins: Int, _ w: Double, _ h: Double, _ d: Double) {
        let counter = h - 0.28
        let column = Shape.Cabinet.Column([.init(.drawer), .init(.drawer)])
        cabinet(Shape.Cabinet(Array(repeating: column, count: basins), base: .none), w, counter - 0.02, d)
        box(.top, -w / 2...w / 2, counter - 0.02...counter, -d / 2...d / 2)
        for index in 0..<basins {
            let x = (Double(index) + 0.5) * w / Double(basins) - w / 2
            let wide = min(w / Double(basins) * 0.72, 0.5)
            bowl(x: x, z: d * 0.08, width: wide, depth: min(d * 0.7, 0.36), rim: counter + 0.12, deep: 0.118)
            tap([x, counter, -d * 0.38], height: 0.27, reach: min(0.15, d * 0.32))
        }
    }

    mutating func bathtub(_ isFreestanding: Bool, _ w: Double, _ h: Double, _ d: Double) {
        let power = isFreestanding ? 2.5 : 5.0
        func ring(_ wide: Double, _ deep: Double, _ y: Double) -> Ring {
            Ring(width: wide, depth: deep, y: y, power: power)
        }
        let rim = isFreestanding ? 0.02 : 0.06
        if isFreestanding {
            loft(
                .basin,
                [
                    ring(0.01, 0.01, 0), ring(w * 0.8, d * 0.74, 0), ring(w * 0.84, d * 0.78, 0.03),
                    ring(w * 0.92, d * 0.9, h * 0.5),
                    ring(w - 0.004, d - 0.004, h - 0.015), ring(w, d, h - 0.008), ring(w - 0.01, d - 0.01, h),
                    ring(w - rim * 2, d - rim * 2, h), ring(w * 0.88, d * 0.82, h * 0.5),
                    ring(w * 0.76, d * 0.64, h * 0.2),
                    ring(w * 0.6, d * 0.4, h * 0.15), ring(0.01, 0.01, h * 0.145),
                ], segments: 56)
        } else {
            // A level deck with a round-cornered opening.
            let inner = (w: w - rim * 2, d: d - rim * 2)
            loft(
                .basin,
                [
                    Ring(width: w - 0.004, depth: d - 0.004, y: 0, power: 24),
                    Ring(width: w - 0.004, depth: d - 0.004, y: h - 0.05, power: 24),
                    Ring(width: w, depth: d, y: h - 0.045, power: 24),
                    Ring(width: w, depth: d, y: h - 0.006, power: 24),
                    Ring(width: w - 0.01, depth: d - 0.01, y: h, power: 24), ring(inner.w, inner.d, h),
                    ring(inner.w - 0.02, inner.d - 0.02, h - 0.03),
                    ring(inner.w * 0.94, inner.d * 0.92, h * 0.5),
                    ring(inner.w * 0.84, inner.d * 0.8, h * 0.24),
                    ring(inner.w * 0.7, inner.d * 0.6, h * 0.19), ring(0.01, 0.01, h * 0.185),
                ], segments: 88)
        }
        cylinder(.metal, x: w * 0.3, y: h * 0.14...h * (isFreestanding ? 0.16 : 0.2), radius: 0.03)
        if !isFreestanding {
            cylinderForward(.metal, at: [w * 0.3, h * 0.7, -d / 2 + rim + 0.005], length: 0.02, radius: 0.03)
        }
    }

    mutating func shower(_ front: Shape.ShowerFront, _ w: Double, _ h: Double, _ d: Double) {
        // A floor that runs through needs no step.
        let tray = front == .walkIn ? 0.012 : 0.04
        box(.basin, -w / 2...w / 2, 0...tray, -d / 2...d / 2, round: front == .walkIn ? 0.002 : 0.006)
        cylinder(.metal, y: tray - 0.002...tray + 0.003, radius: 0.045)
        let glass = h - 0.1
        // Where hands are, unless it was made very low.
        let handle = min(0.95, h * 0.45)...min(1.2, h * 0.57)
        let mixer = min(1.05, h * 0.5)
        /// A pane in the front, with a frame above and a post at each end.
        func pane(_ from: Double, _ to: Double, posts: [Double]) {
            box(.glass, from...to, tray...glass, d / 2 - 0.012...d / 2 - 0.004, round: 0)
            for x in posts {
                box(.metal, x - 0.006...x + 0.01, tray...glass, d / 2 - 0.016...d / 2, round: 0.001)
            }
        }
        switch front {
        case .corner:
            // For a corner at the back left.
            box(.glass, w / 2 - 0.012...w / 2 - 0.004, tray...glass, -d / 2...d / 2 - 0.004, round: 0)
            pane(-w / 2, w * 0.02, posts: [-w / 2 + 0.006])
            pane(w * 0.03, w / 2 - 0.014, posts: [w / 2 - 0.014])
            box(.metal, w / 2 - 0.016...w / 2, glass...glass + 0.02, -d / 2...d / 2, round: 0.002)
            box(.metal, -w / 2...w / 2, glass...glass + 0.02, d / 2 - 0.016...d / 2, round: 0.002)
            box(.handles, w * 0.07...w * 0.08, handle, d / 2 - 0.02...d / 2, round: 0.003)
        case .niche:
            // A door of 60 cm is enough.
            let split = max(w / 2 - 0.62, -w / 2 + 0.02)
            if split > -w / 2 + 0.05 { pane(-w / 2, split - 0.004, posts: [-w / 2 + 0.006]) }
            pane(split + 0.004, w / 2 - 0.014, posts: [w / 2 - 0.014])
            box(.metal, -w / 2...w / 2, glass...glass + 0.02, d / 2 - 0.016...d / 2, round: 0.002)
            box(.handles, split + 0.04...split + 0.05, handle, d / 2 - 0.02...d / 2, round: 0.003)
        case .walkIn:
            let end = max(w / 2 - 0.55, 0)
            pane(-w / 2, end, posts: [-w / 2 + 0.006])
            // A bar holds the free end.
            rod(
                .metal, [end - 0.03, glass - 0.01, d / 2 - 0.008], [end - 0.03, glass - 0.01, -d / 2],
                radius: 0.007)
        }
        // The pipe on the back wall, with a rain head.
        let z = -d / 2 + 0.03
        tube(
            .metal,
            [[0, mixer, z], [0, h - 0.03, z], [0, h - 0.012, z + 0.05], [0, h - 0.012, -d * 0.12]],
            radius: 0.01)
        cylinder(.metal, z: -d * 0.12, y: h - 0.05...h - 0.035, radius: min(0.11, d * 0.12), segments: 32)
        rod(.metal, [0, h - 0.04, -d * 0.12], [0, h - 0.012, -d * 0.12], radius: 0.01)
        box(.metal, -0.13...0.13, mixer - 0.02...mixer + 0.02, z - 0.025...z + 0.02, round: 0.012)
    }

    // MARK: Heating and cooling

    mutating func towelRadiator(_ w: Double, _ h: Double, _ d: Double) {
        let r = min(0.018, d / 3)
        let front = d / 2 - r - 0.002
        for x in [-w / 2 + r, w / 2 - r] {
            cylinder(.body, x: x, z: front, y: 0...h, radius: r)
            for y in [h * 0.12, h * 0.88] { rod(.body, [x, y, -d / 2], [x, y, front], radius: 0.008) }
        }
        let count = max(Int(h / 0.055), 4)
        for index in 0..<count where index % 7 != 5 {
            let y = 0.04 + (h - 0.08) * Double(index) / Double(count - 1)
            rod(.body, [-w / 2 + r, y, front + r * 0.3], [w / 2 - r, y, front + r * 0.3], radius: 0.01)
        }
    }

    mutating func radiator(_ w: Double, _ h: Double, _ d: Double) {
        box(.body, -w / 2...w / 2, 0...h, -d / 2 + 0.02...d / 2 - 0.006, round: 0.006)
        let count = max(Int(w / 0.05), 2)
        let pitch = (w - 0.04) / Double(count)
        for index in 0..<count {
            let x = -w / 2 + 0.02 + (Double(index) + 0.5) * pitch
            box(
                .body, x - pitch * 0.32...x + pitch * 0.32, 0.03...h - 0.03, d / 2 - 0.012...d / 2,
                round: 0.005)
        }
        for index in 0..<Int((w - 0.03) / 0.03) {
            let x = -w / 2 + 0.02 + Double(index) * 0.03
            box(.legs, x...x + 0.02, h - 0.001...h, -d / 2 + 0.03...d / 2 - 0.02, round: 0)
        }
        for x in [-w * 0.35, w * 0.35] {
            box(.body, x - 0.02...x + 0.02, h * 0.15...h * 0.85, -d / 2...(-d / 2 + 0.022))
        }
    }

    mutating func airConditioner(_ w: Double, _ h: Double, _ d: Double) {
        cushion(.body, -w / 2...w / 2, 0.02...h, -d / 2...d / 2, radius: 0.035, puff: 0)
        box(.body, -w / 2 + 0.03...w / 2 - 0.03, 0...0.06, -d / 2...d * 0.2, round: 0.01)
        box(.screen, -w / 2 + 0.05...w / 2 - 0.05, 0.03...0.05, d / 2 - 0.02...d / 2 - 0.0005, round: 0)
        box(.light, w * 0.36...w * 0.4, h * 0.55...h * 0.57, d / 2 - 0.002...d / 2, round: 0)
    }
}
