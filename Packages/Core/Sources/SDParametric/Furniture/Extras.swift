import Foundation
import SDCatalog
import SDCore

// Things that make a home somebody's own: cookers, sports, small machines and ornaments.
extension Shaper {
    // MARK: Kitchen and utility

    /// Oven and hob in one, standing on the floor.
    mutating func cooker(_ zones: Int, _ w: Double, _ h: Double, _ d: Double) {
        let front = d / 2 - 0.04
        let top = h - 0.02
        let panel = 0.1
        let drawer = min(h * 0.16, 0.14)
        box(.body, -w / 2...w / 2, 0.02...top, -d / 2...front - 0.02, round: 0.004)
        box(.legs, -w / 2 + 0.03...w / 2 - 0.03, 0...0.03, -d / 2 + 0.03...front - 0.07)
        box(.front, -w / 2...w / 2, top - panel...top, front - 0.022...front)
        box(.front, -w / 2...w / 2, 0.04...0.04 + drawer, front - 0.022...front)
        let door = (low: 0.045 + drawer, high: top - panel - 0.005)
        box(.front, -w / 2...w / 2, door.low...door.high, front - 0.022...front)
        box(
            .glass, -w / 2 + 0.07...w / 2 - 0.07, door.low + 0.06...door.high - 0.1,
            front - 0.01...front + 0.001, round: 0)
        pull(
            [-w * 0.42, door.high - 0.045, d / 2 - 0.007], [w * 0.42, door.high - 0.045, d / 2 - 0.007],
            front, radius: 0.007)
        let knobs = zones + 1
        for index in 0..<knobs {
            let x = (Double(index) + 0.5 - Double(knobs) / 2) * w * 0.84 / Double(knobs)
            cylinderForward(.handles, at: [x, top - panel / 2, front], length: 0.024, radius: 0.018)
        }
        at([0, top, -0.02]) { $0.hob(zones, w, 0.02, d - 0.04) }
    }

    /// A round tank on the wall, with its pipes below.
    mutating func waterHeater(_ w: Double, _ h: Double, _ d: Double) {
        let radius = min(w, d) / 2
        let low = 0.05
        lathe(
            .body,
            [
                (0, low), (radius * 0.55, low), (radius * 0.9, low + radius * 0.16), (radius, low + 0.12),
                (radius, h - 0.12), (radius * 0.9, h - radius * 0.16), (radius * 0.55, h), (0, h),
            ], segments: 40)
        for x in [-0.05, 0.05] { cylinder(.metal, x: x, y: 0...low + 0.01, radius: 0.011, segments: 12) }
        cylinderForward(.accent, at: [0, low + 0.16, radius - 0.012], length: 0.012, radius: 0.035)
    }

