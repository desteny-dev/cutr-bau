import Foundation

/// Art eines Videos: Langvideo (quer), Short (hoch) oder Bild (quadratisch).
public enum VideoArt: String, Codable, Hashable, Sendable, CaseIterable {
    case langvideo
    case short
    case bild

    public var bildformat: Bildformat {
        switch self {
        case .langvideo: return .quer
        case .short: return .hoch
        case .bild: return .quadratisch
        }
    }
}

/// Ein Post: das Video steht auf einer Plattform online.
public struct Post: Codable, Hashable, Sendable {
    public var plattform: Plattform
    public var zeit: Zeitpunkt
    public var link: String?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(plattform: Plattform, zeit: Zeitpunkt, link: String? = nil) {
        self.plattform = plattform
        self.zeit = zeit
        self.link = link
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case plattform
        case zeit
        case link
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        plattform = try c.lesen(CodingKeys.plattform)
        zeit = try c.lesen(CodingKeys.zeit)
        link = try c.lesenOptional(CodingKeys.link)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(plattform, CodingKeys.plattform)
        try c.schreiben(zeit, CodingKeys.zeit)
        try c.schreibenOptional(link, CodingKeys.link)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}

/// Ein Video. Der Stand ist kein Feld: Er wird mit `Stand.von(...)` abgeleitet.
public struct Video: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb. Endgültig gelöscht wird nie.
    public var geloeschtAm: Zeitpunkt?
    public var kanalId: Kennung
    /// Ohne Format gehört das Video zu „Einzeln“.
    public var formatId: Kennung?
    public var titel: String
    /// Kurzer Titel für den Kalender: ein Wort ohne Leerzeichen, höchstens 6 Zeichen (setzt Claude beim Planen).
    /// Angezeigt wird immer `Kurztitel.anzeige(...)`; ein ungültiger Wert wird dort übergangen.
    public var kurztitel: String?
    public var art: VideoArt
    public var zielLaengeMs: Int?
    /// Format 2 (DA17): wie bei diesem Video gesprochen wird, Ablesen oder Frei. nil = es gilt die Vorgabe des Nutzers.
    public var drehText: DrehTextModus?
    /// DA20: ob der Rohschnitt Stille überspringt. nil = es gilt die Vorgabe (`wirksamesStilleAuslassen`).
    public var stilleAuslassen: Bool?
    /// Folge-Nummer im Format (Day 13 → 13); ohne Format die laufende Nummer (E1, E2 …).
    public var folgeNummer: Int?
    /// Bei Shorts: das Langvideo, aus dem der Short stammt.
    public var originalId: Kennung?
    /// Geplanter Tag (ohne Uhrzeit). Kein Stand.
    public var termin: Kalendertag?
    public var posts: [Post]
    /// Gesetzt, wenn „Fertig – zum Schnitt“ gedrückt wurde.
    public var zumSchnittUebergebenAm: Zeitpunkt?
    public var angelegtAm: Zeitpunkt
    /// Format 3 (PF1): Linse und Auflösung für dieses Video; nil = es gilt die des Formats (`Vorlage.kamera`).
    public var kamera: KameraAuswahl?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        kanalId: Kennung,
        formatId: Kennung? = nil,
        titel: String,
        kurztitel: String? = nil,
        art: VideoArt = .langvideo,
        zielLaengeMs: Int? = nil,
        drehText: DrehTextModus? = nil,
        stilleAuslassen: Bool? = nil,
        folgeNummer: Int? = nil,
        originalId: Kennung? = nil,
        termin: Kalendertag? = nil,
        posts: [Post] = [],
        zumSchnittUebergebenAm: Zeitpunkt? = nil,
        angelegtAm: Zeitpunkt,
        geloeschtAm: Zeitpunkt? = nil,
        kamera: KameraAuswahl? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.kanalId = kanalId
        self.formatId = formatId
        self.titel = titel
        self.kurztitel = kurztitel
        self.art = art
        self.zielLaengeMs = zielLaengeMs
        self.drehText = drehText
        self.stilleAuslassen = stilleAuslassen
        self.folgeNummer = folgeNummer
        self.originalId = originalId
        self.termin = termin
        self.posts = posts
        self.zumSchnittUebergebenAm = zumSchnittUebergebenAm
        self.angelegtAm = angelegtAm
        self.kamera = kamera
    }

    /// Zeitpunkt des ersten Posts, falls es einen gibt.
    public var ersterPost: Zeitpunkt? {
        posts.map(\.zeit).min()
    }

    /// Zeitpunkt des ersten Posts auf einer Plattform; ohne Plattform (nil) wie `ersterPost`.
    public func ersterPost(auf plattform: Plattform?) -> Zeitpunkt? {
        guard let plattform else { return ersterPost }
        return posts.filter { $0.plattform == plattform }.map(\.zeit).min()
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case kanalId = "kanal_id"
        case formatId = "format_id"
        case titel
        case kurztitel
        case art
        case zielLaengeMs = "ziel_laenge_ms"
        case drehText = "dreh_text"
        case stilleAuslassen = "stille_auslassen"
        case folgeNummer = "folge_nummer"
        case originalId = "original_id"
        case termin
        case posts
        case zumSchnittUebergebenAm = "zum_schnitt_uebergeben_am"
        case angelegtAm = "angelegt_am"
        case kamera
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        version = try c.lesen(CodingKeys.version)
        geloeschtAm = try c.lesenOptional(CodingKeys.geloeschtAm)
        kanalId = try c.lesen(CodingKeys.kanalId)
        formatId = try c.lesenOptional(CodingKeys.formatId)
        titel = try c.lesen(CodingKeys.titel)
        kurztitel = try c.lesenOptional(CodingKeys.kurztitel)
        art = try c.lesen(CodingKeys.art)
        zielLaengeMs = try c.lesenOptional(CodingKeys.zielLaengeMs)
        drehText = try c.lesenOptional(CodingKeys.drehText)
        stilleAuslassen = try c.lesenOptional(CodingKeys.stilleAuslassen)
        folgeNummer = try c.lesenOptional(CodingKeys.folgeNummer)
        originalId = try c.lesenOptional(CodingKeys.originalId)
        termin = try c.lesenOptional(CodingKeys.termin)
        posts = try c.lesen(CodingKeys.posts)
        zumSchnittUebergebenAm = try c.lesenOptional(CodingKeys.zumSchnittUebergebenAm)
        angelegtAm = try c.lesen(CodingKeys.angelegtAm)
        kamera = try c.lesenOptional(CodingKeys.kamera)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(version, CodingKeys.version)
        try c.schreibenOptional(geloeschtAm, CodingKeys.geloeschtAm)
        try c.schreiben(kanalId, CodingKeys.kanalId)
        try c.schreibenOptional(formatId, CodingKeys.formatId)
        try c.schreiben(titel, CodingKeys.titel)
        try c.schreibenOptional(kurztitel, CodingKeys.kurztitel)
        try c.schreiben(art, CodingKeys.art)
        try c.schreibenOptional(zielLaengeMs, CodingKeys.zielLaengeMs)
        try c.schreibenOptional(drehText, CodingKeys.drehText)
        try c.schreibenOptional(stilleAuslassen, CodingKeys.stilleAuslassen)
        try c.schreibenOptional(folgeNummer, CodingKeys.folgeNummer)
        try c.schreibenOptional(originalId, CodingKeys.originalId)
        try c.schreibenOptional(termin, CodingKeys.termin)
        try c.schreiben(posts, CodingKeys.posts)
        try c.schreibenOptional(zumSchnittUebergebenAm, CodingKeys.zumSchnittUebergebenAm)
        try c.schreiben(angelegtAm, CodingKeys.angelegtAm)
        try c.schreibenOptional(kamera, CodingKeys.kamera)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
