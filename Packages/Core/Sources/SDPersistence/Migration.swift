import Foundation
import SDCore

/// Upgrades stored JSON one schema version at a time, before it is decoded.
///
/// Each step works on raw JSON, so it keeps working when the Swift types move on.
enum Migration {
    typealias JSON = [String: Any]

    static func upgrade(_ data: Data) throws -> Data {
        guard var json = try JSONSerialization.jsonObject(with: data) as? JSON,
            var version = json["schemaVersion"] as? Int
        else { throw CocoaError(.propertyListReadCorrupt) }
        let supported = Project.currentSchemaVersion
        guard version <= supported else {
            throw ProjectStore.StoreError.newerSchema(found: version, supported: supported)
        }
        guard version < supported else { return data }
        while version < supported {
            switch version {
            case 1:  // 0.1.0 had no geometry and no journal.
                json["revision"] = 0
                json["building"] = ["floors": [Any]()]
            case 2:  // 0.2.0 walls were always centred on their line.
                json["building"] = centringWalls(json["building"] as? JSON ?? [:])
            case 3:  // 0.2.1 had no measurements and no planned layers on floors and ceilings.
                json["building"] = addingMeasurements(json["building"] as? JSON ?? [:])
            case 4:  // 0.3 had no furniture.
                let id = json["id"] as? String ?? UUID().uuidString
                json["designs"] = [["id": id, "name": "Design 1", "items": [Any]()] as JSON]
                json["activeDesign"] = id
            case 5: break  // 0.4 had no kitchens and no built-to-measure furniture. Both are optional.
            default:
                throw CocoaError(.propertyListReadCorrupt)
            }
            version += 1
            json["schemaVersion"] = version
        }
        return try JSONSerialization.data(withJSONObject: json)
    }

    private static func addingMeasurements(_ building: JSON) -> JSON {
        var building = building
        building["floors"] = (building["floors"] as? [JSON] ?? []).map { floor in
            var floor = floor
            let isScanned = floor["scanFrame"] != nil
            floor["measurements"] = floor["measurements"] ?? [Any]()
            floor["rooms"] = (floor["rooms"] as? [JSON] ?? []).map { room in
                room.merging([
                    "floorBuildUp": 0.0, "ceilingBuildUp": 0.0,
                    "ceilingProvenance": isScanned ? "scanned" : "manual",
                ]) { current, _ in current }
            }
            return floor
        }
        return building
    }

    private static func centringWalls(_ building: JSON) -> JSON {
        var building = building
        building["floors"] = (building["floors"] as? [JSON] ?? []).map { floor in
            var floor = floor
            floor["walls"] = (floor["walls"] as? [JSON] ?? []).map { wall in
                wall.merging(["shift": 0.0]) { current, _ in current }
            }
            return floor
        }
        return building
    }
}
