import Foundation

// Grenzen der Plattformen fürs Posten.
// Die Werte stehen NUR in schema/plattform_grenzen.json (eine Tabelle für Kern, Server und PC-Helfer).
// Dort steht je Zeile die Quelle mit Datum; alle Werte sind vorläufig bis zu den Proben P02/P03
// und werden dort mit einer Zeile geändert. Der Kern kennt keine eingebauten Werte: wer prüft,
// liest die Datei (`PlattformGrenzen.lesen`) und gibt die Tabelle mit.

/// Werte einer Grenze. Fehlt ein Wert, gibt es dafür keine Grenze.
public struct GrenzWerte: Codable, Hashable, Sendable {
    /// Größte Zeichenzahl des Titels (UTF-16-Einheiten).
    public var titelZeichen: Int?
    /// Größte Zeichenzahl der Beschreibung (UTF-16-Einheiten).
    public var beschreibungZeichen: Int?
    /// Größte Zahl an Hashtags in Titel und Beschreibung.
    public var hashtags: Int?
    public var dauerMinMs: Int?
    public var dauerMaxMs: Int?
    /// Größte Datei in Bytes (1 MB = 1 000 000 Bytes).
    public var dateiBytes: Int?
    /// Erlaubte Bildformate; nil = alle.
    public var bildformate: [Bildformat]?
    /// Größte Breite in Pixeln.
    public var breiteMax: Int?
    /// Bilder je Sekunde.
    public var bildrateMin: Int?
    public var bildrateMax: Int?

    public init(
        titelZeichen: Int? = nil,
        beschreibungZeichen: Int? = nil,
        hashtags: Int? = nil,
        dauerMinMs: Int? = nil,
        dauerMaxMs: Int? = nil,
        dateiBytes: Int? = nil,
        bildformate: [Bildformat]? = nil,
        breiteMax: Int? = nil,
        bildrateMin: Int? = nil,
        bildrateMax: Int? = nil
    ) {
        self.titelZeichen = titelZeichen
        self.beschreibungZeichen = beschreibungZeichen
        self.hashtags = hashtags
        self.dauerMinMs = dauerMinMs
        self.dauerMaxMs = dauerMaxMs
        self.dateiBytes = dateiBytes
        self.bildformate = bildformate
        self.breiteMax = breiteMax
        self.bildrateMin = bildrateMin
        self.bildrateMax = bildrateMax
    }

    enum CodingKeys: String, CodingKey {
        case titelZeichen = "titel_zeichen"
        case beschreibungZeichen = "beschreibung_zeichen"
        case hashtags
        case dauerMinMs = "dauer_min_ms"
        case dauerMaxMs = "dauer_max_ms"
        case dateiBytes = "datei_bytes"
        case bildformate
        case breiteMax = "breite_max"
        case bildrateMin = "bildrate_min"
        case bildrateMax = "bildrate_max"
    }
}

/// Eine Zeile der Tabelle: Plattform × Art.
public struct GrenzZeile: Codable, Hashable, Sendable {
    public var plattform: Plattform
    public var art: VideoArt
    /// Die Datei geht über das Lager am Server; dort gilt zusätzlich `lager.dateiBytes`.
    public var ueberLager: Bool
    /// Überschritten = die Plattform ist aus.
    public var sperrt: GrenzWerte
    /// Überschritten = nur ein Hinweis.
    public var warnt: GrenzWerte
    public var quellen: [String]

    public init(plattform: Plattform, art: VideoArt, ueberLager: Bool, sperrt: GrenzWerte, warnt: GrenzWerte = GrenzWerte(), quellen: [String] = []) {
        self.plattform = plattform
        self.art = art
        self.ueberLager = ueberLager
        self.sperrt = sperrt
        self.warnt = warnt
        self.quellen = quellen
    }

    enum CodingKeys: String, CodingKey {
        case plattform
        case art
        case ueberLager = "ueber_lager"
        case sperrt
        case warnt
        case quellen
    }
}

/// Eigene Obergrenze des Lagers am Server.
public struct LagerGrenze: Codable, Hashable, Sendable {
    public var dateiBytes: Int
    public var quelle: String

    public init(dateiBytes: Int, quelle: String = "") {
        self.dateiBytes = dateiBytes
        self.quelle = quelle
    }

    enum CodingKeys: String, CodingKey {
        case dateiBytes = "datei_bytes"
        case quelle
    }
}

/// Die ganze Tabelle aus `schema/plattform_grenzen.json`.
public struct PlattformGrenzen: Codable, Hashable, Sendable {
    /// Tag, an dem die Werte zuletzt geprüft wurden.
    public var stand: String
    public var lager: LagerGrenze
    public var grenzen: [GrenzZeile]

    public init(stand: String, lager: LagerGrenze, grenzen: [GrenzZeile]) {
        self.stand = stand
        self.lager = lager
        self.grenzen = grenzen
    }

    /// Liest `schema/plattform_grenzen.json`.
    public static func lesen(aus daten: Data) throws -> PlattformGrenzen {
        try Kodierung.lesen(PlattformGrenzen.self, aus: daten)
    }

    /// Die Zeile für Plattform und Art; nil, wenn es keine gibt (z. B. Art `bild`).
    public func zeile(_ plattform: Plattform, _ art: VideoArt) -> GrenzZeile? {
        grenzen.first { $0.plattform == plattform && $0.art == art }
    }

    /// Plattform × Art, für die eine Zeile fehlt (Langvideo und Short je Plattform müssen da sein).
    public var fehlendeZeilen: [(Plattform, VideoArt)] {
        var fehlend: [(Plattform, VideoArt)] = []
        for plattform in Plattform.allCases {
            for art in [VideoArt.langvideo, .short] where zeile(plattform, art) == nil {
                fehlend.append((plattform, art))
            }
        }
        return fehlend
    }
}
