import Foundation
import SDCatalog
import SDCore

extension Shaper {
    mutating func rug(_ isRound: Bool, _ w: Double, _ h: Double, _ d: Double) {
        func outline(_ inset: Double) -> [PlanPoint] {
            let (w, d) = (w - inset * 2, d - inset * 2)
            guard isRound else { return Self.roundedRectangle(w, d, radius: 0.015, steps: 2) }
            return (0..<56).map { step in
                let angle = 2 * .pi * Double(step) / 56
                return [cos(angle) * w / 2, sin(angle) * d / 2]
            }
        }
        plate(.body, outline(0), y: 0...h * 0.8)
        plate(.accent, outline(0.06), y: h * 0.5...h * 0.9)
        plate(.body, outline(0.09), y: h * 0.5...h)
    }

    // MARK: Lamps

    mutating func lamp(_ lamp: Shape.Lamp, _ w: Double, _ h: Double, _ d: Double) {
        let radius = min(w, d) / 2
        switch lamp {
        case .floor, .table:
            let shade = lamp == .floor ? min(0.3, h * 0.2) : h * 0.45
            let foot = lamp == .floor ? min(radius * 0.75, 0.15) : radius * 0.55
            if lamp == .floor {
                cylinder(.frame, y: 0...0.025, radius: foot, segments: 32)
                cylinder(.frame, y: 0.02...h - shade * 0.5, radius: 0.011)
            } else {
                let neck = h - shade
                lathe(
                    .frame,
                    [
                        (0, 0), (foot * 0.8, 0), (foot, neck * 0.2), (foot * 0.95, neck * 0.5),
                        (foot * 0.5, neck * 0.85), (0.012, neck), (0.01, h - shade * 0.4),
                        (0, h - shade * 0.4),
                    ], segments: 32)
            }
            drum(y: h - shade...h, radius: radius, top: radius * 0.78)
            sphere(.light, [0, h - shade * 0.5, 0], radius: min(0.035, radius * 0.4), segments: 12)
        case .tripod:
            let shade = min(0.32, h * 0.22)
            let hub = h - shade - 0.02
            for leg in 0..<3 {
                let angle = Double(leg) * 2 * .pi / 3
                let reach = radius - 0.02
                rod(
                    .legs, [sin(angle) * reach, 0.008, cos(angle) * reach],
                    [sin(angle) * 0.03, hub, cos(angle) * 0.03], radius: 0.011, to: 0.015)
            }
            cylinder(.frame, y: hub - 0.03...h - shade * 0.5, radius: 0.03)
            drum(y: h - shade...h, radius: radius * 0.9, top: radius * 0.8)
            sphere(.light, [0, h - shade * 0.5, 0], radius: 0.035, segments: 12)
        case .arc:
            let foot = min(0.16, d / 2)
            let start = -w / 2 + foot
            let shade = min(d / 2, 0.17)
            let end = w / 2 - shade
            cylinder(.frame, x: start, y: 0...0.05, radius: foot, segments: 32)
            let path = (0...20).map { step -> SIMD3<Double> in
                let t = Double(step) / 20
                let angle = t * .pi * 0.86
                let top = h - 0.02
                let knee = top * 0.5
                if t == 0 { return [start, 0.04, 0] }
                let middle = (start + end) / 2
                return [
                    middle - cos(angle) * (middle - start)
                        * (t > 0.5 ? (end - middle) / (cos(.pi * 0.14) * (middle - start)) : 1),
                    knee + sin(angle) * (top - knee), 0,
                ]
            }
            tube(.frame, path, radius: 0.012)
            let tip = path[path.count - 1]
            dome(.shade, center: [end, tip.y - 0.1, 0], radius: shade, height: 0.15)
            sphere(.light, [end, tip.y - 0.085, 0], radius: 0.05, segments: 12)
        case .globe:
            cylinder(.frame, y: 0...0.02, radius: radius * 0.6, segments: 28)
            sphere(
                .light, [0, h - radius, 0], radius: radius, height: min(radius * 2, h - 0.01), segments: 24)
        case .pendantDome:
            cord(h, to: min(h * 0.45, radius * 1.1))
            dome(.shade, center: .zero, radius: radius, height: min(h * 0.45, radius * 1.1))
            sphere(
                .light, [0, min(h * 0.2, radius * 0.45), 0], radius: min(0.05, radius * 0.35), segments: 14)
        case .pendantGlobe:
            let ball = min(radius, h * 0.4)
            cord(h, to: ball * 2)
            sphere(.light, [0, ball, 0], radius: ball, segments: 24)
            cylinder(.frame, y: ball * 1.93...ball * 2 + 0.03, radius: ball * 0.3)
        case .pendantDrum:
            let tall = min(h * 0.4, radius)
            cord(h, to: tall * 0.9)
            drum(y: 0...tall, radius: radius, top: radius)
            cylinder(.light, y: 0.01...0.016, radius: radius - 0.012, segments: 36)
        case .bar:
            let tall = 0.05
            box(.frame, -w / 2...w / 2, 0.008...tall, -d / 2...d / 2)
            box(.light, -w / 2 + 0.01...w / 2 - 0.01, 0...0.01, -d / 2 + 0.006...d / 2 - 0.006)
            for x in [-w * 0.35, w * 0.35] {
                rod(.frame, [x, tall, 0], [x, h - 0.02, 0], radius: 0.0025, segments: 6)
            }
            box(.frame, -w * 0.38...w * 0.38, h - 0.025...h, -min(d / 2, 0.03)...min(d / 2, 0.03))
        case .chandelier:
            let arms = 6
            let ring = radius - 0.055
            let low = 0.02
            cord(h, to: low + 0.16)
            sphere(.frame, [0, low + 0.06, 0], radius: 0.045)
            cylinder(.frame, y: low + 0.06...low + 0.2, radius: 0.016, top: 0.01)
            for arm in 0..<arms {
                let angle = (Double(arm) + 0.5) * 2 * .pi / Double(arms)
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                tube(
                    .frame,
                    (0...8).map { step in
                        let t = Double(step) / 8
                        return out * (ring * t) + [0, low + 0.06 - 0.07 * sin(t * .pi) + 0.02 * t, 0]
                    }, radius: 0.007, segments: 8)
                let tip = out * ring + [0, low + 0.08, 0]
                cylinder(.frame, x: tip.x, z: tip.z, y: tip.y - 0.01...tip.y + 0.03, radius: 0.02)
                sphere(.light, tip + [0, 0.08, 0], radius: 0.05, segments: 14)
            }
        case .ceilingDisc:
            lathe(
                .light,
                [(0, 0), (radius * 0.75, h * 0.06), (radius * 0.93, h * 0.22), (radius * 0.97, h * 0.55)],
                segments: 40)
            lathe(
                .frame, [(radius * 0.97, h * 0.5), (radius, h * 0.5), (radius, h), (0, h)], segments: 40)
        case .spots:
            let scale = min(h / 0.15, d / 0.1)
            box(.frame, -w / 2...w / 2, h - 0.025 * scale...h, -0.03 * scale...0.03 * scale)
            let count = max(Int(w / (0.25 * scale)), 1)
            for index in 0..<count {
                let x = -w / 2 + w * (Double(index) + 0.5) / Double(count)
                rod(
                    .frame, [x, h - 0.025 * scale, 0], [x, h - 0.06 * scale, 0], radius: 0.006 * scale,
                    segments: 8)
                let turn = index % 2 == 0 ? 0.35 : -0.35
                at([x, h - 0.06 * scale, 0], tilted: turn) {
                    $0.cylinder(.frame, y: -0.075 * scale...0.01 * scale, radius: 0.028 * scale)
                    $0.cylinder(.light, y: -0.078 * scale...(-0.07 * scale), radius: 0.022 * scale)
                }
            }
        case .wall:
            let plate = min(w * 0.35, 0.06, h * 0.25)
            cylinderForward(.frame, at: [0, plate, -d / 2], length: 0.02, radius: plate)
            tube(
                .frame, [[0, plate, -d / 2 + 0.01], [0, plate * 0.8, 0], [0, h * 0.45, 0]], radius: 0.008)
            let shade = min(w / 2, d / 2)
            lathe(
                .shade,
                [(shade * 0.7, h * 0.4), (shade, h), (shade - 0.004, h), (shade * 0.7 - 0.004, h * 0.4)],
                segments: 28)
            sphere(.light, [0, h * 0.68, 0], radius: shade * 0.5, segments: 14)
        case .cluster:
            cylinder(.frame, y: h - 0.03...h, radius: radius * 0.55, segments: 36)
            for index in 0..<3 {
                let angle = Double(index) * 2 * .pi / 3
                let ball = radius * 0.4
                let x = sin(angle) * (radius - ball)
                let z = cos(angle) * (radius - ball)
                let low = h * [0, 0.26, 0.13][index]
                rod(
                    .frame, [x * 0.7, h - 0.025, z * 0.7], [x, low + ball * 2 - 0.005, z], radius: 0.003,
                    segments: 6)
                sphere(.light, [x, low + ball, z], radius: ball, segments: 20)
                cylinder(.frame, x: x, z: z, y: low + ball * 1.9...low + ball * 2 + 0.02, radius: ball * 0.3)
            }
        case .ring:
            let thick = 0.02
            lathe(
                .frame,
                [
                    (radius - thick, 0.004), (radius - thick, 0.035), (radius, 0.035), (radius, 0.004),
                ].reversed(), segments: 56)
            lathe(
                .light, [(radius - thick, 0.006), (radius - thick, 0), (radius, 0), (radius, 0.006)],
                segments: 56)
            for index in 0..<3 {
                let angle = Double(index) * 2 * .pi / 3
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                rod(
                    .frame, out * (radius - thick / 2) + [0, 0.03, 0], out * 0.03 + [0, h - 0.02, 0],
                    radius: 0.0015, segments: 5)
            }
            cylinder(.frame, y: h - 0.025...h, radius: 0.06, segments: 28)
        case .panel:
            box(.frame, -w / 2...w / 2, h * 0.15...h, -d / 2...d / 2)
            box(
                .light, -w / 2 + 0.012...w / 2 - 0.012, 0...h * 0.2, -d / 2 + 0.012...d / 2 - 0.012,
                round: 0.002)
        case .fan:
            let hub = min(0.11, radius * 0.25)
            let blade = h * 0.42
            rod(.frame, [0, blade, 0], [0, h - 0.02, 0], radius: 0.012)
            cylinder(.frame, y: h - 0.05...h, radius: 0.065, top: 0.075, segments: 28)
            cylinder(.frame, y: blade - 0.05...blade + 0.06, radius: hub, segments: 36)
            sphere(
                .light, [0, min(hub * 0.8, blade * 0.5), 0], radius: hub * 0.95, height: min(hub * 1.6, blade)
            )
            for index in 0..<5 {
                at([0, blade, 0], turned: Double(index) * 2 * .pi / 5) {
                    $0.sheet(.shade, columns: 4, rows: 8, thickness: 0.008) { u, v in
                        let wide = 0.055 + 0.03 * v
                        let x = (u - 0.5) * 2 * wide
                        return [x, x * 0.18, hub * 0.8 + v * (radius - hub * 0.8 - 0.012)]
                    }
                }
            }
        case .upDown:
            let tube = min(w / 2, d * 0.4)
            let z = d / 2 - tube
            box(.frame, -tube * 0.6...tube * 0.6, h * 0.3...h * 0.7, -d / 2...z)
            lathe(.frame, z: z, [(tube - 0.004, 0), (tube, 0), (tube, h), (tube - 0.004, h)], segments: 32)
            for y in [0.02...0.03, h - 0.03...h - 0.02] as [Span] {
                cylinder(.light, z: z, y: y, radius: tube - 0.004, segments: 32)
            }
        case .overPicture:
            let tube = min(h * 0.25, 0.014)
            cylinderForward(.frame, at: [0, h * 0.42, -d / 2], length: 0.014, radius: h * 0.42)
            tubeArm(h, d, tube)
            rod(.frame, [-w / 2, h - tube, d / 2 - tube], [w / 2, h - tube, d / 2 - tube], radius: tube)
            box(
                .light, -w / 2 + 0.012...w / 2 - 0.012, h - tube * 2.1...h - tube * 1.7,
                d / 2 - tube * 1.6...d / 2 - tube * 0.4, round: 0)
        case .strip:
            box(.frame, -w / 2...w / 2, 0...h, -d / 2...0)
            box(.light, -w / 2 + 0.002...w / 2 - 0.002, h * 0.12...h * 0.88, -0.001...d / 2, round: 0.002)
        }
    }

