import Foundation

// Daten fürs Posten (Auftrag P04): Post-Blatt, Datei, Post-Lauf.
// Format: schema/postblatt.schema.json, schema/datei.schema.json, schema/postlauf.schema.json.

/// Sichtbarkeit eines YouTube-Posts.
public enum Sichtbarkeit: String, Codable, Hashable, Sendable, CaseIterable {
    case oeffentlich
    case nichtGelistet = "nicht_gelistet"
    case privat
}

/// Einstellungen eines Posts je Plattform: Voreinstellungen der Verbindung und „Anpassen“ im Post-Blatt.
/// Jede Plattform nutzt nur ihre Felder.
public struct PostEinstellungen: Codable, Hashable, Sendable {
    /// Nur YouTube.
    public var sichtbarkeit: Sichtbarkeit?
    /// Nur YouTube: Kennung der Playlist bei YouTube.
    public var playlist: String?
    /// Nur YouTube: Kategorie-Nummer bei YouTube.
    public var kategorie: String?
    /// Nur YouTube. Fehlt = aus.
    public var bezahlteWerbung: Bool?
    /// Nur Instagram. Fehlt = an.
    public var auchImFeed: Bool?
    /// Nur Pinterest (Pflicht beim Posten): Kennung der Pinnwand.
    public var pinnwand: String?
    /// Nur Pinterest: Ziel-Link des Pins.
    public var link: String?

    public init(
        sichtbarkeit: Sichtbarkeit? = nil,
        playlist: String? = nil,
        kategorie: String? = nil,
        bezahlteWerbung: Bool? = nil,
        auchImFeed: Bool? = nil,
        pinnwand: String? = nil,
        link: String? = nil
    ) {
        self.sichtbarkeit = sichtbarkeit
        self.playlist = playlist
        self.kategorie = kategorie
        self.bezahlteWerbung = bezahlteWerbung
        self.auchImFeed = auchImFeed
        self.pinnwand = pinnwand
        self.link = link
    }

    enum CodingKeys: String, CodingKey {
        case sichtbarkeit
        case playlist
        case kategorie
        case bezahlteWerbung = "bezahlte_werbung"
        case auchImFeed = "auch_im_feed"
        case pinnwand
        case link
    }
}

/// „Anpassen“ je Plattform: eigener Text (geht vor) und Einstellungen.
public struct PostAnpassen: Codable, Hashable, Sendable {
    /// Nur YouTube und Pinterest.
    public var titel: String?
    public var beschreibung: String?
    public var einstellungen: PostEinstellungen?

    public init(titel: String? = nil, beschreibung: String? = nil, einstellungen: PostEinstellungen? = nil) {
        self.titel = titel
        self.beschreibung = beschreibung
        self.einstellungen = einstellungen
    }
}

/// Eine Zeile im Post-Blatt: eine Plattform mit Schalter.
public struct PostPlattform: Codable, Hashable, Sendable {
    public var plattform: Plattform
    public var an: Bool
    /// Abweichender Zeitpunkt nur für diese Plattform.
    public var zeitpunkt: Zeitpunkt?
    public var anpassen: PostAnpassen?

    public init(plattform: Plattform, an: Bool, zeitpunkt: Zeitpunkt? = nil, anpassen: PostAnpassen? = nil) {
        self.plattform = plattform
        self.an = an
        self.zeitpunkt = zeitpunkt
        self.anpassen = anpassen
    }
}

/// Vorschaubild: eines der bis zu 5 Bilder der Datei oder das Begleit-Bild aus dem Fertig-Ordner.
public struct Vorschaubild: Codable, Hashable, Sendable {
    public enum Art: String, Codable, Hashable, Sendable, CaseIterable {
        case bild
        case begleitbild
    }

    public var art: Art
    /// Nur bei `bild`: 1 bis 5.
    public var nummer: Int?

    public init(art: Art, nummer: Int? = nil) {
        self.art = art
        self.nummer = nummer
    }
}

/// Vorschlag von Claude für Titel und Beschreibung.
public struct PostVorschlag: Codable, Hashable, Sendable {
    public var titel: String?
    public var beschreibung: String?
    public var claudeAuftragId: Kennung?
    public var vorgeschlagenAm: Zeitpunkt

