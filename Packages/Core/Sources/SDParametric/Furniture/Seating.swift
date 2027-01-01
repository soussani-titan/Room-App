import Foundation
import SDCatalog
import SDCore

extension Shaper {
    /// Four legs under the corners of a rectangle. Splayed legs stand wider than their top.
    mutating func legs(
        _ slot: Slot = .legs, width: Double, depth: Double, height: Double, inset: Double = 0.05,
        radius: Double = 0.018, foot: Double? = nil, splay: Double = 0, z: Double = 0
    ) {
        for x in [-1.0, 1] {
            for side in [-1.0, 1] {
                let foot = foot ?? radius
                let low: SIMD3<Double> = [
                    x * (width / 2 - inset), foot * splay / max(height, 0.05), z + side * (depth / 2 - inset),
                ]
                rod(slot, low, [low.x - x * splay, height, low.z - side * splay], radius: foot, to: radius)
            }
        }
    }

    // MARK: Sofas

    mutating func sofa(_ sofa: Shape.Sofa, _ w: Double, _ h: Double, _ d: Double) {
        let depth = sofa.chaise == nil ? d : min(d, 0.95)
        let (back, front) = (-d / 2, -d / 2 + depth)
        let leg = sofa.hasTallLegs ? 0.13 : 0.03
        let seat = min(0.44, h * 0.56)
        let under = seat - 0.15
        let arm =
            switch sofa.arms {
            case .none: 0.0
            case .slim: 0.1
            case .wide: 0.22
            case .round: 0.18
            }
        let armTop = min(seat + (sofa.arms == .wide ? 0.14 : 0.18), h - 0.06)
        let inner = w / 2 - arm
        let width = inner * 2 / Double(sofa.seats)
        let backing = back + 0.14

        let base = w / 2 - max(arm * 0.6, 0.005)
        box(.body, -base...base, leg...under, back + 0.005...front - 0.015, round: 0.015)
        cushion(
            .body, -w / 2 + 0.005...w / 2 - 0.005, leg...h - 0.07, back...backing, radius: 0.045, puff: 0)
        if arm > 0 {
            for side in [-1.0, 1] {
                let outer = side * w / 2
                let edge = side * inner
                cushion(
                    .body, min(outer, edge)...max(outer, edge), leg...armTop, back + 0.02...front - 0.005,
                    radius: sofa.arms == .round ? 0.085 : 0.03, puff: sofa.arms == .wide ? 0.006 : 0)
            }
        }
        for index in 0..<sofa.seats {
            let left = -inner + Double(index) * width
            let isLong =
                sofa.chaise == .left && index == 0 || sofa.chaise == .right && index == sofa.seats - 1
            let end = isLong ? d / 2 : front
            if isLong {
                box(.body, left + 0.005...left + width - 0.005, leg...under, back...end - 0.015, round: 0.015)
            }
            cushion(
                .seat, left + 0.003...left + width - 0.003, under...seat - 0.012,
                backing - 0.03...end - 0.006,
                radius: 0.035, puff: 0.012)
            // The back cushion leans on the back.
            let tall = h - seat - 0.01
            let lean = 0.16
            at([left + width / 2, seat - 0.02, backing + tall * sin(lean) * 0.8], tilted: lean) {
                $0.cushion(
                    .cushions, -width / 2 + 0.016...width / 2 - 0.016, 0...tall, 0...0.15, radius: 0.06,
                    puff: 0.022)
            }
        }
        let radius = sofa.hasTallLegs ? 0.016 : 0.03
        legs(
            width: w, depth: depth, height: leg + 0.01, inset: 0.08, radius: radius,
            foot: sofa.hasTallLegs ? 0.011 : nil, splay: sofa.hasTallLegs ? 0.015 : 0,
            z: (back + front) / 2)
        if let chaise = sofa.chaise {
            let center = (chaise == .left ? -1.0 : 1) * (inner - width / 2)
            for x in [center - width / 2 + 0.08, center + width / 2 - 0.08] {
                rod(.legs, [x, 0, d / 2 - 0.08], [x, leg + 0.01, d / 2 - 0.08], radius: radius)
            }
        }
    }

