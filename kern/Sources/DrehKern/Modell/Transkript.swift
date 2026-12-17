import Foundation

/// Ein gehörtes Wort mit Zeiten (ms ab Beginn des Clips).
public struct Wort: Codable, Hashable, Sendable {
    public var wort: String
    public var vonMs: Int
    public var bisMs: Int

    public init(wort: String, vonMs: Int, bisMs: Int) {
        self.wort = wort
        self.vonMs = vonMs
        self.bisMs = bisMs
    }

    enum CodingKeys: String, CodingKey {
        case wort
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
    }
}

/// Transkript eines Clips: die gehörten Wörter mit Zeiten. Bleibt auf dem Gerät und in der Übergabe.
public struct Transkript: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var clipId: Kennung
    /// Sprache, z. B. `en`.
    public var sprache: String
    public var woerter: [Wort]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        clipId: Kennung,
        sprache: String,
        woerter: [Wort]
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.clipId = clipId
        self.sprache = sprache
        self.woerter = woerter
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case clipId = "clip_id"
        case sprache
        case woerter
    }
}