    mutating func gadget(_ gadget: Shape.Gadget, _ w: Double, _ h: Double, _ d: Double) {
        switch gadget {
        case .kettle:
            let radius = min(w * 0.42, d / 2)
            let x = -w / 2 + radius
            cylinder(.legs, x: x, y: 0...0.02, radius: radius * 0.95, segments: 32)
            lathe(
                .body, x: x,
                [
                    (0, 0.02), (radius, 0.02), (radius * 0.96, h * 0.4), (radius * 0.72, h * 0.86),
                    (radius * 0.5, h * 0.93), (0, h * 0.95),
                ], segments: 36)
            sphere(.handles, [x, h - 0.01, 0], radius: 0.01, segments: 10)
            tube(
                .handles,
                [
                    [x + radius * 0.66, h * 0.86, 0], [w / 2 - 0.02, h * 0.88, 0],
                    [w / 2 - 0.01, h * 0.5, 0],
                    [x + radius * 0.9, h * 0.22, 0],
                ], radius: 0.009)
            rod(.body, [x, h * 0.7, radius * 0.7], [x, h * 0.84, d / 2 - 0.008], radius: 0.014, to: 0.008)
        case .toaster:
            cushion(
                .body, -w / 2...w / 2 - 0.01, 0.012...h - 0.003, -d / 2...d / 2, radius: 0.03, puff: 0)
            box(.legs, -w / 2 + 0.02...w / 2 - 0.02, 0...0.016, -d / 2 + 0.02...d / 2 - 0.02)
            for z in [-d * 0.17, d * 0.17] {
                box(.screen, -w * 0.38...w * 0.36, h - 0.006...h, z - 0.014...z + 0.014, round: 0)
            }
            box(.handles, w / 2 - 0.014...w / 2, h * 0.62...h * 0.7, -0.018...0.018)
        case .coffeeMachine:
            let back = -d / 2 + d * 0.5
            box(.body, -w / 2...w / 2, 0.01...h, -d / 2...back, round: 0.012)
            box(.body, -w / 2...w / 2, h * 0.66...h, back - 0.02...d / 2 - 0.03, round: 0.012)
            box(.legs, -w / 2...w / 2, 0...h * 0.1, -d / 2...d / 2, round: 0.006)
            box(.metal, -w * 0.42...w * 0.42, h * 0.1...h * 0.1 + 0.004, back + 0.01...d / 2 - 0.012)
            box(.screen, -w * 0.3...w * 0.3, h * 0.78...h * 0.92, d / 2 - 0.031...d / 2 - 0.029, round: 0)
            let middle = (back + d / 2 - 0.03) / 2
            cylinder(.metal, z: middle, y: h * 0.56...h * 0.67, radius: 0.032)
            rod(.handles, [0, h * 0.6, middle + 0.03], [0, h * 0.58, d / 2 - 0.004], radius: 0.01)
        case .mixer:
            let post = d * 0.17
            cushion(.body, -w * 0.4...w * 0.4, 0...h * 0.1, -d / 2...d / 2, radius: 0.015, puff: 0)
            cushion(
                .body, -w * 0.2...w * 0.2, h * 0.06...h * 0.74, -d / 2...(-d / 2 + post * 1.3), radius: 0.03,
                puff: 0)
            cushion(
                .body, -w * 0.27...w * 0.27, h * 0.66...h, -d / 2...d / 2 - 0.02, radius: 0.045, puff: 0.004)
            let bowl = min(w / 2, d * 0.29)
            let z = d / 2 - bowl - 0.01
            lathe(
                .metal, z: z,
                [
                    (0, h * 0.1), (bowl * 0.55, h * 0.1), (bowl * 0.9, h * 0.28), (bowl, h * 0.52),
                    (bowl - 0.004, h * 0.52), (bowl * 0.86, h * 0.29), (0, h * 0.13),
                ], segments: 36)
            cylinder(.metal, z: z, y: h * 0.4...h * 0.68, radius: 0.012)
            cylinderForward(.metal, at: [0, h * 0.84, d / 2 - 0.03], length: 0.02, radius: 0.028)
        case .computer:
            // A flat keyboard in front of a small case would be too much: a laptop, open.
            let base = d * 0.66
            let hinge = d / 2 - base
            box(.body, -w / 2...w / 2, 0...0.014, hinge...d / 2, round: 0.004)
            box(
                .legs, -w * 0.44...w * 0.44, 0.0135...0.0145, hinge + base * 0.1...hinge + base * 0.55,
                round: 0)
            box(
                .screen, -w * 0.18...w * 0.18, 0.0135...0.0145, hinge + base * 0.62...d / 2 - 0.012, round: 0)
            let lean = atan2(hinge + d / 2, h)
            at([0, 0.012, hinge], tilted: lean) {
                let long = (h * h + (hinge + d / 2) * (hinge + d / 2)).squareRoot() - 0.016
                $0.box(.body, -w / 2...w / 2, 0...long, -0.004...0.003, round: 0.002)
                $0.box(.screen, -w / 2 + 0.008...w / 2 - 0.008, 0.014...long - 0.008, 0...0.0036, round: 0)
            }
        case .chestFreezer:
            let lid = min(h * 0.1, 0.09)
            box(.legs, -w / 2 + 0.03...w / 2 - 0.03, 0...0.04, -d / 2 + 0.03...d / 2 - 0.05)
            box(.body, -w / 2...w / 2, 0.03...h - lid - 0.008, -d / 2...d / 2 - 0.02, round: 0.012)
            box(.legs, -w / 2 + 0.006...w / 2 - 0.006, h - lid - 0.012...h - lid, -d / 2...d / 2 - 0.03)
            cushion(.body, -w / 2...w / 2, h - lid...h, -d / 2...d / 2 - 0.012, radius: 0.02, puff: 0)
            box(.handles, -0.11...0.11, h - lid * 0.75...h - lid * 0.4, d / 2 - 0.02...d / 2, round: 0.005)
        case .projector:
            cushion(.body, -w / 2...w / 2, 0.01...h, -d / 2...d / 2 - 0.01, radius: 0.015, puff: 0)
            for x in [-w * 0.4, w * 0.4] {
                cylinder(.legs, x: x, z: d * 0.3, y: 0...0.014, radius: 0.012)
                cylinder(.legs, x: x, z: -d * 0.3, y: 0...0.014, radius: 0.012)
            }
            cylinderForward(
                .screen, at: [w * 0.2, h * 0.52, d / 2 - 0.02], length: 0.02, radius: min(h * 0.33, w * 0.2))
        case .projectorScreen:
            box(.frame, -w / 2...w / 2, h - min(h * 0.05, 0.08)...h, -d / 2...d / 2, round: 0.01)
            box(.frame, -w / 2 + 0.01...w / 2 - 0.01, 0...0.02, -0.012...0.012)
            let x = -w / 2 + 0.02...w / 2 - 0.02
            box(.screen, x, 0.018...h - 0.04, -0.002...0, round: 0)
            box(.body, -w / 2 + 0.06...w / 2 - 0.06, 0.06...h * 0.9, 0...0.001, round: 0)
        case .speakerSmall:
            loft(
                .body,
                [
                    Ring(width: 0.001, depth: 0.001, y: 0), Ring(width: w * 0.86, depth: d * 0.86, y: 0),
                    Ring(width: w, depth: d, y: h * 0.14), Ring(width: w, depth: d, y: h * 0.84),
                    Ring(width: w * 0.9, depth: d * 0.9, y: h * 0.97),
                    Ring(width: w * 0.8, depth: d * 0.8, y: h - 0.003),
                    Ring(width: 0.001, depth: 0.001, y: h - 0.003),
                ])
            cylinder(.screen, y: h - 0.006...h, radius: min(w, d) * 0.32, segments: 32)
        }
    }