    // MARK: Chairs

    mutating func chair(_ chair: Shape.Chair, _ w: Double, _ h: Double, _ d: Double) {
        let seat = chair == .lounge ? min(0.42, h * 0.5) : chair == .kids ? h * 0.52 : min(0.46, h * 0.58)
        let lean = 0.14
        switch chair {
        case .wood, .kids:
            let post = min(w, d) * 0.04
            let top = h - 0.006
            let shift = min((top - seat) * tan(lean), d * 0.15)
            let backZ = -d / 2 + post + shift
            for x in [-w / 2 + post + 0.01, w / 2 - post - 0.01] {
                tube(
                    .frame, [[x, 0, backZ], [x, seat, backZ], [x, top, -d / 2 + post]], radius: post * 0.8,
                    to: post * 0.7)
                rod(
                    .frame, [x, 0, d / 2 - post - 0.01], [x, seat - 0.02, d / 2 - post - 0.02],
                    radius: post * 0.7, to: post)
                rod(
                    .frame, [x, seat * 0.45, backZ], [x, seat * 0.45, d / 2 - post - 0.015],
                    radius: post * 0.45)
            }
            cushion(
                .seat, -w / 2...w / 2, seat - 0.03...seat, backZ - post * 0.4...d / 2, radius: 0.014, puff: 0)
            for step in 0..<3 {
                let share = 0.36 + 0.25 * Double(step)
                let y = seat + (top - seat) * share
                let z = backZ - shift * share
                sheet(.frame, columns: 8, rows: 1, thickness: 0.014) { u, v in
                    let bow = 0.018 * (1 - pow(2 * u - 1, 2))
                    return [
                        (u - 0.5) * (w - 0.04), y + v * (top - seat) * 0.14, max(z - bow, -d / 2 + 0.008),
                    ]
                }
            }
        case .shell:
            shell(w, h, d, seat: seat)
            legs(
                width: w * 0.9, depth: d * 0.86, height: seat - 0.03, inset: 0.012, radius: 0.015, foot: 0.01,
                splay: 0.07)
        case .upholstered:
            let thick = 0.07
            let tall = h - seat - 0.005
            cushion(
                .seat, -w / 2 + 0.005...w / 2 - 0.005, seat - 0.09...seat - 0.01,
                -d / 2 + 0.07...d / 2 - 0.005,
                radius: 0.035, puff: 0.01)
            at([0, seat - 0.05, -d / 2 + thick + (tall + 0.05) * sin(lean) * 0.55], tilted: lean * 0.55) {
                $0.cushion(
                    .seat, -w / 2 + 0.01...w / 2 - 0.01, 0...tall + 0.045, -thick + 0.008...0, radius: 0.035,
                    puff: 0.007)
            }
            legs(
                width: w, depth: d - 0.06, height: seat - 0.08, inset: 0.045, radius: 0.019, foot: 0.011,
                splay: 0.02, z: 0.02)
        case .wire:
            shell(w, h, d, seat: seat, isWire: true)
            for x in [-w / 2 + 0.05, w / 2 - 0.05] {
                tube(
                    .legs,
                    [
                        [x * 0.7, seat - 0.02, -d * 0.2], [x, 0.008, -d / 2 + 0.04],
                        [x, 0.008, d / 2 - 0.02],
                        [x * 0.7, seat - 0.02, d * 0.22],
                    ], radius: 0.007)
            }
        case .lounge:
            lounge(w, h, d, seat: seat)
        }
    }

