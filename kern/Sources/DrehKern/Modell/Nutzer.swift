import Foundation

/// Wie der Text im Dreh zuerst erscheint: zum Ablesen oder frei (nur Stichworte).
public enum DrehTextModus: String, Codable, Hashable, Sendable, CaseIterable {
    case ablesen
    case frei
}

/// Der Nutzer (in der Oberfläche: das Konto).
public struct Nutzer: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var email: String
    /// Sprache der App (`de` oder `en`).
    public var sprache: String
    public var drehText: DrehTextModus

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        email: String,
        sprache: String = "de",
        drehText: DrehTextModus = .ablesen
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.email = email
        self.sprache = sprache
        self.drehText = drehText
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case email
        case sprache
        case drehText = "dreh_text"
    }
}