    public init(titel: String? = nil, beschreibung: String? = nil, claudeAuftragId: Kennung? = nil, vorgeschlagenAm: Zeitpunkt) {
        self.titel = titel
        self.beschreibung = beschreibung
        self.claudeAuftragId = claudeAuftragId
        self.vorgeschlagenAm = vorgeschlagenAm
    }

    enum CodingKeys: String, CodingKey {
        case titel
        case beschreibung
        case claudeAuftragId = "claude_auftrag_id"
        case vorgeschlagenAm = "vorgeschlagen_am"
    }
}

/// Das Post-Blatt: alle Angaben zu einem Video fürs Posten.
public struct PostBlatt: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    public var geloeschtAm: Zeitpunkt?
    public var videoId: Kennung
    /// Die gewählte Datei; nil = noch keine (ohne Datei keine Freigabe).
    public var dateiId: Kennung?
    /// Ein Titel für alle Plattformen (Start: Titel des Videos).
    public var titel: String
    /// Eine Beschreibung mit Hashtags für alle Plattformen; darf leer sein.
    public var beschreibung: String
    public var vorschaubild: Vorschaubild?
    /// Zeitpunkt für alle Plattformen; nil = „Jetzt“.
    public var zeitpunkt: Zeitpunkt?
    public var plattformen: [PostPlattform]
    public var vorschlag: PostVorschlag?
    /// Gesetzt mit „Posten“ bzw. „Planen“. Danach ist das Blatt fest (siehe `PostFreigabe`).
    public var freigegebenAm: Zeitpunkt?

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        videoId: Kennung,
        dateiId: Kennung? = nil,
        titel: String,
        beschreibung: String = "",
        vorschaubild: Vorschaubild? = nil,
        zeitpunkt: Zeitpunkt? = nil,
        plattformen: [PostPlattform] = [],
        vorschlag: PostVorschlag? = nil,
        freigegebenAm: Zeitpunkt? = nil,
        geloeschtAm: Zeitpunkt? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.videoId = videoId
        self.dateiId = dateiId
        self.titel = titel
        self.beschreibung = beschreibung
        self.vorschaubild = vorschaubild
        self.zeitpunkt = zeitpunkt
        self.plattformen = plattformen
        self.vorschlag = vorschlag
        self.freigegebenAm = freigegebenAm
    }

    /// Die Zeile einer Plattform, falls es sie gibt.
    public func zeile(_ plattform: Plattform) -> PostPlattform? {
        plattformen.first { $0.plattform == plattform }
    }

    /// Die eingeschalteten Plattformen.
    public var eingeschaltet: [Plattform] {
        plattformen.filter(\.an).map(\.plattform)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case videoId = "video_id"
        case dateiId = "datei_id"
        case titel
        case beschreibung
        case vorschaubild
        case zeitpunkt
        case plattformen
        case vorschlag
        case freigegebenAm = "freigegeben_am"
    }
}

/// Ein Vorschaubild aus dem Video (liegt im Lager).
public struct DateiVorschaubild: Codable, Hashable, Sendable {
    public var nummer: Int
    public var stelleMs: Int

    public init(nummer: Int, stelleMs: Int) {
        self.nummer = nummer
        self.stelleMs = stelleMs
    }

    enum CodingKeys: String, CodingKey {
        case nummer
        case stelleMs = "stelle_ms"
    }
}

