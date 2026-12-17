import Foundation

/// Stand einer Verbindung zu einer Plattform.
public enum VerbindungsStatus: String, Codable, Hashable, Sendable, CaseIterable {
    case offen
    case verbunden
    /// Anmeldung abgelaufen oder Erneuern gescheitert (Posten, P04).
    case neuVerbinden = "neu_verbinden"
    case getrennt
}

/// Verbindung eines Kanals zu einer Plattform. Status, Name und Link schreibt nur der Server.
public struct Verbindung: Codable, Hashable, Sendable {
    public var plattform: Plattform
    public var status: VerbindungsStatus
    /// Konto-Name bei der Plattform, z. B. DESTENY.
    public var name: String?
    public var link: String?
    /// Startwerte für „Anpassen“ im Post-Blatt.
    public var voreinstellungen: PostEinstellungen?

    public init(
        plattform: Plattform,
        status: VerbindungsStatus,
        name: String? = nil,
        link: String? = nil,
        voreinstellungen: PostEinstellungen? = nil
    ) {
        self.plattform = plattform
        self.status = status
        self.name = name
        self.link = link
        self.voreinstellungen = voreinstellungen
    }
}

/// Ein Kanal (z. B. Nathan, DESTENY).
public struct Kanal: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb. Endgültig gelöscht wird nie.
    public var geloeschtAm: Zeitpunkt?
    public var name: String
    /// Takt-Ziel für Videos ohne Format („Einzeln“). Ohne Wert gibt es keine Zeile „Einzeln“.
    public var taktEinzeln: TaktZiel?
    /// Sprache der Videos, z. B. `en`.
    public var spracheVideos: String
    /// Sprech-Tempo in Wörtern je Minute (Start 150, später gemessen).
    public var tempoWoerterProMinute: Int
    public var verbindungen: [Verbindung]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        name: String,
        taktEinzeln: TaktZiel? = nil,
        spracheVideos: String,
        tempoWoerterProMinute: Int = 150,
        verbindungen: [Verbindung] = [],
        geloeschtAm: Zeitpunkt? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.name = name
        self.taktEinzeln = taktEinzeln
        self.spracheVideos = spracheVideos
        self.tempoWoerterProMinute = tempoWoerterProMinute
        self.verbindungen = verbindungen
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case name
        case taktEinzeln = "takt_einzeln"
        case spracheVideos = "sprache_videos"
        case tempoWoerterProMinute = "tempo_woerter_pro_minute"
        case verbindungen
    }
}
