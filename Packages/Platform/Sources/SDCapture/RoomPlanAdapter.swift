#if canImport(RoomPlan) && !targetEnvironment(simulator)
    import Foundation
    import RoomPlan
    import SDCore
    import SDScan
    import simd

    extension ScannedRoom {
        /// - Parameter id: the scan part's id, which stays the same when RoomPlan renumbers rooms.
        init(_ room: CapturedRoom, id: UUID) {
            self.init(
                id: id,
                walls: room.walls.map { surface in
                    let box = PlacedBox(surface.transform, surface.dimensions)
                    return Wall(
                        id: surface.identifier, start: box.left, end: box.right, bottom: box.bottom,
                        top: box.top, confidence: Confidence(surface.confidence),
                        isCurved: surface.curve != nil)
                },
                openings: room.doors.map { Opening($0, kind: .door) }
                    + room.windows.map { Opening($0, kind: .window) }
                    + room.openings.map { Opening($0, kind: .passage) },
                objects: room.objects.map { object in
                    let box = PlacedBox(object.transform, object.dimensions)
                    return Object(
                        id: object.identifier, category: object.category.name, kind: object.kind,
                        center: box.center, direction: box.direction, size: SIMD3(object.dimensions),
                        bottom: box.bottom, confidence: Confidence(object.confidence))
                },
                floor: room.floors.max {
                    $0.dimensions.x * $0.dimensions.y < $1.dimensions.x * $1.dimensions.y
                }
                .map { floor in
                    floor.polygonCorners.map { corner in
                        let world = floor.transform * SIMD4(corner, 1)
                        return [Double(world.x), Double(world.z)]
                    }
                } ?? [],
                suggestedType: room.roomType,
                areas: room.sections.compactMap { section in
                    section.label.roomType.map {
                        Area(type: $0, center: [Double(section.center.x), Double(section.center.z)])
                    }
                })
        }
    }

    extension CapturedRoom.Object.Category {
        /// Spelled out, because these names are saved and decide which piece is placed.
        var name: String {
            switch self {
            case .storage: "storage"
            case .refrigerator: "refrigerator"
            case .stove: "stove"
            case .bed: "bed"
            case .sink: "sink"
            case .washerDryer: "washerDryer"
            case .toilet: "toilet"
            case .bathtub: "bathtub"
            case .oven: "oven"
            case .dishwasher: "dishwasher"
            case .table: "table"
            case .sofa: "sofa"
            case .chair: "chair"
            case .fireplace: "fireplace"
            case .television: "television"
            case .stairs: "stairs"
            @unknown default: String(describing: self)
            }
        }
    }

    extension CapturedRoom.Object {
        /// For example "shelf", or "dining rectangular".
        fileprivate var kind: String? {
            let words = attributes.map { "\($0.rawValue) \(String(describing: $0))" }
            return words.isEmpty ? nil : words.joined(separator: " ")
        }
    }

    extension CapturedRoom.Section.Label {
        fileprivate var roomType: RoomType? {
            switch self {
            case .livingRoom, .diningRoom: .living
            case .kitchen: .kitchen
            case .bedroom: .bedroom
            case .bathroom: .bathroom
            case .unidentified: nil
            @unknown default: nil
            }
        }
    }

    extension ScannedRoom.Opening {
        fileprivate init(_ surface: CapturedRoom.Surface, kind: SDCore.Opening.Kind) {
            let box = PlacedBox(surface.transform, surface.dimensions)
            self.init(
                id: surface.identifier, kind: kind, center: box.center, direction: box.direction,
                width: Double(surface.dimensions.x), bottom: box.bottom, top: box.top)
        }
    }

    extension ScannedRoom.Confidence {
        fileprivate init(_ confidence: CapturedRoom.Confidence) {
            switch confidence {
            case .high: self = .high
            case .medium: self = .medium
            case .low: self = .low
            @unknown default: self = .low
            }
        }
    }

    extension CapturedRoom {
        /// Ways out of the room that a person can walk through.
        var doorways: [DoorwayWatcher.Doorway] {
            (doors + openings).map { surface in
                let box = PlacedBox(surface.transform, surface.dimensions)
                return .init(
                    center: box.center, direction: box.direction, width: Double(surface.dimensions.x))
            }
        }

        fileprivate var roomType: RoomType? {
            if objects.contains(where: { $0.category == .toilet }),
                !objects.contains(where: { $0.category == .bathtub }),
                sections.allSatisfy({ $0.label != .bathroom })
            {
                return .toilet
            }
            return sections.lazy.compactMap(\.label.roomType).first
        }

        func seen(_ sightings: Sightings) -> Seen {
            let objects = sightings.naming(ScannedRoom(self, id: identifier)).objects
            return Seen(
                walls: walls.count, doors: doors.count, windows: windows.count,
                furniture: Dictionary(objects.map { ($0.category, 1) }, uniquingKeysWith: +))
        }
    }

    /// A RoomPlan surface or object seen from above. Its x axis runs along the wall, y is up.
    private struct PlacedBox {
        let center: PlanPoint
        let direction: PlanPoint
        let left: PlanPoint
        let right: PlanPoint
        let bottom: Double
        let top: Double

        init(_ transform: simd_float4x4, _ dimensions: simd_float3) {
            let position = transform.columns.3
            let axis = transform.columns.0
            center = [Double(position.x), Double(position.z)]
            direction = PlanPoint(Double(axis.x), Double(axis.z)).normalized
            left = center - direction * Double(dimensions.x) / 2
            right = center + direction * Double(dimensions.x) / 2
            bottom = Double(position.y - dimensions.y / 2)
            top = Double(position.y + dimensions.y / 2)
        }
    }
#endif