    /// From the plate on the wall up to the lamp itself.
    private mutating func tubeArm(_ h: Double, _ d: Double, _ radius: Double) {
        let path: [SIMD3<Double>] = (0...8).map { step in
            let t = Double(step) / 8
            return [
                0, h * 0.42 + (h * 0.58 - radius) * sin(t * .pi / 2), -d / 2 + 0.01 + (d - 0.01 - radius) * t,
            ]
        }
        tube(.frame, path, radius: radius * 0.5, segments: 8)
    }

    private mutating func cord(_ h: Double, to low: Double) {
        rod(.frame, [0, low - 0.01, 0], [0, h - 0.02, 0], radius: 0.003, segments: 6)
        cylinder(.frame, y: h - 0.025...h, radius: 0.05, top: 0.055)
    }

    /// An open shade with a thin wall.
    private mutating func drum(y: Span, radius: Double, top: Double) {
        let (low, high) = (y.lowerBound, y.upperBound)
        lathe(
            .shade,
            [(radius - 0.003, low), (radius, low), (top, high), (top - 0.003, high), (radius - 0.003, low)],
            segments: 36)
    }

    private mutating func dome(_ slot: Slot, center: SIMD3<Double>, radius: Double, height: Double) {
        let steps = 10
        func curve(_ radius: Double, _ height: Double) -> [(radius: Double, y: Double)] {
            (0...steps).map { step in
                let angle = Double(step) / Double(steps) * .pi / 2
                return (radius * cos(angle), center.y + height * sin(angle))
            }
        }
        lathe(
            slot, x: center.x, z: center.z,
            curve(radius - 0.004, height - 0.004).reversed() + curve(radius, height), segments: 36)
    }

