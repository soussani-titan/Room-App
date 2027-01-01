import Foundation

/// The root of everything a user saves.
public struct Project: Codable, Sendable, Equatable, Identifiable {
    /// Bump when the JSON shape changes, and add a migration in SDPersistence.
    public static let currentSchemaVersion = 4

    public var schemaVersion: Int
    public let id: UUID
    public var name: String
    public let createdAt: Date
    public var modifiedAt: Date
    /// Counts edits. Lets the journal know which edits `project.json` already contains.
    public var revision: Int
    public var building: Building

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date(), building: Building = Building()) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.modifiedAt = createdAt
        self.revision = 0
        self.building = building
    }

    /// The same content as a separate project.
    public func copy(named name: String, now: Date = Date()) -> Project {
        var copy = Project(name: name, createdAt: now, building: building)
        copy.revision = revision
        return copy
    }

    /// Trims the name; returns nil when nothing usable is left.
    public static func validatedName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : String(name.prefix(80))
    }
}