    // MARK: Sport and play

    mutating func sport(_ sport: Shape.Sport, _ w: Double, _ h: Double, _ d: Double) {
        switch sport {
        case .treadmill:
            let deck = min(0.2, h * 0.15)
            box(.body, -w / 2...w / 2, 0.02...deck * 0.8, -d / 2...d / 2, round: 0.02)
            box(.screen, -w * 0.33...w * 0.33, deck * 0.7...deck * 0.85, -d * 0.3...d / 2 - 0.05, round: 0)
            cushion(.body, -w / 2...w / 2, 0...deck * 1.35, -d / 2...(-d * 0.3), radius: 0.05, puff: 0.01)
            let top = h - 0.12
            for x in [-w / 2 + 0.05, w / 2 - 0.05] {
                tube(
                    .frame, [[x, deck, -d * 0.38], [x, top * 0.9, -d * 0.3], [x, top, -d * 0.27]],
                    radius: 0.028)
                tube(
                    .frame, [[x, top * 0.86, -d * 0.31], [x, top * 0.84, -d * 0.05], [x, top * 0.8, 0]],
                    radius: 0.02)
            }
            at([0, top, -d * 0.28], tilted: 0.5) {
                $0.box(.body, -w / 2 + 0.03...w / 2 - 0.03, -0.1...0.125, -0.03...0.03, round: 0.015)
                $0.box(.screen, -w * 0.25...w * 0.25, -0.05...0.1, 0.029...0.0305, round: 0)
            }
        case .bike:
            for z in [-d / 2 + 0.04, d / 2 - 0.04] {
                rod(.frame, [-w / 2 + 0.02, 0.03, z], [w / 2 - 0.02, 0.03, z], radius: 0.028)
            }
            // The front is where the handlebar is. It looks away from the wall.
            let wheel = min(d * 0.22, h * 0.22)
            let axle: SIMD3<Double> = [0, wheel + 0.08, d * 0.24]
            at(axle, rolled: .pi / 2) {
                $0.cylinder(.body, y: -0.03...0.03, radius: wheel, segments: 40)
                $0.cylinder(.metal, y: -0.034...0.034, radius: wheel * 0.62, segments: 32)
            }
            let crank: SIMD3<Double> = [0, axle.y * 0.9, -d * 0.06]
            rod(.frame, [0, 0.03, -d / 2 + 0.04], crank, radius: 0.026)
            rod(.frame, crank, [0, 0.03, d / 2 - 0.04], radius: 0.026)
            let saddle: SIMD3<Double> = [0, h * 0.72, -d * 0.24]
            rod(.frame, crank, saddle, radius: 0.024)
            cushion(
                .seat, -0.09...0.09, saddle.y - 0.02...saddle.y + 0.05, saddle.z - 0.12...saddle.z + 0.15,
                radius: 0.03, puff: 0.01)
            let bar: SIMD3<Double> = [0, h * 0.9, d * 0.2]
            rod(.frame, crank + [0, 0.1, 0.05], bar, radius: 0.024)
            for side in [-1.0, 1] {
                tube(
                    .handles,
                    [bar, [side * w * 0.4, bar.y, bar.z], [side * w * 0.4, h * 0.94, bar.z + d * 0.14]],
                    radius: 0.015)
                let pedal = crank + [side * 0.1, side * 0.13, side * 0.06]
                rod(.metal, crank + [side * 0.07, 0, 0], pedal, radius: 0.01)
                box(
                    .handles, pedal.x - 0.04...pedal.x + 0.04, pedal.y - 0.01...pedal.y + 0.01,
                    pedal.z - 0.045...pedal.z + 0.045)
            }
            at(bar + [0, 0.03, 0.03], tilted: 0.4) {
                $0.box(.screen, -0.09...0.09, 0...h * 0.06, -0.01...0.01)
            }
        case .rower:
            let rail = min(h * 0.4, 0.38)
            box(.metal, -0.035...0.035, rail - 0.05...rail, -d / 2 + 0.25...d / 2)
            rod(.frame, [0, rail, -d / 2 + 0.3], [0, h - 0.06, -d / 2 + 0.14], radius: 0.025)
            at([0, rail + 0.02, -d / 2 + 0.24], rolled: .pi / 2) {
                $0.cylinder(.body, y: -0.07...0.07, radius: 0.23, segments: 40)
            }
            for (z, wide) in [(-d / 2 + 0.16, w / 2), (d / 2 - 0.05, w * 0.3)] {
                rod(.frame, [-wide + 0.02, 0.02, z], [wide - 0.02, 0.02, z], radius: 0.02)
                rod(.frame, [0, 0.02, z], [0, rail - 0.03, z], radius: 0.022)
            }
            cushion(.seat, -0.16...0.16, rail + 0.01...rail + 0.07, d * 0.1...d * 0.1 + 0.24, radius: 0.02)
            box(.screen, -0.1...0.1, h - 0.13...h, -d / 2 + 0.1...(-d / 2 + 0.13))
            for side in [-1.0, 1] {
                at([side * 0.12, rail + 0.04, -d / 2 + 0.58], tilted: -0.9) {
                    $0.box(.handles, -0.055...0.055, -0.1...0.12, -0.012...0.012)
                }
            }
            rod(.handles, [-0.24, rail + 0.14, -d * 0.22], [0.24, rail + 0.14, -d * 0.22], radius: 0.014)
        case .weightBench:
            let seat = min(h * 0.4, 0.45)
            for z in [-d / 2 + 0.05, d / 2 - 0.1] {
                rod(.frame, [-w * 0.3, 0.025, z], [w * 0.3, 0.025, z], radius: 0.024)
                rod(.frame, [0, 0.025, z], [0, seat - 0.05, z], radius: 0.026)
            }
            rod(.frame, [0, seat - 0.07, -d / 2 + 0.05], [0, seat - 0.07, d / 2 - 0.1], radius: 0.026)
            cushion(.seat, -0.14...0.14, seat - 0.06...seat, -d / 2 + 0.2...d / 2, radius: 0.025, puff: 0.004)
            let bar = h - 0.19
            let z = -d / 2 + 0.2
            for side in [-1.0, 1] {
                rod(.frame, [side * w * 0.3, 0.025, z], [side * w * 0.3, bar, z], radius: 0.024)
                at([side * (w / 2 - 0.05), bar, z], rolled: .pi / 2) {
                    $0.cylinder(.body, y: -0.03...0.03, radius: 0.19, segments: 40)
                }
            }
            rod(.metal, [-w / 2, bar, z], [w / 2, bar, z], radius: 0.014)
        case .dumbbells:
            for (level, z) in [(h * 0.34, d * 0.2), (h * 0.8, -d * 0.2)] {
                box(.frame, -w / 2...w / 2, level - 0.02...level, z - d * 0.3...z + d * 0.3)
                let size = min(h * 0.097, d * 0.2, 0.07)
                let count = max(Int(w / (size * 2.9)), 1)
                for index in 0..<count {
                    let x = -w / 2 + w * (Double(index) + 0.5) / Double(count)
                    at([x, level + size, z]) { shaper in
                        for end in [-1.0, 1] {
                            shaper.cylinderForward(
                                .body, at: [0, 0, end > 0 ? d * 0.12 : -d * 0.28], length: d * 0.16,
                                radius: size, segments: 12)
                        }
                        shaper.rod(.metal, [0, 0, -d * 0.2], [0, 0, d * 0.2], radius: size * 0.35)
                    }
                }
            }
            for x in [-w / 2, w / 2 - 0.03] {
                box(.frame, x...x + 0.03, 0...h * 0.82, -d / 2...(-d / 2 + 0.05))
                box(.frame, x...x + 0.03, 0...0.03, -d / 2...d / 2)
                box(.frame, x...x + 0.03, 0...h * 0.34, d / 2 - 0.05...d / 2)
            }
        case .poolTable:
            let rim = 0.12
            let deep = min(h * 0.25, 0.2)
            box(.body, -w / 2...w / 2, h - deep...h - 0.03, -d / 2...d / 2, round: 0.01)
            for (x, z) in [
                (-w / 2...w / 2, -d / 2...(-d / 2 + rim)), (-w / 2...w / 2, d / 2 - rim...d / 2),
                (-w / 2...(-w / 2 + rim), -d / 2...d / 2), (w / 2 - rim...w / 2, -d / 2...d / 2),
            ] as [(Span, Span)] {
                box(.body, x, h - 0.05...h - 0.002, z, round: 0.01)
            }
            box(.top, -w / 2 + 0.1...w / 2 - 0.1, h - 0.06...h - 0.025, -d / 2 + 0.1...d / 2 - 0.1, round: 0)
            for x in [-1.0, 0, 1] {
                for z in [-1.0, 1] {
                    cylinder(
                        .screen, x: x * (w / 2 - rim), z: z * (d / 2 - rim), y: h - 0.02...h,
                        radius: 0.055)
                }
            }
            for x in [-w / 2 + 0.28, w / 2 - 0.28] {
                for z in [-d / 2 + 0.2, d / 2 - 0.2] {
                    cylinder(.legs, x: x, z: z, y: 0...h - deep + 0.01, radius: 0.05, top: 0.085)
                }
            }
        case .tableTennis:
            let board = h - 0.1525
            for side in [-1.0, 1] {
                let x = side > 0 ? 0.004...w / 2 : -w / 2...(-0.004)
                box(.top, x, board - 0.025...board, -d / 2...d / 2)
                box(.accent, x, board - 0.001...board + 0.0008, -0.002...0.002, round: 0)
                for z in [-d / 2 + 0.15, d / 2 - 0.15] {
                    for place in [0.25, w / 2 - 0.25] {
                        rod(.legs, [side * place, 0, z], [side * place, board - 0.02, z], radius: 0.02)
                    }
                }
                let edge = side * (w / 2 - 0.01)
                box(
                    .accent, edge - 0.01...edge + 0.01, board - 0.001...board + 0.0008, -d / 2...d / 2,
                    round: 0)
            }
            box(.screen, -0.002...0.002, board + 0.01...h, -d / 2...d / 2, round: 0)
            box(.accent, -0.003...0.003, h - 0.014...h, -d / 2...d / 2, round: 0)
        case .swing:
            // A round basket on a stand, with the opening to the front.
            let radius = min(w, d) / 2
            lathe(.frame, [(0, 0), (radius, 0), (radius, 0.02), (0, 0.03)], segments: 40)
            tube(
                .frame,
                [
                    [0, 0.02, -radius + 0.05], [0, h * 0.5, -radius + 0.03], [0, h * 0.86, -radius * 0.8],
                    [0, h - 0.03, -radius * 0.4], [0, h - 0.04, 0],
                ], radius: 0.027)
            let low = min(h * 0.2, 0.36)
            let high = h * 0.86
            rod(.frame, [0, high - 0.01, 0], [0, h - 0.04, 0], radius: 0.01)
            let wide = radius * 0.94
            sheet(.body, columns: 28, rows: 14, thickness: 0.02) { u, v in
                // Open over the front third of the round.
                let angle = .pi + (0.5 - u) * .pi * 1.36
                let up = -cos(v * .pi)
                let ring = max((1 - up * up).squareRoot(), 0.03)
                let y = (low + high) / 2 + up * (high - low) / 2
                return [sin(angle) * ring * wide, y, cos(angle) * ring * wide]
            }
            cushion(
                .seat, -wide * 0.66...wide * 0.66, low + 0.1...low + 0.26, -wide * 0.7...wide * 0.62,
                radius: 0.07, puff: 0.02)
            at([0, low + 0.26, -wide * 0.52], tilted: 0.25) {
                $0.cushion(
                    .cushions, -wide * 0.5...wide * 0.5, 0...min(0.42, (h - low) * 0.3), -0.07...0.07,
                    radius: 0.06, puff: 0.03)
            }
        }
    }