    /// A cylinder that points to the front.
    mutating func cylinderForward(
        _ slot: Slot, at point: SIMD3<Double>, length: Double, radius: Double, segments: Int = 28
    ) {
        at(point, tilted: -.pi / 2) { $0.cylinder(slot, y: 0...length, radius: radius, segments: segments) }
    }

    // MARK: Plants

    mutating func plant(_ plant: Shape.Plant, _ w: Double, _ h: Double, _ d: Double) {
        let reach = min(w, d) / 2
        let golden = Double.pi * (3 - 5.0.squareRoot())
        switch plant {
        case .ficus:
            let pot = min(h * 0.24, 0.35)
            self.pot(radius: min(reach * 0.5, pot * 0.6), height: pot)
            let crown = (low: pot + (h - pot) * 0.3, high: h - 0.01)
            let middle = (crown.low + crown.high) / 2
            for stem in 0..<3 {
                let angle = Double(stem) * 2.2
                tube(
                    .frame,
                    [
                        [sin(angle) * 0.02, pot * 0.85, cos(angle) * 0.02],
                        [sin(angle) * reach * 0.12, (pot + middle) / 2, cos(angle) * reach * 0.12],
                        [
                            sin(angle) * reach * 0.35, crown.high - (crown.high - crown.low) * 0.25,
                            cos(angle) * reach * 0.35,
                        ],
                    ], radius: 0.012, to: 0.005, segments: 7)
            }
            let count = 90
            let size = min(reach * 0.5, 0.2)
            for index in 0..<count {
                let share = (Double(index) + 0.5) / Double(count)
                let y = 1 - 2 * share
                let angle = Double(index) * golden
                let ring = (1 - y * y).squareRoot()
                let deep = index % 3 == 0 ? 0.45 : 0.72
                let out: SIMD3<Double> = [sin(angle) * ring, 0, cos(angle) * ring]
                let high = (crown.high - crown.low) / 2
                let stem = out * (reach * deep * 0.9) + [0, middle + y * high * deep, 0]
                let tip = stem + unit(out + [0, 0.35 * y + 0.15, 0]) * size * 0.9
                leaf(
                    .leaves, from: stem, to: clamp(tip, reach, h), width: size * 0.5, droop: size * 0.18,
                    steps: 3)
            }
        case .palm:
            let pot = min(h * 0.2, 0.32)
            self.pot(radius: min(reach * 0.45, pot * 0.62), height: pot)
            let fronds = 11
            for index in 0..<fronds {
                let angle = Double(index) * golden
                let share = Double(index) / Double(fronds - 1)
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                let top = h * (0.98 - 0.35 * share)
                let far = reach * (0.35 + 0.6 * share)
                func rib(_ t: Double) -> SIMD3<Double> {
                    out * (far * t * t * 0.9 + 0.02 * (1 - t) + far * 0.1 * t) + [
                        0,
                        pot * 0.85 + (top - pot * 0.85) * sin(t * .pi * (0.52 + 0.12 * share))
                            / sin(.pi * 0.5),
                        0,
                    ]
                }
                tube(.leaves, (0...7).map { rib(Double($0) / 7) }, radius: 0.007, to: 0.002, segments: 5)
                for pair in 0..<9 {
                    let t = 0.4 + 0.58 * Double(pair) / 8
                    let base = rib(t)
                    let way = unit(rib(min(t + 0.03, 1)) - rib(t - 0.03))
                    let side = unit(cross(way, out.x == 0 ? [1, 0, 0] : [0, 1, 0]))
                    let long = reach * 0.42 * (1 - 0.5 * abs(t - 0.6))
                    for s in [-1.0, 1] {
                        let tip = base + (side * s * 0.8 + way * 0.7) * long
                        leaf(
                            .leaves, from: base, to: clamp(tip, reach, h), width: 0.032, droop: long * 0.3,
                            widest: 0.3, steps: 2)
                    }
                }
            }
        case .snake:
            let pot = min(h * 0.3, 0.26)
            self.pot(radius: min(reach * 0.85, pot * 0.62), height: pot)
            let blades = 13
            for index in 0..<blades {
                let angle = Double(index) * golden
                let share = Double(index) / Double(blades)
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                let base = out * min(reach * 0.5, pot * 0.38) * share.squareRoot() + [0, pot * 0.8, 0]
                let tip = out * reach * (0.25 + 0.6 * share) + [0, h * (1 - 0.35 * share) - 0.005, 0]
                let side = unit(cross(out, [0, 1, 0]))
                let way = tip - base
                sheet(.leaves, columns: 2, rows: 6, thickness: 0.004) { u, v in
                    let half = 0.032 * (v < 0.7 ? 1 : max(1 - pow((v - 0.7) / 0.3, 1.6), 0.02))
                    let twist = 0.5 * v
                    let across = side * cos(twist) + out * sin(twist)
                    return base + way * v + across * (2 * u - 1) * half - out * (1 - abs(2 * u - 1)) * 0.008
                }
            }
        case .succulent:
            let pot = h * 0.5
            self.pot(radius: min(reach * 0.8, pot), height: pot)
            for index in 0..<34 {
                let share = Double(index) / 34
                let angle = Double(index) * golden
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                let long = reach * (0.35 + 0.63 * share)
                let base: SIMD3<Double> = [0, pot * 0.95, 0] + out * reach * 0.1
                let tip = out * long + [0, pot + (h - pot - 0.004) * (1 - 0.8 * share), 0]
                leaf(
                    .leaves, from: base, to: tip, width: reach * 0.3, droop: -reach * 0.05, widest: 0.65,
                    steps: 4)
            }
        case .hanging:
            let pot = min(h * 0.28, reach * 1.1)
            let base = h * 0.52
            at([0, base, 0]) { $0.pot(radius: reach * 0.62, height: pot) }
            for cord in 0..<3 {
                let angle = Double(cord) * 2 * .pi / 3
                rod(
                    .frame, [sin(angle) * reach * 0.58, base + pot, cos(angle) * reach * 0.58], [0, h, 0],
                    radius: 0.002, segments: 5)
            }
            for vine in 0..<9 {
                let angle = Double(vine) * golden
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                let long = base * (0.55 + 0.42 * Double(vine * 5 % 9) / 8)
                func path(_ t: Double) -> SIMD3<Double> {
                    let over = min(t / 0.25, 1)
                    return out * reach * (0.3 + 0.5 * sin(over * .pi / 2)) + [
                        0,
                        base + pot * (1 + 0.15 * sin(over * .pi))
                            - (t > 0.2 ? (t - 0.2) / 0.8 * (long + pot) : 0), 0,
                    ]
                }
                tube(.leaves, (0...10).map { path(Double($0) / 10) }, radius: 0.002, segments: 4)
                for index in 0..<11 {
                    let t = 0.1 + 0.9 * Double(index) / 10
                    let turn = angle + (index % 2 == 0 ? 0.9 : -0.9)
                    let p = path(t)
                    let tip = p + [sin(turn) * 0.05, -0.035, cos(turn) * 0.05]
                    leaf(.leaves, from: p, to: clamp(tip, reach, h), width: 0.042, widest: 0.35, steps: 3)
                }
            }
        }
    }