/// Ein fertig gerenderter Film im Fertig-Ordner am PC, wie der PC-Helfer ihn gemessen hat.
public struct Datei: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var kanalId: Kennung?
    /// Datei-Name mit Endung, z. B. `D12_S1.mp4`.
    public var name: String
    public var groesseBytes: Int
    public var dauerMs: Int
    /// Breite und Höhe in Pixeln, wie das Bild gezeigt wird (Drehung schon angewendet).
    public var breite: Int
    public var hoehe: Int
    /// Bilder je Sekunde, ganzzahlig gerundet.
    public var bildrate: Int
    public var codec: String
    /// SHA-256 der Datei, klein geschrieben.
    public var pruefsumme: String
    /// Änderungs-Zeit der Datei am PC (danach „neueste zuerst“).
    public var geaendertAm: Zeitpunkt
    public var gesehenAm: Zeitpunkt
    public var vorschaubilder: [DateiVorschaubild]?
    /// Ein Bild mit gleichem Namen lag daneben. nil = nein.
    public var begleitbild: Bool?

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        kanalId: Kennung? = nil,
        name: String,
        groesseBytes: Int,
        dauerMs: Int,
        breite: Int,
        hoehe: Int,
        bildrate: Int,
        codec: String = "h264",
        pruefsumme: String = String(repeating: "0", count: 64),
        geaendertAm: Zeitpunkt,
        gesehenAm: Zeitpunkt? = nil,
        vorschaubilder: [DateiVorschaubild]? = nil,
        begleitbild: Bool? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.kanalId = kanalId
        self.name = name
        self.groesseBytes = groesseBytes
        self.dauerMs = dauerMs
        self.breite = breite
        self.hoehe = hoehe
        self.bildrate = bildrate
        self.codec = codec
        self.pruefsumme = pruefsumme
        self.geaendertAm = geaendertAm
        self.gesehenAm = gesehenAm ?? geaendertAm
        self.vorschaubilder = vorschaubilder
        self.begleitbild = begleitbild
    }

    /// Bildformat aus Breite und Höhe: breiter = quer, höher = hoch, gleich = quadratisch.
    public var bildformat: Bildformat {
        if breite > hoehe { return .quer }
        if hoehe > breite { return .hoch }
        return .quadratisch
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case kanalId = "kanal_id"
        case name
        case groesseBytes = "groesse_bytes"
        case dauerMs = "dauer_ms"
        case breite
        case hoehe
        case bildrate
        case codec
        case pruefsumme
        case geaendertAm = "geaendert_am"
        case gesehenAm = "gesehen_am"
        case vorschaubilder
        case begleitbild
    }
}

/// Zustand eines Post-Laufs.
/// Weg: freigegeben → wartet_auf_pc → laedt → bereit → wird_veroeffentlicht → online;
/// Seitenäste: in_tiktok_fertigstellen, fehler, abgesagt.
public enum PostZustand: String, Codable, Hashable, Sendable, CaseIterable {
    case freigegeben
    case wartetAufPC = "wartet_auf_pc"
    case laedt
    case bereit
    case wirdVeroeffentlicht = "wird_veroeffentlicht"
    case online
    case inTiktokFertigstellen = "in_tiktok_fertigstellen"
    case fehler
    case abgesagt

    /// Abgeschlossen: online oder abgesagt. Alles andere ist ein noch nicht veröffentlichter Post.
    public var istAbgeschlossen: Bool {
        self == .online || self == .abgesagt
    }

    /// Aktiv: der Post ist auf dem Weg (geplant, wartet, lädt, bereit, wird veröffentlicht).
    /// Gleiche Tabelle wie `aktiv` in schema/post_regeln.json (der Server: `AKTIV` in posten/zustand.ts).
    public var istAktiv: Bool {
        switch self {
        case .freigegeben, .wartetAufPC, .laedt, .bereit, .wirdVeroeffentlicht: return true
        case .online, .inTiktokFertigstellen, .fehler, .abgesagt: return false
        }
    }

    /// Das Video ist mit diesem Zustand auf der Plattform „schon da“ (online, läuft oder ist geplant).
    /// Ein Fehler zählt nur mit neuem Versuch oder als „neu verbinden“, siehe `PostLauf.haeltVideoDa`.
    /// Gleiche Tabelle wie `da` in schema/post_regeln.json (der Server: `DA` in posten/zustand.ts).
    public var zaehltAlsDa: Bool {
        switch self {
        case .freigegeben, .wartetAufPC, .laedt, .bereit, .wirdVeroeffentlicht, .online, .inTiktokFertigstellen: return true
        case .fehler, .abgesagt: return false
        }
    }
}

/// Art eines Fehlers, je mit einem Satz und einem Ausweg.
public enum PostFehlerArt: String, Codable, Hashable, Sendable, CaseIterable {
    /// Anmeldung abgelaufen.
    case neuVerbinden = "neu_verbinden"
    /// Die Datei passt nicht (Grenze und Ist-Wert im Satz).
    case dateiPasstNicht = "datei_passt_nicht"
    /// Die Plattform lehnt ab (ihr Grund im Wortlaut).
    case abgelehnt
    /// Server versucht es erneut.
    case voruebergehend
}

