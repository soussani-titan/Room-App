import Foundation
import SDCatalog
import SDCore

extension Shaper {
    mutating func piano(_ style: Shape.PianoStyle, _ w: Double, _ h: Double, _ d: Double) {
        switch style {
        case .upright: uprightPiano(w, h, d)
        case .grand: grandPiano(w, h, d)
        case .digital: digitalPiano(w, h, d)
        }
    }

    /// White keys with the black ones in their groups of two and three.
    private mutating func keys(_ x: Span, y: Double, _ z: Span) {
        let count = 52
        let width = (x.upperBound - x.lowerBound) / Double(count)
        let depth = z.upperBound - z.lowerBound
        for key in 0..<count {
            let left = x.lowerBound + width * Double(key)
            box(.accent, left + 0.0006...left + width - 0.0006, y - 0.015...y, z, round: 0.001)
            // The lowest key is an A.
            if [0, 2, 3, 5, 6].contains(key % 7), key < count - 1 {
                box(
                    .legs, left + width * 0.72...left + width * 1.28, y - 0.005...y + 0.01,
                    z.lowerBound...z.lowerBound + depth * 0.62, round: 0.002)
            }
        }
    }

    private mutating func uprightPiano(_ w: Double, _ h: Double, _ d: Double) {
        let bed = min(h * 0.56, 0.68)
        let housing = -d / 2 + d * 0.58
        let side = 0.035
        for x in [-w / 2...(-w / 2 + side), w / 2 - side...w / 2] {
            box(.body, x, 0...h - 0.02, -d / 2...housing)
            box(.body, x, bed - 0.05...bed + 0.1, housing...d / 2)
            box(.body, x, 0...0.06, housing...d / 2)
        }
        for x in [-w / 2 + 0.03, w / 2 - 0.03] {
            box(.body, x - 0.025...x + 0.025, 0.05...bed - 0.04, d / 2 - 0.09...d / 2 - 0.04)
        }
        box(.body, -w / 2...w / 2, h - 0.025...h, -d / 2...housing + 0.01, round: 0.006)
        box(.front, -w / 2 + side...w / 2 - side, 0.08...bed - 0.04, -d / 2 + 0.02...housing - 0.03)
        box(.front, -w / 2 + side...w / 2 - side, bed + 0.06...h - 0.03, -d / 2 + 0.02...housing - 0.02)
        box(.body, -w / 2 + side...w / 2 - side, bed - 0.05...bed, -d / 2 + 0.02...d / 2 - 0.005)
        keys(-w / 2 + 0.1...w / 2 - 0.1, y: bed + 0.022, d / 2 - 0.16...d / 2 - 0.02)
        for x in [-w / 2 + side...(-w / 2 + 0.1), w / 2 - 0.1...w / 2 - side] {
            box(.body, x, bed - 0.01...bed + 0.035, d / 2 - 0.16...d / 2 - 0.01)
        }
        // The music rests here.
        box(.body, -w * 0.28...w * 0.28, bed + 0.1...bed + 0.115, housing - 0.02...housing + 0.03)
        for x in [-0.07, 0, 0.07] {
            box(.metal, x - 0.012...x + 0.012, 0.03...0.045, housing - 0.03...housing + 0.08, round: 0.004)
        }
    }