    /// Keeps a leaf inside of the space of its plant.
    private func clamp(_ point: SIMD3<Double>, _ reach: Double, _ h: Double) -> SIMD3<Double> {
        let far = (point.x * point.x + point.z * point.z).squareRoot()
        let scale = far > reach - 0.005 ? (reach - 0.005) / far : 1
        return [point.x * scale, min(max(point.y, 0.006), h - 0.006), point.z * scale]
    }

    private mutating func pot(radius: Double, height: Double) {
        lathe(
            .pot,
            [
                (0, 0), (radius * 0.72, 0), (radius * 0.76, 0.004), (radius, height), (radius * 0.92, height),
                (radius * 0.9, height * 0.86),
            ], segments: 32)
        cylinder(.accent, y: height * 0.8...height * 0.87, radius: radius * 0.91)
    }

    mutating func planter(_ w: Double, _ h: Double, _ d: Double) {
        let rim = h * 0.55
        for (x, z) in [
            (-w / 2...w / 2, -d / 2...(-d / 2 + 0.02)), (-w / 2...w / 2, d / 2 - 0.02...d / 2),
            (-w / 2...(-w / 2 + 0.02), -d / 2 + 0.01...d / 2 - 0.01),
            (w / 2 - 0.02...w / 2, -d / 2 + 0.01...d / 2 - 0.01),
        ] as [(Span, Span)] {
            box(.body, x, 0...rim, z)
        }
        box(.accent, -w / 2 + 0.015...w / 2 - 0.015, 0.01...rim - 0.03, -d / 2 + 0.015...d / 2 - 0.015)
        let count = max(Int(w / 0.055), 3)
        let golden = Double.pi * (3 - 5.0.squareRoot())
        for index in 0..<count * 7 {
            let x =
                -w / 2 + 0.04 + (w - 0.08) * (Double(index) * 0.6180339).truncatingRemainder(dividingBy: 1)
            let z = (d - 0.09) * ((Double(index) * 0.7548777).truncatingRemainder(dividingBy: 1) - 0.5)
            let angle = Double(index) * golden
            let tall =
                (h - rim) * (0.6 + 0.4 * (Double(index) * 0.5698403).truncatingRemainder(dividingBy: 1))
            let lean = min(0.05, d * 0.15)
            let tip: SIMD3<Double> = [
                min(max(x + sin(angle) * lean, -w / 2 + 0.01), w / 2 - 0.01), rim - 0.03 + tall,
                min(max(z + cos(angle) * lean, -d / 2 + 0.01), d / 2 - 0.01),
            ]
            leaf(.leaves, from: [x, rim - 0.04, z], to: tip, width: 0.03, widest: 0.45, steps: 3)
        }
    }

