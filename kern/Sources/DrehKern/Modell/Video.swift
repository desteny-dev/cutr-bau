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

    public init(plattform: Plattform, zeit: Zeitpunkt, link: String? = nil) {
        self.plattform = plattform
        self.zeit = zeit
        self.link = link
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
        geloeschtAm: Zeitpunkt? = nil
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

    enum CodingKeys: String, CodingKey {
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
    }
}