    /// A seat and back out of one curved piece.
    private mutating func shell(_ w: Double, _ h: Double, _ d: Double, seat: Double, isWire: Bool = false) {
        func surface(_ u: Double, _ v: Double) -> SIMD3<Double> {
            let side = 2 * u - 1
            // The profile from the front edge over the seat and up the back.
            let bend = 0.52
            let soft = { (x: Double) in x * x * (3 - 2 * x) }
            let rise = soft(min(max((v - bend + 0.16) / 0.3, 0), 1))
            let along = min(v / bend, 1)
            let up = max(v - bend, 0) / (1 - bend)
            let z = d / 2 - 0.02 - along * (d * 0.8) - up * d * 0.13
            let y = seat - 0.02 * sin(along * .pi) + up * (h - seat - 0.02) + rise * 0.01
            let lip = v < 0.12 ? -0.03 * pow(1 - v / 0.12, 2) : 0
            let wings = pow(abs(side), 2.6)
            // The sides come up at the seat and forward at the back.
            let narrow = 1 - 0.28 * pow(max(v - 0.72, 0) / 0.28, 2) - 0.12 * pow(1 - min(v / 0.2, 1), 2)
            return [
                side * (w / 2 - 0.008) * narrow, y + lip + wings * 0.085 * (1 - rise) * min(v / 0.25, 1),
                z + wings * 0.1 * rise * (1 - 0.5 * up),
            ]
        }
        guard isWire else {
            sheet(.seat, columns: 14, rows: 22, thickness: 0.009, surface)
            return
        }
        for column in 0...10 {
            let u = Double(column) / 10
            tube(
                .seat, (0...18).map { surface(u, Double($0) / 18) },
                radius: column % 10 == 0 ? 0.005 : 0.0025, segments: 6)
        }
        for row in 0...12 {
            let v = Double(row) / 12
            tube(
                .seat, (0...12).map { surface(Double($0) / 12, v) }, radius: row % 12 == 0 ? 0.005 : 0.0025,
                segments: 6)
        }
    }

    private mutating func lounge(_ w: Double, _ h: Double, _ d: Double, seat: Double) {
        let arm = 0.1
        let leg = 0.16
        cushion(
            .body, -w / 2 + 0.01...w / 2 - 0.01, leg...seat - 0.12, -d / 2 + 0.06...d / 2 - 0.02,
            radius: 0.03, puff: 0)
        for side in [-1.0, 1] {
            let (outer, inner) = (side * w / 2, side * (w / 2 - arm))
            cushion(
                .body, min(outer, inner)...max(outer, inner), leg...min(seat + 0.16, h - 0.1),
                -d / 2 + 0.05...d / 2 - 0.03, radius: 0.045, puff: 0)
        }
        let tall = h - leg - 0.03
        at([0, leg, -d / 2 + tall * sin(0.15) + 0.01], tilted: 0.15) {
            $0.cushion(
                .body, -w / 2 + 0.03...w / 2 - 0.03, 0...tall + 0.01, 0...0.11, radius: 0.05, puff: 0)
        }
        cushion(
            .seat, -w / 2 + arm + 0.004...w / 2 - arm - 0.004, seat - 0.13...seat - 0.015,
            -d / 2 + 0.16...d / 2 - 0.006, radius: 0.045, puff: 0.014)
        let rise = h - seat - 0.07
        at([0, seat - 0.02, -d / 2 + 0.15 + rise * sin(0.2)], tilted: 0.2) {
            $0.cushion(
                .cushions, -w / 2 + arm + 0.02...w / 2 - arm - 0.02, 0...rise, 0...0.12, radius: 0.055,
                puff: 0.02)
        }
        legs(width: w, depth: d, height: leg + 0.02, inset: 0.05, radius: 0.019, foot: 0.011, splay: 0.03)
    }