    // MARK: On walls and tables

    mutating func picture(_ isMirror: Bool, _ isRound: Bool, _ w: Double, _ h: Double, _ d: Double) {
        let rim = min(0.02, min(w, h) * 0.06)
        if isRound {
            at([0, h / 2, -d / 2], tilted: -.pi / 2) {
                let stretch: PlanPoint = [1, h / w]
                $0.lathe(
                    .frame, [(0, 0), (w / 2, 0), (w / 2, d), (w / 2 - rim, d), (w / 2 - rim, d * 0.5)],
                    segments: 56, stretch: stretch)
                $0.cylinder(
                    .glass, y: d * 0.4...d * 0.6, radius: w / 2 - rim * 0.9, segments: 56, stretch: stretch)
            }
            return
        }
        let z = -d / 2...d / 2
        box(.frame, -w / 2...w / 2, 0...rim, z, round: 0.002)
        box(.frame, -w / 2...w / 2, h - rim...h, z, round: 0.002)
        box(.frame, -w / 2...(-w / 2 + rim), rim...h - rim, z, round: 0.002)
        box(.frame, w / 2 - rim...w / 2, rim...h - rim, z, round: 0.002)
        let face = d * 0.1
        let (x, y) = (-w / 2 + rim...w / 2 - rim, rim...h - rim)
        guard !isMirror else {
            box(.glass, x, y, -d / 2...face, round: 0)
            return
        }
        box(.body, x, y, -d / 2...face, round: 0)
        // A plain composition: a sun over two hills.
        let border = min(w, h) * 0.13
        let (iw, ih) = (w / 2 - rim - border, h - 2 * (rim + border))
        box(.seat, -iw...iw, rim + border...rim + border + ih, face...face + 0.001, round: 0)
        at([0, rim + border, face + 0.001], tilted: -.pi / 2) {
            // Now x is right, y to the front and -z up the picture.
            let sun = min(iw, ih) * 0.24
            $0.cylinder(.accent, x: iw * 0.3, z: -ih * 0.7, y: 0...0.001, radius: sun, segments: 40)
            func hill(_ slot: Slot, _ height: Double, _ phase: Double, _ y: Double, _ s: inout Shaper) {
                let curve = (0...24).map { step -> PlanPoint in
                    let t = Double(step) / 24
                    return [-iw + 2 * iw * t, -ih * (height + 0.1 * sin(t * 3.4 + phase))]
                }
                s.plate(slot, [[iw, 0], [-iw, 0]] + curve, y: y...y + 0.001)
            }
            hill(.cushions, 0.42, 0.4, 0.001, &$0)
            hill(.front, 0.24, 2.6, 0.002, &$0)
        }
    }

