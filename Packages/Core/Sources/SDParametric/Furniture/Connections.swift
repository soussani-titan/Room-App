import SDCatalog
import SDCore

extension Shaper {
    /// Sockets, switches, pipes and cables. Small, but easy to find and to tell apart.
    mutating func connection(_ kind: Connection, _ count: Int, _ w: Double, _ h: Double, _ d: Double) {
        switch kind {
        case .socket, .cooker, .lightSwitch, .motionSensor, .thermostat, .network, .antenna, .intercom:
            box(.body, -w / 2...w / 2, 0...h, -d / 2...d / 2 - 0.002, round: 0.003)
            for index in 0..<count {
                insert(kind, x: (Double(index) - Double(count - 1) / 2) * (w / Double(count)), h, d)
            }
        case .floorSocket:
            box(.body, -w / 2...w / 2, 0...h - 0.001, -d / 2...d / 2, round: 0.002)
            cylinder(.accent, y: h - 0.002...h, radius: w * 0.3)
        case .floorDrain:
            box(.body, -w / 2...w / 2, 0...h - 0.001, -d / 2...d / 2, round: 0.002)
            for index in -2...2 {
                let x = Double(index) * w * 0.15
                box(.accent, x - w * 0.03...x + w * 0.03, h - 0.002...h, -d * 0.35...d * 0.35, round: 0)
            }
        case .ceilingLight:
            cylinder(.body, y: h * 0.4...h, radius: w / 2)
            cylinder(.accent, y: 0...h * 0.5, radius: w * 0.12)
        case .smokeAlarm:
            cylinder(.body, y: 0...h, radius: w * 0.42, top: w / 2)
            cylinder(.accent, x: w * 0.2, y: -0.0005...0.002, radius: 0.004)
        case .wallLight:
            cylinderForward(.body, at: [0, h / 2, -d / 2], length: d * 0.6, radius: w / 2)
            cylinderForward(.accent, at: [0, h / 2, -d / 2], length: d, radius: w * 0.12)
        case .fan:
            box(.body, -w / 2...w / 2, 0...h, -d / 2...d / 2 - 0.004, round: 0.006)
            for index in -2...2 {
                let y = h / 2 + Double(index) * h * 0.14
                box(
                    .accent, -w * 0.36...w * 0.36, y - h * 0.025...y + h * 0.025, d / 2 - 0.006...d / 2,
                    round: 0)
            }
        case .panel, .charger:
            box(.body, -w / 2...w / 2, 0...h, -d / 2...d / 2 - 0.004, round: 0.008)
            box(.accent, w * 0.36...w * 0.4, h * 0.42...h * 0.58, d / 2 - 0.008...d / 2, round: 0.001)
        case .coldWater, .hotWater, .drain, .gas:
            let radius = min(w, h) / 2
            cylinderForward(.accent, at: [0, h / 2, -d / 2], length: 0.006, radius: radius)
            cylinderForward(.body, at: [0, h / 2, -d / 2], length: d, radius: radius * 0.72)
        case .radiator, .cooling:
            let radius = min(w / 4, h / 2)
            for x in [radius - w / 2, w / 2 - radius] {
                cylinderForward(.accent, at: [x, h / 2, -d / 2], length: 0.006, radius: radius)
                cylinderForward(.body, at: [x, h / 2, -d / 2], length: d, radius: radius * 0.7)
            }
        case .floorHeating:
            // Only its edge. What is on the floor stays visible.
            let edge = 0.02
            box(.body, -w / 2...w / 2, 0...h, -d / 2...(-d / 2 + edge), round: 0)
            box(.body, -w / 2...w / 2, 0...h, d / 2 - edge...d / 2, round: 0)
            box(.body, -w / 2...(-w / 2 + edge), 0...h, -d / 2 + edge...d / 2 - edge, round: 0)
            box(.body, w / 2 - edge...w / 2, 0...h, -d / 2 + edge...d / 2 - edge, round: 0)
        }
    }

    /// What sits in the frame.
    private mutating func insert(_ kind: Connection, x: Double, _ h: Double, _ d: Double) {
        let (y, front) = (h / 2, d / 2)
        switch kind {
        case .socket:
            cylinderForward(.accent, at: [x, y, front - 0.0025], length: 0.0015, radius: 0.021)
            cylinderForward(.body, at: [x, y, front - 0.002], length: 0.0015, radius: 0.0195)
            for side in [-0.0095, 0.0095] {
                cylinderForward(
                    .accent, at: [x + side, y, front - 0.001], length: 0.001, radius: 0.003, segments: 12)
            }
        case .lightSwitch:
            box(
                .accent, x - 0.029...x + 0.029, y - 0.029...y + 0.029, front - 0.004...front - 0.0015,
                round: 0)
            box(.body, x - 0.028...x + 0.028, y - 0.028...y + 0.028, front - 0.004...front, round: 0.001)
        case .network:
            for side in [-0.012, 0.012] {
                box(
                    .accent, x + side - 0.007...x + side + 0.007, y - 0.007...y + 0.007,
                    front - 0.004...front - 0.001, round: 0)
            }
        case .antenna:
            for side in [-0.012, 0.012] {
                cylinderForward(.accent, at: [x + side, y, front - 0.004], length: 0.004, radius: 0.005)
            }
        case .motionSensor:
            cylinderForward(.accent, at: [x, y, front - 0.004], length: 0.004, radius: 0.016)
        default:
            box(.accent, x - 0.02...x + 0.02, y - 0.012...y + 0.018, front - 0.004...front - 0.001, round: 0)
        }
    }
}
