import Foundation

/// Art eines Drehs.
public enum DrehArt: String, Codable, Hashable, Sendable, CaseIterable {
    case teilFuerTeil = "teil_fuer_teil"
    case inEinemDurch = "in_einem_durch"
    case nachdrehen
    /// Frei drehen: ohne Video und ohne Teile; die Clips gehen ins Material (siehe `FreiDrehen`).
    case frei
    /// Dynamischer Dreh (DA01): eine Sitzung mit beliebig vielen Aufnahmen. Der Bereich steht je Aufnahme im Ereignis
    /// `aufnahme_start` (`bereich_id`); der Dreh hat darum keine Teile (`teilIds` leer) und gehört zu einem Video.
    case dynamisch
}

/// Ein Dreh eines Videos (bei `frei` ohne Video).
public struct Dreh: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    /// Fehlt nur bei Art `frei`.
    public var videoId: Kennung?
    /// Laufende Nummer des Drehs je Video (für Clip-Namen: `L02`).
    public var nummer: Int
    public var art: DrehArt
    /// Die gewählten Teile.
    public var teilIds: [Kennung]
    public var start: Zeitpunkt
    public var ende: Zeitpunkt?

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        videoId: Kennung?,
        nummer: Int,
        art: DrehArt,
        teilIds: [Kennung],
        start: Zeitpunkt,
        ende: Zeitpunkt? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.videoId = videoId
        self.nummer = nummer
        self.art = art
        self.teilIds = teilIds
        self.start = start
        self.ende = ende
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case videoId = "video_id"
        case nummer
        case art
        case teilIds = "teil_ids"
        case start
        case ende
    }
}