public struct PostFehler: Codable, Hashable, Sendable {
    public var art: PostFehlerArt
    public var satz: String

    public init(art: PostFehlerArt, satz: String) {
        self.art = art
        self.satz = satz
    }
}

/// Ein Post auf dem Weg: je Video und Plattform. Schreibt nur der Server.
public struct PostLauf: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var videoId: Kennung
    public var postblattId: Kennung?
    /// Version des freigegebenen Post-Blatts, zu dem dieser Lauf gehört (schreibt der Server beim Anlegen).
    /// Ob das Blatt fest ist, hängt nur an dieser Version, nie an Zeiten (Prüfung FP2 M11). nil = zu keiner Freigabe.
    public var postblattVersion: Int?
    public var dateiId: Kennung?
    public var plattform: Plattform
    public var zustand: PostZustand
    /// Nur bei `laedt`: 0–100.
    public var fortschrittProzent: Int?
    /// Geplanter Zeitpunkt; nil = „Jetzt“.
    public var geplantFuer: Zeitpunkt?
    public var plattformKennung: String?
    public var link: String?
    public var onlineAm: Zeitpunkt?
    public var fehler: PostFehler?
    /// Ein Satz des Servers neben dem Zustand, z. B. „wartet auf PC“ plus Grund (VS3). Steht nie zusammen mit `fehler`;
    /// im Zustand `fehler` zeigt die Oberfläche den Satz des Fehlers. nil = keiner.
    public var hinweis: String?
    public var versuche: Int?
    public var naechsterVersuchAm: Zeitpunkt?
    public var geaendertAm: Zeitpunkt

    /// Hält dieser Lauf das Video auf seiner Plattform „da“? Ja bei online, laufend oder geplant,
    /// und bei einem Fehler, der noch einen neuen Versuch hat oder „neu verbinden“ heißt.
    /// Die einzige Stelle dieser Regel im Kern; der Server hat sie als `daSql` (posten/zustand.ts), beide lesen schema/post_regeln.json.
    public var haeltVideoDa: Bool {
        if zustand == .fehler { return naechsterVersuchAm != nil || fehler?.art == .neuVerbinden }
        return zustand.zaehltAlsDa
    }

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        videoId: Kennung,
        postblattId: Kennung? = nil,
        postblattVersion: Int? = nil,
        dateiId: Kennung? = nil,
        plattform: Plattform,
        zustand: PostZustand,
        fortschrittProzent: Int? = nil,
        geplantFuer: Zeitpunkt? = nil,
        plattformKennung: String? = nil,
        link: String? = nil,
        onlineAm: Zeitpunkt? = nil,
        fehler: PostFehler? = nil,
        hinweis: String? = nil,
        versuche: Int? = nil,
        naechsterVersuchAm: Zeitpunkt? = nil,
        geaendertAm: Zeitpunkt
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.videoId = videoId
        self.postblattId = postblattId
        self.postblattVersion = postblattVersion
        self.dateiId = dateiId
        self.plattform = plattform
        self.zustand = zustand
        self.fortschrittProzent = fortschrittProzent
        self.geplantFuer = geplantFuer
        self.plattformKennung = plattformKennung
        self.link = link
        self.onlineAm = onlineAm
        self.fehler = fehler
        self.hinweis = hinweis
        self.versuche = versuche
        self.naechsterVersuchAm = naechsterVersuchAm
        self.geaendertAm = geaendertAm
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case videoId = "video_id"
        case postblattId = "postblatt_id"
        case postblattVersion = "postblatt_version"
        case dateiId = "datei_id"
        case plattform
        case zustand
        case fortschrittProzent = "fortschritt_prozent"
        case geplantFuer = "geplant_fuer"
        case plattformKennung = "plattform_kennung"
        case link
        case onlineAm = "online_am"
        case fehler
        case hinweis
        case versuche
        case naechsterVersuchAm = "naechster_versuch_am"
        case geaendertAm = "geaendert_am"
    }
}