    // MARK: Children and pets

    mutating func highChair(_ w: Double, _ h: Double, _ d: Double) {
        let seat = h * 0.58
        legs(
            .legs, width: w, depth: d, height: seat, inset: 0.02, radius: 0.017, foot: 0.014,
            splay: min(w, d) * 0.16)
        cushion(
            .seat, -w * 0.32...w * 0.32, seat - 0.02...seat + 0.03, -d * 0.3...d * 0.22, radius: 0.02,
            puff: 0.004)
        sheet(.seat, columns: 20, rows: 4, thickness: 0.018) { u, v in
            let angle = Double.pi + (0.5 - u) * .pi * 1.1
            let rise = h - seat - 0.02
            return [
                sin(angle) * w * 0.32, seat + v * rise * (1 - 0.45 * pow(abs(2 * u - 1), 2)),
                cos(angle) * d * 0.24 - d * 0.04,
            ]
        }
        let tray = seat + (h - seat) * 0.42
        plate(
            .top, Self.roundedRectangle(w * 0.84, d * 0.34, radius: 0.05).map { [$0.x, $0.y + d * 0.28] },
            y: tray...tray + 0.02)
        rod(.legs, [-w * 0.36, seat * 0.42, d * 0.36], [w * 0.36, seat * 0.42, d * 0.36], radius: 0.014)
    }

