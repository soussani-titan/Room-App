import Foundation
import SDCatalog
import SDCore

/// Where a piece of furniture is in the 3D view.
public struct ItemPlace: Sendable, Equatable, Identifiable {
    public let item: PlacedItem
    /// The middle of its base.
    public let base: SIMD3<Double>
    /// The outdoor direction, for what hangs on an outside wall. It disappears with that wall.
    public let outward: PlanPoint?

    public var id: PlacedItem.ID { item.id }
}

/// A line of sight.
public struct Ray: Sendable, Equatable {
    public var origin: SIMD3<Double>
    public var direction: SIMD3<Double>

    public init(origin: SIMD3<Double>, direction: SIMD3<Double>) {
        self.origin = origin
        self.direction = direction
    }

    /// Where it meets a level plane, on the plan. Nil when that is behind or too far to be meant.
    public func meets(height: Double) -> PlanPoint? {
        let distance = (height - origin.y) / direction.y
        guard distance.isFinite, distance > 0, distance < 200 else { return nil }
        let point = origin + direction * distance
        return [point.x, point.z]
    }
}

public enum ItemScene {
    /// Everything that is not hidden, on floors that exist.
    public static func places(of items: [PlacedItem], in building: Building) -> [ItemPlace] {
        building.floors.flatMap { floor -> [ItemPlace] in
            let own = items.filter { $0.floor == floor.id && !$0.isHidden }
            guard !own.isEmpty else { return [] }
            let rooms = floor.rooms.map { ($0, floor.outline(of: $0, .centerline)) }
            let facades = floor.facades().compactMap { id, side in
                floor.wall(id).map { ($0, $0.normal(side)) }
            }
            return own.map { item in
                let room = rooms.first { PlanGeometry.contains($0.1, item.position) }?.0
                let height = floor.elevation + (room?.floorBuildUp ?? 0) + item.elevation
                var outward: PlanPoint?
                if item.mount == .wall {
                    let back = item.position - item.front * (item.size.z / 2)
                    outward =
                        facades.first { wall, normal in
                            normal.dot(item.front) < -0.9
                                && PlanGeometry.distance(from: back, toSegment: wall.start, wall.end)
                                    < wall.thickness + 0.1
                        }?.1
                }
                return ItemPlace(
                    item: item, base: [item.position.x, height, item.position.y], outward: outward)
            }
        }
    }

    public static func isCutAway(_ place: ItemPlace, towardCamera: PlanPoint) -> Bool {
        guard let outward = place.outward else { return false }
        return outward.dot(towardCamera.normalized) > 0.1
    }

    /// The first item along a line of sight, and where it is hit.
    public static func hit(_ ray: Ray, _ places: [ItemPlace]) -> (place: ItemPlace, point: SIMD3<Double>)? {
        var best: (place: ItemPlace, distance: Double)?
        for place in places {
            guard let distance = distance(ray, to: place), distance < best?.distance ?? .infinity else {
                continue
            }
            best = (place, distance)
        }
        return best.map { ($0.place, ray.origin + ray.direction * $0.distance) }
    }

    private static func distance(_ ray: Ray, to place: ItemPlace) -> Double? {
        let item = place.item
        let offset = ray.origin - place.base
        func local(_ vector: SIMD3<Double>) -> SIMD3<Double> {
            let flat = PlanPoint(x: vector.x, y: vector.z)
            return [item.along.dot(flat), vector.y, item.front.dot(flat)]
        }
        let (origin, direction) = (local(offset), local(ray.direction))
        // Thin things like pictures and rugs need something to aim at.
        let half = pointwiseMax(item.size / 2, [0.06, 0.03, 0.06])
        let (low, high) = (SIMD3(-half.x, 0, -half.z), SIMD3(half.x, 2 * half.y, half.z))
        var (near, far) = (0.0, Double.infinity)
        for axis in 0..<3 {
            if abs(direction[axis]) < 1e-12 {
                guard origin[axis] >= low[axis], origin[axis] <= high[axis] else { return nil }
                continue
            }
            let (a, b) = (
                (low[axis] - origin[axis]) / direction[axis], (high[axis] - origin[axis]) / direction[axis]
            )
            near = max(near, min(a, b))
            far = min(far, max(a, b))
        }
        return near <= far ? near : nil
    }

    /// The box an item takes up, to measure to.
    public static func box(_ place: ItemPlace) -> MeshData {
        var mesh = MeshData()
        let item = place.item
        func corner(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> {
            let flat = item.along * (x * item.size.x / 2) + item.front * (z * item.size.z / 2)
            return place.base + [flat.x, y * item.size.y, flat.y]
        }
        func flat(_ vector: PlanPoint) -> SIMD3<Double> { [vector.x, 0, vector.y] }
        let (along, front, up) = (flat(item.along), flat(item.front), SIMD3<Double>(0, 1, 0))
        for side in [-1.0, 1] {
            mesh.addPolygon(
                [corner(side, 0, -1), corner(side, 0, 1), corner(side, 1, 1), corner(side, 1, -1)],
                normal: along * side, uAxis: front, vAxis: up)
            mesh.addPolygon(
                [corner(-1, 0, side), corner(1, 0, side), corner(1, 1, side), corner(-1, 1, side)],
                normal: front * side, uAxis: along, vAxis: up)
        }
        mesh.addPolygon(
            [corner(-1, 1, -1), corner(1, 1, -1), corner(1, 1, 1), corner(-1, 1, 1)], normal: up,
            uAxis: along, vAxis: front)
        return mesh
    }

    /// The edges of a box around an item, to show that it is selected.
    public static func frame(_ size: SIMD3<Double>) -> MeshData {
        let margin = 0.015
        let bar = 0.006
        let (x, z) = (size.x / 2 + margin, size.z / 2 + margin)
        let (low, high) = (0.002, size.y + margin)
        var shaper = Shaper()
        func range(_ middle: Double) -> ClosedRange<Double> { middle - bar...middle + bar }
        for a in [-1.0, 1] {
            for b in [-1.0, 1] {
                shaper.box(.accent, range(a * x), low - bar...high + bar, range(b * z))
                shaper.box(.accent, -x...x, range(a < 0 ? low : high), range(b * z))
                shaper.box(.accent, range(b * x), range(a < 0 ? low : high), -z...z)
            }
        }
        return shaper.meshes.first?.mesh ?? MeshData()
    }
}

extension Ray {
    /// The line of sight through a point on the screen.
    /// - Parameters:
    ///   - point: from -1 to 1, to the right and up.
    ///   - fieldOfView: from bottom to top, in degrees.
    public init(
        from eye: SIMD3<Double>, towards target: SIMD3<Double>, through point: SIMD2<Double>, aspect: Double,
        fieldOfView: Double
    ) {
        let forward = unit(target - eye)
        let right = unit(cross(forward, [0, 1, 0]))
        let up = cross(right, forward)
        let height = tan(fieldOfView * .pi / 360)
        self.init(
            origin: eye,
            direction: unit(forward + right * (point.x * height * aspect) + up * (point.y * height)))
    }

    /// The same line in a home's own coordinates.
    public func onPlan(_ placement: HomePlacement) -> Ray {
        Ray(origin: placement.toPlan(origin), direction: placement.directionToPlan(direction))
    }
}

extension OrbitCamera {
    /// The line of sight through a point on the screen.
    /// - Parameter point: from -1 to 1, to the right and up.
    public func ray(through point: SIMD2<Double>, aspect: Double) -> Ray {
        Ray(
            from: position, towards: target, through: point, aspect: aspect,
            fieldOfView: Self.fieldOfViewDegrees)
    }
}
