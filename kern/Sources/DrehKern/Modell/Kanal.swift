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
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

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

    enum CodingKeys: String, CodingKey, CaseIterable {
        case plattform
        case status
        case name
        case link
        case voreinstellungen
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        plattform = try c.lesen(CodingKeys.plattform)
        status = try c.lesen(CodingKeys.status)
        name = try c.lesenOptional(CodingKeys.name)
        link = try c.lesenOptional(CodingKeys.link)
        voreinstellungen = try c.lesenOptional(CodingKeys.voreinstellungen)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(plattform, CodingKeys.plattform)
        try c.schreiben(status, CodingKeys.status)
        try c.schreibenOptional(name, CodingKeys.name)
        try c.schreibenOptional(link, CodingKeys.link)
        try c.schreibenOptional(voreinstellungen, CodingKeys.voreinstellungen)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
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
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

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

    enum CodingKeys: String, CodingKey, CaseIterable {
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

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        version = try c.lesen(CodingKeys.version)
        geloeschtAm = try c.lesenOptional(CodingKeys.geloeschtAm)
        name = try c.lesen(CodingKeys.name)
        taktEinzeln = try c.lesenOptional(CodingKeys.taktEinzeln)
        spracheVideos = try c.lesen(CodingKeys.spracheVideos)
        tempoWoerterProMinute = try c.lesen(CodingKeys.tempoWoerterProMinute)
        verbindungen = try c.lesen(CodingKeys.verbindungen)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(version, CodingKeys.version)
        try c.schreibenOptional(geloeschtAm, CodingKeys.geloeschtAm)
        try c.schreiben(name, CodingKeys.name)
        try c.schreibenOptional(taktEinzeln, CodingKeys.taktEinzeln)
        try c.schreiben(spracheVideos, CodingKeys.spracheVideos)
        try c.schreiben(tempoWoerterProMinute, CodingKeys.tempoWoerterProMinute)
        try c.schreiben(verbindungen, CodingKeys.verbindungen)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