    mutating func pet(_ pet: Shape.Pet, _ w: Double, _ h: Double, _ d: Double) {
        switch pet {
        case .bed:
            let wall = min(w, d) * 0.15
            loft(
                .body,
                [
                    Ring(width: 0.001, depth: 0.001, y: 0),
                    Ring(width: w * 0.9, depth: d * 0.9, y: 0, power: 3),
                    Ring(width: w, depth: d, y: h * 0.4, power: 3),
                    Ring(width: w - wall * 0.6, depth: d - wall * 0.6, y: h * 0.95, power: 3),
                    Ring(width: w - wall, depth: d - wall, y: h, power: 3),
                    Ring(width: w - wall * 1.6, depth: d - wall * 1.6, y: h * 0.9, power: 3),
                    Ring(width: w - wall * 2, depth: d - wall * 2, y: h * 0.4, power: 3),
                ], segments: 44)
            loft(
                .seat,
                [
                    Ring(width: w - wall * 1.9, depth: d - wall * 1.9, y: h * 0.3, power: 3),
                    Ring(width: w - wall * 2.1, depth: d - wall * 2.1, y: h * 0.55, power: 3),
                    Ring(width: 0.001, depth: 0.001, y: h * 0.62),
                ], segments: 44)
        case .catTree:
            box(.body, -w / 2...w / 2, 0...0.04, -d / 2...d / 2, round: 0.01)
            let posts: [(x: Double, z: Double, top: Double)] = [
                (-w * 0.3, -d * 0.2, h - 0.1), (w * 0.28, -d * 0.18, h * 0.64),
                (w * 0.05, d * 0.22, h * 0.34),
            ]
            for post in posts {
                cylinder(.frame, x: post.x, z: post.z, y: 0.03...post.top, radius: 0.045)
            }
            func deck(_ x: Double, _ z: Double, _ y: Double, _ size: Double) {
                plate(
                    .body, Self.roundedRectangle(size, size, radius: 0.06).map { [$0.x + x, $0.y + z] },
                    y: y...y + 0.03)
            }
            let size = min(w, d) * 0.62
            deck(-w / 2 + size / 2, -d / 2 + size / 2, h * 0.5, size)
            deck(w / 2 - size / 2, -d / 2 + size / 2, h * 0.64, size)
            deck(0, d / 2 - size / 2, h * 0.34, size)
            // A nest on top.
            let nest = min(size * 0.55, w * 0.2 + 0.0)
            lathe(
                .body, x: -w * 0.3, z: -d * 0.2,
                [
                    (0, h - 0.11), (nest * 0.8, h - 0.11), (nest, h - 0.03), (nest * 0.94, h),
                    (nest * 0.84, h - 0.03), (nest * 0.7, h - 0.07), (0, h - 0.07),
                ], segments: 32)
        case .aquarium:
            let stand = h * 0.55
            box(.body, -w / 2...(-0.002), 0...stand, -d / 2...d / 2)
            box(.body, 0.002...w / 2, 0...stand, -d / 2...d / 2)
            box(.handles, -0.03...(-0.018), stand * 0.7...stand * 0.85, d / 2 - 0.004...d / 2, round: 0)
            box(.frame, -w / 2...w / 2, h - 0.05...h, -d / 2...d / 2)
            box(
                .glass, -w / 2 + 0.005...w / 2 - 0.005, stand...h - 0.05, -d / 2 + 0.005...d / 2 - 0.005,
                round: 0)
            box(
                .accent, -w / 2 + 0.012...w / 2 - 0.012, stand...stand + 0.05, -d / 2 + 0.012...d / 2 - 0.012,
                round: 0)
            box(.light, -w * 0.45...w * 0.45, h - 0.056...h - 0.049, -0.03...0.03, round: 0)
            let golden = Double.pi * (3 - 5.0.squareRoot())
            let count = max(Int(w / 0.04), 6)
            for index in 0..<count {
                let x = (Double(index) / Double(count - 1) - 0.5) * (w - 0.16)
                let z = -d * 0.22 + d * 0.12 * sin(Double(index) * golden)
                let tall = (h - stand) * (0.35 + 0.3 * abs(sin(Double(index) * 1.7)))
                leaf(
                    .leaves, from: [x, stand + 0.04, z],
                    to: [x + 0.03 * cos(Double(index)), stand + tall, z],
                    width: 0.025, steps: 3)
            }
        }
    }

