import SDCore

enum WallMesher {
    /// A part of one side of a wall that is drawn on its own.
    struct Zone {
        let side: Wall.Side
        /// Above the floor slab.
        let heights: ClosedRange<Double>
    }

    /// A closed mesh of the wall with its openings cut out.
    static func mesh(
        _ wall: Wall, footprint: WallFootprint, elevation: Double, finished: Bool = false
    ) -> MeshData {
        meshes(wall, footprint: footprint, elevation: elevation, finished: finished, zones: []).body
    }

    /// - Returns: the wall without its zones, and one mesh for each zone. Together they are closed.
    static func meshes(
        _ wall: Wall, footprint: WallFootprint, elevation: Double, finished: Bool, zones: [Zone]
    ) -> (body: MeshData, zones: [MeshData]) {
        // Cuts run across the wall from the positive face to the negative face.
        struct Cut {
            var positive: PlanPoint
            var negative: PlanPoint
            /// Set at the wall's ends, where the cut bends through the joint.
            var node: PlanPoint?
        }
        let direction = wall.direction
        let positiveNormal = wall.normal(.positive)
        func cut(at distance: Double) -> Cut {
            let center = wall.start + direction * distance
            return Cut(
                positive: center + wall.faceShift(.positive, finished: finished),
                negative: center + wall.faceShift(.negative, finished: finished))
        }

        // Openings stay clear of the mitred ends.
        let free = footprint.freeRange(of: wall)

        typealias Band = ClosedRange<Double>
        struct Column {
            let from: Cut
            let to: Cut
            let solid: [Band]
        }
        let full: [Band] = [0...wall.height]
        var columns: [Column] = []
        var previous = Cut(
            positive: footprint.start.positive, negative: footprint.start.negative, node: footprint.start.node
        )
        for opening in wall.openings.sorted(by: { $0.center < $1.center }) {
            let from = max(opening.center - opening.width / 2, free.lowerBound)
            let to = min(opening.center + opening.width / 2, free.upperBound)
            guard to - from > PlanGeometry.tolerance else { continue }
            let bottom = max(opening.sill, 0)
            let top = min(opening.sill + opening.height, wall.height)
            guard top > bottom else { continue }
            var solid: [Band] = []
            if bottom > 0 { solid.append(0...bottom) }
            if top < wall.height { solid.append(top...wall.height) }
            columns.append(Column(from: previous, to: cut(at: from), solid: full))
            columns.append(Column(from: cut(at: from), to: cut(at: to), solid: solid))
            previous = cut(at: to)
        }
        let last = Cut(
            positive: footprint.end.positive, negative: footprint.end.negative, node: footprint.end.node)
        columns.append(Column(from: previous, to: last, solid: full))

        var mesh = MeshData()
        func world(_ point: PlanPoint, _ height: Double) -> SIMD3<Double> {
            [point.x, elevation + height, point.y]
        }
        func flat(_ vector: PlanPoint) -> SIMD3<Double> { [vector.x, 0, vector.y] }
        let up: SIMD3<Double> = [0, 1, 0]
        func addVertical(
            _ a: PlanPoint, _ b: PlanPoint, _ band: Band, normal: PlanPoint, to mesh: inout MeshData
        ) {
            guard (b - a).length > PlanGeometry.tolerance, band.upperBound - band.lowerBound > 1e-6 else {
                return
            }
            mesh.addPolygon(
                [
                    world(a, band.lowerBound), world(b, band.lowerBound), world(b, band.upperBound),
                    world(a, band.upperBound),
                ], normal: flat(normal), uAxis: flat((b - a).normalized), vAxis: up)
        }
        var covered = zones.map { _ in MeshData() }
        func addFace(_ a: PlanPoint, _ b: PlanPoint, _ band: Band, _ side: Wall.Side) {
            var low = band.lowerBound
            let normal = side == .positive ? positiveNormal : -positiveNormal
            for (index, zone) in zones.enumerated().sorted(by: {
                $0.element.heights.lowerBound < $1.element.heights.lowerBound
            })
            where zone.side == side {
                let from = max(zone.heights.lowerBound, low)
                let to = min(zone.heights.upperBound, band.upperBound)
                guard to > from else { continue }
                addVertical(a, b, low...from, normal: normal, to: &mesh)
                addVertical(a, b, from...to, normal: normal, to: &covered[index])
                low = to
            }
            addVertical(a, b, low...band.upperBound, normal: normal, to: &mesh)
        }
        func addEnd(_ cut: Cut, outward: PlanPoint, bands: [Band]) {
            for band in bands {
                for (a, b) in [
                    (cut.positive, cut.node ?? cut.negative), (cut.node ?? cut.negative, cut.negative),
                ] {
                    let perpendicular = (b - a).normalized.perpendicular
                    addVertical(
                        a, b, band, normal: perpendicular.dot(outward) >= 0 ? perpendicular : -perpendicular,
                        to: &mesh)
                }
            }
        }

        for (index, column) in columns.enumerated() {
            let outline =
                [
                    column.from.positive, column.to.positive, column.to.node, column.to.negative,
                    column.from.negative, column.from.node,
                ].compactMap(\.self)
            for band in column.solid {
                addFace(column.from.positive, column.to.positive, band, .positive)
                addFace(column.from.negative, column.to.negative, band, .negative)
                let triangles = PlanGeometry.triangulate(outline)
                for (height, normal) in [(band.upperBound, up), (band.lowerBound, -up)] {
                    mesh.addTriangles(
                        outline.map { world($0, height) }, triangles, normal: normal,
                        uAxis: flat(direction), vAxis: flat(positiveNormal))
                }
            }
            // The sides of an opening: wherever this column is open and its neighbour is not.
            guard column.solid != full else { continue }
            let open = gaps(in: column.solid, height: wall.height)
            if index > 0 { addEnd(column.from, outward: direction, bands: open) }
            if index + 1 < columns.count { addEnd(column.to, outward: -direction, bands: open) }
        }
        addEnd(columns[0].from, outward: -direction, bands: full)
        addEnd(last, outward: direction, bands: full)
        return (mesh, covered)
    }

    private static func gaps(in solid: [ClosedRange<Double>], height: Double) -> [ClosedRange<Double>] {
        var gaps: [ClosedRange<Double>] = []
        var bottom = 0.0
        for band in solid {
            if band.lowerBound > bottom { gaps.append(bottom...band.lowerBound) }
            bottom = band.upperBound
        }
        if bottom < height { gaps.append(bottom...height) }
        return gaps
    }

    /// A thin panel in the middle of an opening: a door leaf or a pane of glass.
    static func panel(_ opening: Opening, in wall: Wall, thickness: Double, elevation: Double) -> MeshData {
        var leaf = wall
        let middle = wall.start + wall.normal(.positive) * wall.shift
        leaf.start = middle + wall.direction * (opening.center - opening.width / 2)
        leaf.end = middle + wall.direction * (opening.center + opening.width / 2)
        leaf.shift = 0
        leaf.thickness = thickness
        leaf.height = opening.height
        leaf.openings = []
        let offset = leaf.normal(.positive) * thickness / 2
        let footprint = WallFootprint(
            start: .init(positive: leaf.start + offset, negative: leaf.start - offset, node: leaf.start),
            end: .init(positive: leaf.end + offset, negative: leaf.end - offset, node: leaf.end))
        return mesh(leaf, footprint: footprint, elevation: elevation + opening.sill)
    }
}