    mutating func vase(_ w: Double, _ h: Double, _ d: Double) {
        let r = min(w, d) / 2
        let steps = 20
        let outside = (0...steps).map { step -> (radius: Double, y: Double) in
            let t = Double(step) / Double(steps)
            let belly = 0.55 + 0.45 * sin(min(t / 0.42, 1) * .pi / 2)
            let neck = t > 0.42 ? 0.62 * pow(sin((t - 0.42) / 0.5 * .pi / 2).magnitude, 2) : 0
            return (r * (t > 0.92 ? 0.38 + (t - 0.92) * 1.2 : max(belly - neck, 0.38)), t * h)
        }
        lathe(
            .body,
            [(0, 0)] + outside + [(r * 0.4, h), (r * 0.33, h * 0.9), (r * 0.33, h * 0.75), (0, h * 0.75)],
            segments: 40)
    }

    mutating func clock(_ w: Double, _ h: Double, _ d: Double) {
        let r = min(w, h) / 2
        at([0, h / 2, -d / 2], tilted: -.pi / 2) {
            $0.lathe(.frame, [(0, 0), (r, 0), (r, d), (r - 0.01, d), (r - 0.01, d * 0.5)], segments: 48)
            $0.cylinder(.body, y: d * 0.3...d * 0.55, radius: r - 0.008, segments: 48)
            for hour in 0..<12 {
                let angle = Double(hour) * .pi / 6
                $0.at([0, 0, 0], turned: angle) {
                    let long = hour % 3 == 0 ? 0.16 : 0.08
                    $0.box(
                        .metal, -r * 0.014...r * 0.014, d * 0.5...d * 0.6, r * (0.86 - long)...r * 0.86,
                        round: 0)
                }
            }
            // Ten past ten. Up on the face is -z here.
            for (angle, long, wide) in [(Double.pi + 0.95, 0.5, 0.022), (Double.pi - 1.05, 0.72, 0.014)] {
                $0.at([0, 0, 0], turned: angle) {
                    $0.box(.metal, -r * wide...r * wide, d * 0.66...d * 0.74, -r * 0.1...r * long, round: 0)
                }
            }
            $0.cylinder(.metal, y: d * 0.5...d * 0.8, radius: r * 0.05)
        }
    }