    mutating func officeChair(_ w: Double, _ h: Double, _ d: Double) {
        let seat = min(0.48, h * 0.45)
        let reach = min(w, d) / 2 - 0.03
        for arm in 0..<5 {
            let angle = (Double(arm) + 0.5) * 2 * .pi / 5
            let out: SIMD3<Double> = [sin(angle), 0, cos(angle)]
            rod(.legs, [0, 0.11, 0], out * reach + [0, 0.07, 0], radius: 0.022, to: 0.014)
            sphere(.metal, out * reach + [0, 0.029, 0], radius: 0.026, height: 0.058, segments: 12)
        }
        cylinder(.metal, y: 0.08...seat - 0.08, radius: 0.026)
        box(.legs, -0.12...0.12, seat - 0.11...seat - 0.07, -0.14...0.12, round: 0.01)
        cushion(
            .seat, -w / 2 + 0.07...w / 2 - 0.07, seat - 0.08...seat - 0.012, -d / 2 + 0.11...d / 2 - 0.06,
            radius: 0.035, puff: 0.01)
        let tall = h - seat - 0.1
        at([0, seat + 0.08, -d / 2 + 0.07 + tall * sin(0.1)], tilted: 0.1) {
            $0.sheet(.seat, columns: 10, rows: 10, thickness: 0.035) { u, v in
                let side = 2 * u - 1
                let narrow = 1 - 0.16 * v * v
                return [
                    side * (w / 2 - 0.09) * narrow, v * tall,
                    0.05 * side * side + 0.03 * sin(v * 2 * .pi),
                ]
            }
        }
        tube(
            .legs,
            [[0, seat - 0.09, -0.1], [0, seat - 0.07, -d / 2 + 0.07], [0, seat + 0.3, -d / 2 + 0.045]],
            radius: 0.02)
        for side in [-1.0, 1] {
            let x = side * (w / 2 - 0.03)
            tube(
                .legs,
                [[side * 0.14, seat - 0.085, 0], [x, seat - 0.06, 0], [x, seat + 0.2, -0.01]], radius: 0.014)
            cushion(
                .legs, x - 0.03...x + 0.03, seat + 0.19...seat + 0.22, -0.15...0.12, radius: 0.012, puff: 0)
        }
    }

    mutating func stool(_ style: Shape.StoolStyle, _ w: Double, _ h: Double, _ d: Double) {
        let seat = style == .barWithBack ? min(h - 0.2, max(h * 0.72, 0.6)) : h
        let radius = min(w, d) / 2
        if style == .low {
            cylinder(.seat, y: seat - 0.035...seat, radius: radius, segments: 32)
        } else {
            cushion(
                .seat, -w / 2 + 0.01...w / 2 - 0.01, seat - 0.07...seat - 0.006, -d / 2 + 0.01...d / 2 - 0.01,
                radius: 0.03, puff: 0.006)
        }
        legs(
            width: w, depth: d, height: seat - 0.03, inset: 0.02, radius: 0.015, foot: 0.011,
            splay: style == .low ? 0.05 : 0.045)
        if style != .low {
            // The footrest follows the splayed legs.
            let y = 0.26
            let half = (w / 2 - 0.02 - 0.045 * y / seat, d / 2 - 0.02 - 0.045 * y / seat)
            let corners: [SIMD3<Double>] = [
                [-half.0, y, -half.1], [half.0, y, -half.1], [half.0, y, half.1], [-half.0, y, half.1],
            ]
            for index in 0..<4 { rod(.legs, corners[index], corners[(index + 1) % 4], radius: 0.008) }
        }
        guard style == .barWithBack else { return }
        let low = seat - 0.01
        sheet(.seat, columns: 10, rows: 4, thickness: 0.03) { u, v in
            let angle = (u - 0.5) * 2.2
            return [
                sin(angle) / sin(1.1) * (w / 2 - 0.018), low + v * (h - low) * 0.985,
                -cos(angle) * (d / 2 - 0.018) + 0.01,
            ]
        }
    }

