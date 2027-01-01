import Foundation

/// The root of everything a user saves. Geometry joins this type in M1a.
public struct Project: Codable, Sendable, Equatable, Identifiable {
    /// Bump when the JSON shape changes, and add a migration in SDPersistence.
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let id: UUID
    public var name: String
    public let createdAt: Date
    public var modifiedAt: Date

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.modifiedAt = createdAt
    }

    /// Trims the name; returns nil when nothing usable is left.
    public static func validatedName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : String(name.prefix(80))
    }
}