    mutating func curtain(_ w: Double, _ h: Double, _ d: Double) {
        rod(.metal, [-w / 2 + 0.02, h - 0.025, 0], [w / 2 - 0.02, h - 0.025, 0], radius: 0.012)
        for x in [-w / 2 + 0.02, w / 2 - 0.02] {
            sphere(.metal, [x, h - 0.025, 0], radius: 0.02, segments: 12)
        }
        // Two halves, drawn a good way open.
        let wide = w * 0.24
        let folds = max((wide / 0.11).rounded(), 2)
        for side in [-1.0, 1] {
            let edge = side * (w / 2 - 0.04)
            let other = edge - side * wide
            let (left, right) = (min(edge, other), max(edge, other))
            sheet(.body, columns: Int(folds) * 8, rows: 3, thickness: 0.003) { u, v in
                let wave = sin(u * folds * 2 * .pi) * (d / 2 - 0.006) * (1 - 0.35 * v)
                return [left + (right - left) * u, 0.01 + v * (h - 0.055), wave]
            }
        }
    }

    mutating func blind(_ w: Double, _ h: Double, _ d: Double) {
        box(.frame, -w / 2...w / 2, h - 0.05...h, -d / 2...d / 2)
        let pitch = 0.045
        let count = Int((h - 0.08) / pitch)
        for index in 0..<count {
            at([0, h - 0.07 - Double(index) * pitch, 0], tilted: -0.5) {
                $0.box(
                    .body, -w / 2 + 0.005...w / 2 - 0.005, -0.001...0.001,
                    -min(0.024, d * 0.45)...min(0.024, d * 0.45), round: 0.0005)
            }
        }
        box(.frame, -w / 2...w / 2, 0...0.02, -d * 0.35...d * 0.35)
        for x in [-w * 0.35, w * 0.35] {
            rod(.frame, [x, 0.01, 0], [x, h - 0.05, 0], radius: 0.0015, segments: 4)
        }
    }