    mutating func bench(_ hasBack: Bool, _ w: Double, _ h: Double, _ d: Double) {
        let seat = hasBack ? min(0.45, h * 0.55) : h
        let slats = max(Int(d / 0.11), 2)
        let pitch = (d - (hasBack ? 0.08 : 0)) / Double(slats)
        for slat in 0..<slats {
            let z = d / 2 - Double(slat) * pitch
            box(.seat, -w / 2...w / 2, seat - 0.03...seat, z - pitch + 0.008...z)
        }
        for side in [-1.0, 1] {
            let x = side * (w / 2 - 0.1)
            for z in [-d / 2 + 0.03, d / 2 - 0.03] {
                let top = hasBack && z < 0 ? h - 0.02 : seat - 0.03
                box(.legs, x - 0.025...x + 0.025, 0...top, z - 0.025...z + 0.025)
            }
            box(.legs, x - 0.02...x + 0.02, seat - 0.075...seat - 0.03, -d / 2 + 0.03...d / 2 - 0.03)
        }
        guard hasBack else { return }
        let rows = 3
        let pace = (h - seat - 0.06) / Double(rows)
        for row in 0..<rows {
            let y = h - Double(row) * pace
            box(.seat, -w / 2...w / 2, y - pace + 0.03...y, -d / 2 + 0.055...d * -0.5 + 0.08)
        }
    }

    mutating func pouf(_ w: Double, _ h: Double, _ d: Double) {
        loft(
            .seat,
            [
                Ring(width: 0.001, depth: 0.001, y: 0.004),
                Ring(width: w * 0.84, depth: d * 0.84, y: 0.004, power: 2.4),
                Ring(width: w * 0.96, depth: d * 0.96, y: h * 0.18, power: 2.4),
                Ring(width: w, depth: d, y: h * 0.45, power: 2.4),
                Ring(width: w * 0.98, depth: d * 0.98, y: h * 0.72, power: 2.4),
                Ring(width: w * 0.9, depth: d * 0.9, y: h * 0.9, power: 2.4),
                Ring(width: w * 0.7, depth: d * 0.7, y: h * 0.98, power: 2.4),
                Ring(width: w * 0.3, depth: d * 0.3, y: h * 0.995, power: 2.4),
                Ring(width: 0.001, depth: 0.001, y: h * 0.995),
            ], segments: 40)
    }

    /// A soft block on short legs.
    mutating func ottoman(_ w: Double, _ h: Double, _ d: Double) {
        let leg = min(h * 0.35, 0.16)
        box(
            .seat, -w / 2 + 0.015...w / 2 - 0.015, leg...h - 0.12, -d / 2 + 0.015...d / 2 - 0.015, round: 0.01
        )
        cushion(.seat, -w / 2...w / 2, h - 0.14...h - 0.01, -d / 2...d / 2, radius: 0.045, puff: 0.01)
        legs(width: w, depth: d, height: leg + 0.01, inset: 0.05, radius: 0.016, foot: 0.011, splay: 0.01)
    }

    mutating func lounger(_ w: Double, _ h: Double, _ d: Double) {
        let seat = min(0.33, h * 0.5)
        let hinge = -d * 0.12
        for x in [-w / 2 + 0.025, w / 2 - 0.025] {
            box(.frame, x - 0.02...x + 0.02, seat - 0.05...seat, -d / 2 + 0.05...d / 2)
            for z in [-d / 2 + 0.3, d / 2 - 0.15] {
                box(.frame, x - 0.02...x + 0.02, 0...seat - 0.05, z - 0.02...z + 0.02)
            }
        }
        let count = Int((d / 2 - hinge) / 0.1)
        for index in 0..<count {
            let z = d / 2 - 0.02 - Double(index) * 0.1
            box(.frame, -w / 2 + 0.045...w / 2 - 0.045, seat - 0.02...seat - 0.002, z - 0.08...z)
        }
        cushion(
            .seat, -w / 2 + 0.03...w / 2 - 0.03, seat...seat + 0.055, hinge...d / 2 - 0.02, radius: 0.025,
            puff: 0.005)
        // The raised back.
        let tall = (d / 2 + hinge - 0.02)
        let rise = asin(min((h - seat - 0.07) / max(tall, 0.1), 0.95))
        at([0, seat, hinge], tilted: .pi / 2 - rise) {
            $0.cushion(.seat, -w / 2 + 0.03...w / 2 - 0.03, 0...tall, 0...0.055, radius: 0.025, puff: 0.005)
            $0.box(.frame, -w / 2 + 0.045...w / 2 - 0.045, 0...tall - 0.03, -0.018...0)
        }
    }
}