    // MARK: Ornaments

    mutating func ornament(_ ornament: Shape.Ornament, _ w: Double, _ h: Double, _ d: Double) {
        switch ornament {
        case .books:
            // Every book a little different, always the same way.
            let slots: [Slot] = [.body, .front, .accent, .cushions]
            var x = -w / 2
            var index = 0
            while x < w / 2 - 0.012 {
                let thick = min(0.018 + 0.018 * abs(sin(Double(index) * 2.3)), w / 2 - x)
                let tall = h * (index % 5 == 0 ? 1 : 0.76 + 0.2 * abs(sin(Double(index) * 4.1)))
                let deep = d * (index % 4 == 1 ? 1 : 0.84 + 0.12 * abs(cos(Double(index) * 3.7)))
                box(
                    slots[index * 7 % 4], x + 0.0006...x + thick - 0.0006, 0...tall, -d / 2...(-d / 2 + deep),
                    round: 0.0015)
                x += thick
                index += 1
            }
        case .candles:
            plate(.frame, Self.roundedRectangle(w, d, radius: min(w, d) * 0.4), y: 0...0.012)
            let count = 3
            let radius = min(w / 7.5, d * 0.34)
            for index in 0..<count {
                let x = (Double(index) - 1) * w * 0.29
                let top = (h - 0.028) * [0.72, 1, 0.5][index] + 0.0
                cylinder(.body, x: x, y: 0.011...top, radius: radius, segments: 24)
                lathe(
                    .light, x: x,
                    [(0, top + 0.004), (0.005, top + 0.01), (0.003, top + 0.02), (0, top + 0.028)],
                    segments: 8)
            }
        case .basket:
            let radius = min(w, d) / 2
            let ribs = 9
            var outline: [(radius: Double, y: Double)] = [(0, 0), (radius * 0.84, 0)]
            for rib in 0..<ribs {
                let share = (Double(rib) + 0.5) / Double(ribs)
                let y = h * 0.92 * share
                let belly = 0.86 + 0.12 * sin(share * .pi)
                outline.append((radius * belly, y - h * 0.04))
                outline.append((radius * (belly + 0.02), y))
                outline.append((radius * belly, y + h * 0.04))
            }
            let last = outline[outline.count - 1].radius
            outline += [(last - 0.012, h * 0.95), (last - 0.02, h * 0.3), (0, h * 0.3)]
            lathe(.body, outline, segments: 36)
            for side in [-1.0, 1] {
                tube(
                    .handles,
                    (0...8).map { step in
                        let angle = Double(step) / 8 * .pi
                        return [
                            side * (last - 0.006), h * 0.9 + sin(angle) * h * 0.09,
                            cos(angle) * radius * 0.25,
                        ]
                    }, radius: 0.006, segments: 7)
            }
        case .cushion:
            // Leaning back against a sofa or the head of a bed.
            let thick = min(d * 0.5, 0.15)
            let puff = thick * 0.2
            let lean = atan2(max(d - thick * 0.4, 0), h)
            let tall = (h - thick * 0.3 * sin(lean)) / cos(lean) - puff
            at([0, thick * 0.3 * sin(lean) + puff, d / 2 - thick * 0.35], tilted: lean) {
                $0.cushion(
                    .body, -w / 2 + puff...w / 2 - puff, 0...tall - puff, -thick * 0.3...thick * 0.3,
                    radius: thick * 0.29, puff: puff)
            }
        case .gallery:
            // Five frames of different sizes in one block.
            let gap = 0.03
            let middle = h * 0.52
            let left = -w / 2 + w * 0.42
            let slots: [Slot] = [.seat, .cushions, .front, .accent, .seat]
            let places: [(x: Span, y: Span)] = [
                (-w / 2...left - gap, 0...middle - gap), (left...w * 0.24, 0...middle * 0.72),
                (w * 0.24 + gap...w / 2, 0...middle * 0.72), (-w / 2...left - gap, middle...h),
                (left...w / 2, middle * 0.72 + gap...h),
            ]
            for (index, place) in places.enumerated() {
                let rim = 0.014
                let (x, y) = (place.x, place.y)
                box(.frame, x, y, -d / 2...d * 0.3, round: 0.002)
                let inner: (x: Span, y: Span) = (
                    x.lowerBound + rim...x.upperBound - rim, y.lowerBound + rim...y.upperBound - rim
                )
                box(.body, inner.x, inner.y, 0...d * 0.4, round: 0)
                let border = min(x.upperBound - x.lowerBound, y.upperBound - y.lowerBound) * 0.17
                box(
                    slots[index], inner.x.lowerBound + border...inner.x.upperBound - border,
                    inner.y.lowerBound + border...inner.y.upperBound - border, 0...d / 2, round: 0)
            }
        case .tree:
            let pot = min(h * 0.12, 0.25)
            let reach = min(w, d) / 2 - 0.016
            lathe(
                .pot,
                [(0, 0), (reach * 0.26, 0), (reach * 0.34, pot), (reach * 0.3, pot), (0, pot * 0.9)],
                segments: 28)
            cylinder(.frame, y: pot * 0.8...h * 0.3, radius: 0.035)
            let golden = Double.pi * (3 - 5.0.squareRoot())
            let count = 190
            for index in 0..<count {
                let share = (Double(index) + 0.5) / Double(count)
                let low = h * 0.14
                let y = low + (h * 0.975 - low) * (1 - (1 - share).squareRoot())
                let wide = reach * (1 - (y - low) / (h - low)) * 0.94 + 0.03
                let angle = Double(index) * golden
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                leaf(
                    .leaves, from: out * (wide * 0.12) + [0, y + wide * 0.16, 0],
                    to: out * wide + [0, max(y - wide * 0.1, pot * 0.6), 0], width: wide * 0.42 + 0.03,
                    droop: -wide * 0.06, widest: 0.5, steps: 3)
                if index % 7 == 3 {
                    let ball = min(0.035, reach * 0.07)
                    sphere(
                        index % 2 == 0 ? .accent : .metal,
                        out * (wide - ball) + [0, max(y - wide * 0.08 - ball * 0.5, ball), 0], radius: ball,
                        segments: 10)
                }
                if index % 5 == 1 {
                    sphere(.light, out * (wide * 0.86) + [0, y, 0], radius: 0.009, segments: 6)
                }
            }
            sphere(.metal, [0, h - 0.04, 0], radius: 0.04, segments: 14)
        case .fireBowl:
            let radius = min(w, d) / 2
            let rim = h * 0.72
            lathe(
                .body,
                [
                    (0, h * 0.18), (radius * 0.5, h * 0.24), (radius * 0.86, h * 0.45), (radius, rim),
                    (radius - 0.012, rim), (radius * 0.84, h * 0.47), (0, h * 0.3),
                ], segments: 44)
            for leg in 0..<3 {
                let angle = Double(leg) * 2 * .pi / 3
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                rod(
                    .legs, out * (radius * 0.9) + [0, 0.012, 0], out * (radius * 0.66) + [0, h * 0.36, 0],
                    radius: 0.012)
            }
            for log in 0..<5 {
                let angle = Double(log) * 2 * .pi / 5
                let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
                rod(
                    .frame, out * (radius * 0.6) + [0, h * 0.46, 0], [0, h * 0.9, 0] - out * (radius * 0.06),
                    radius: 0.035, to: 0.028)
            }
            for flame in 0..<7 {
                let angle = Double(flame) * 2.4
                let base: SIMD3<Double> = [sin(angle) * radius * 0.2, h * 0.5, cos(angle) * radius * 0.2]
                leaf(
                    .light, from: base, to: [base.x * 0.3, h * (flame % 2 == 0 ? 0.99 : 0.86), base.z * 0.3],
                    width: radius * 0.3, widest: 0.3)
            }
        }
    }
}