    private mutating func grandPiano(_ w: Double, _ h: Double, _ d: Double) {
        let outline = Shape.grandPiano(w, d).map { PlanPoint($0.x, $0.y) }
        let keyBed = h * 0.66
        let front = d / 2 - min(0.3, d * 0.2)
        // The case ends behind the keys; the lid on top is closed.
        let housing = outline.map { PlanPoint($0.x * 0.985, min($0.y, front)) }
        plate(.body, PlanGeometry.removingStraightPoints(housing), y: keyBed - 0.02...h - 0.03)
        plate(
            .front, PlanGeometry.removingStraightPoints(outline.map { [$0.x, min($0.y, front + 0.02)] }),
            y: h - 0.025...h)
        box(.body, -w / 2...w / 2, keyBed - 0.05...keyBed, front - 0.02...d / 2, round: 0.006)
        keys(-w / 2 + 0.12...w / 2 - 0.12, y: keyBed + 0.022, d / 2 - 0.17...d / 2 - 0.02)
        for x in [-w / 2...(-w / 2 + 0.12), w / 2 - 0.12...w / 2] {
            box(.body, x, keyBed - 0.01...keyBed + 0.06, front...d / 2 - 0.005, round: 0.01)
        }
        for (x, z) in [(-w / 2 + 0.14, front - 0.08), (w / 2 - 0.14, front - 0.08), (-w * 0.2, -d / 2 + 0.3)]
        {
            cylinder(.legs, x: x, z: z, y: 0.05...keyBed - 0.04, radius: 0.035, top: 0.055)
            cylinder(.metal, x: x, z: z, y: 0...0.05, radius: 0.025)
        }
        box(.legs, -0.09...0.09, 0.05...0.09, front - 0.2...front - 0.12)
        for x in [-0.07, 0, 0.07] {
            rod(.legs, [x * 0.6, 0.08, front - 0.16], [x * 0.6, keyBed - 0.03, front - 0.16], radius: 0.008)
            box(.metal, x - 0.012...x + 0.012, 0.05...0.065, front - 0.14...front - 0.02, round: 0.004)
        }
    }

    private mutating func digitalPiano(_ w: Double, _ h: Double, _ d: Double) {
        let bed = h - 0.13
        box(.body, -w / 2...w / 2, bed...h - 0.05, -d / 2...d / 2, round: 0.008)
        box(.body, -w / 2...w / 2, h - 0.055...h, -d / 2...d / 2 - 0.19, round: 0.008)
        keys(-w / 2 + 0.07...w / 2 - 0.07, y: h - 0.03, d / 2 - 0.17...d / 2 - 0.02)
        for x in [-w / 2...(-w / 2 + 0.03), w / 2 - 0.03...w / 2] {
            box(.body, x, 0...bed + 0.01, -d / 2...d / 2 - 0.12)
            box(.body, x, 0...0.05, -d / 2...d / 2)
        }
        box(.front, -w / 2 + 0.03...w / 2 - 0.03, bed * 0.35...bed, -d / 2 + 0.02...(-d / 2 + 0.04))
        box(.body, -w / 2 + 0.03...w / 2 - 0.03, 0.06...0.12, -d / 2 + 0.02...(-d / 2 + 0.1))
        for x in [-0.07, 0, 0.07] {
            box(.metal, x - 0.012...x + 0.012, 0.08...0.095, -d / 2 + 0.08...(-d / 2 + 0.22), round: 0.004)
        }
    }

    // MARK: Fireplace

    mutating func fireplace(_ w: Double, _ h: Double, _ d: Double) {
        let pier = w * 0.2
        let shelf = min(0.06, h * 0.06)
        let opening = h * 0.62
        let depth = d / 2 - min(0.04, d * 0.15)
        for x in [-w / 2 + 0.03...(-w / 2 + pier), w / 2 - pier...w / 2 - 0.03] {
            box(.body, x, 0...h - shelf, -d / 2...depth, round: 0.006)
        }
        box(.body, -w / 2 + pier...w / 2 - pier, opening...h - shelf, -d / 2...depth, round: 0.006)
        box(.top, -w / 2...w / 2, h - shelf...h, -d / 2...d / 2, round: 0.008)
        // Dark inside, with a hearth to lay the wood on.
        box(.screen, -w / 2 + pier...w / 2 - pier, 0.03...opening, -d / 2...(-d / 2 + 0.03), round: 0)
        box(.top, -w / 2 + pier...w / 2 - pier, 0...0.03, -d / 2...depth, round: 0.004)
        let inside = w / 2 - pier - 0.06
        let middle = (-d / 2 + 0.03 + depth) / 2
        let thick = min(0.045, (depth + d / 2) * 0.18, opening * 0.12)
        for (y, z) in [
            (0.03 + thick, middle - thick * 1.1), (0.03 + thick, middle + thick * 1.1),
            (0.03 + thick * 2.7, middle),
        ] {
            rod(.accent, [-inside * 0.8, y, z], [inside * 0.8, y, z], radius: thick)
        }
    }
}