    mutating func television(_ stand: Shape.TelevisionStand, _ w: Double, _ h: Double, _ d: Double) {
        let hasStand = stand != .none
        let thick = hasStand ? min(0.045, d) : d
        let low = hasStand ? min(0.07, h * 0.12) : 0
        let z = -thick / 2...thick / 2
        box(.body, -w / 2...w / 2, low...h, z, round: 0.004)
        box(
            .screen, -w / 2 + 0.006...w / 2 - 0.006, low + 0.012...h - 0.006, 0...thick / 2 + 0.0006, round: 0
        )
        if stand == .center {
            let half = min(w * 0.2, 0.25)
            box(.metal, -half...half, 0...0.012, -d / 2...d / 2, round: 0.003)
            box(
                .metal, -half * 0.6...half * 0.6, 0.008...low + 0.05,
                -thick / 2 - 0.018...(-thick / 2 + 0.005))
        }
        guard stand == .feet else { return }
        for side in [-1.0, 1] {
            let x = side * w * 0.36
            for end in [-1.0, 1] {
                rod(.metal, [x, 0.008, end * (d / 2 - 0.01)], [x, low + 0.02, 0], radius: 0.007)
            }
        }
    }

    // MARK: Outside

    mutating func parasol(_ w: Double, _ h: Double, _ d: Double) {
        let r = min(w, d) / 2
        cylinder(.metal, y: 0...0.06, radius: 0.24, top: 0.22, segments: 32)
        cylinder(.frame, y: 0.05...h - 0.02, radius: 0.022)
        let low = h - 0.5
        lathe(.body, [(r, low - 0.12), (r, low), (r * 0.5, h - 0.2), (0.03, h - 0.03)], segments: 8)
        lathe(
            .body,
            [(0.03, h - 0.036), (r * 0.5, h - 0.206), (r - 0.006, low - 0.006), (r - 0.006, low - 0.12)],
            segments: 8)
        for rib in 0..<8 {
            let angle = Double(rib) * .pi / 4
            rod(
                .frame, [0, low + 0.05, 0], [sin(angle) * r * 0.5, h - 0.215, cos(angle) * r * 0.5],
                radius: 0.006, segments: 6)
        }
        sphere(.frame, [0, h - 0.025, 0], radius: 0.025, segments: 12)
    }

    mutating func grill(_ w: Double, _ h: Double, _ d: Double) {
        let r = min(w, d) / 2 - 0.02
        let rim = h * 0.66
        func bowl(_ sign: Double, _ tall: Double) -> [(radius: Double, y: Double)] {
            (0...10).map { step in
                let angle = Double(step) / 10 * .pi / 2
                return (r * sin(angle), rim - sign * tall * cos(angle))
            }
        }
        lathe(.body, bowl(1, r * 0.72), segments: 40)
        lathe(.body, bowl(-1, h - rim - 0.05).reversed(), segments: 40)
        lathe(
            .metal, [(r, rim - 0.01), (r + 0.01, rim - 0.01), (r + 0.01, rim + 0.01), (r, rim + 0.01)],
            segments: 40)
        rod(.handles, [-0.07, h - 0.006, 0], [0.07, h - 0.006, 0], radius: 0.006)
        for x in [-0.063, 0.063] {
            rod(.handles, [x, h - 0.055, 0], [x, h - 0.006, 0], radius: 0.005, segments: 6)
        }
        for leg in 0..<3 {
            let angle = Double(leg) * 2 * .pi / 3
            rod(
                .legs, [sin(angle) * (r - 0.01), 0.012, cos(angle) * (r - 0.01)],
                [sin(angle) * r * 0.55, rim - r * 0.5, cos(angle) * r * 0.55], radius: 0.011)
        }
        cylinder(.legs, y: h * 0.18...h * 0.18 + 0.006, radius: r * 0.55, segments: 28)
    }
}
