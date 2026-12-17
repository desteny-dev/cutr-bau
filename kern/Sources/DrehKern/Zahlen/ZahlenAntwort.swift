import Foundation

// Antwort des Servers auf GET /api/v1/videos/<id>/zahlen (Format: schema/zahlen.schema.json).
// Der Server sammelt (Auftrag P15); gerechnet wird nur hier im Kern.
// Was eine Plattform nicht liefert, fehlt (nil) – nie 0 als Ersatz.

/// Ein Messpunkt eines Posts: Stand der Zähler zu einer Zeit.
public struct Messpunkt: Codable, Hashable, Sendable {
    public var zeit: Zeitpunkt
    public var aufrufe: Int?
    public var likes: Int?
    public var kommentare: Int?

    public init(zeit: Zeitpunkt, aufrufe: Int? = nil, likes: Int? = nil, kommentare: Int? = nil) {
        self.zeit = zeit
        self.aufrufe = aufrufe
        self.likes = likes
        self.kommentare = kommentare
    }
}

/// Die Zahlen eines Posts.
public struct PostZahlen: Codable, Hashable, Sendable {
    public var plattform: Plattform
    public var postZeit: Zeitpunkt
    public var link: String?
    /// Der neueste Messpunkt; fehlt, solange es noch keinen gibt.
    public var letzter: Messpunkt?
    /// Alle Messpunkte, älteste zuerst.
    public var verlauf: [Messpunkt]

    public init(
        plattform: Plattform, postZeit: Zeitpunkt, link: String? = nil,
        letzter: Messpunkt? = nil, verlauf: [Messpunkt] = []
    ) {
        self.plattform = plattform
        self.postZeit = postZeit
        self.link = link
        self.letzter = letzter
        self.verlauf = verlauf
    }

    enum CodingKeys: String, CodingKey {
        case plattform
        case postZeit = "post_zeit"
        case link
        case letzter
        case verlauf
    }
}

/// Eine Stelle der Zuschauer-Kurve.
public struct KurvenPunkt: Codable, Hashable, Sendable {
    /// Stelle im veröffentlichten Video (ms).
    public var stelleMs: Int
    /// Anteil der Zuschauer in Promille (0…3000; über 1000 = mehrfach angesehen).
    public var anteilPromille: Int

    public init(stelleMs: Int, anteilPromille: Int) {
        self.stelleMs = stelleMs
        self.anteilPromille = anteilPromille
    }

    enum CodingKeys: String, CodingKey {
        case stelleMs = "stelle_ms"
        case anteilPromille = "anteil_promille"
    }
}

/// Die Zuschauer-Kurve (nur YouTube): 100 Stellen des veröffentlichten Videos.
public struct ZuschauerKurve: Codable, Hashable, Sendable {
    /// Zeit des Abrufs bei YouTube.
    public var zeit: Zeitpunkt
    /// Länge des veröffentlichten Videos.
    public var dauerMs: Int
    public var punkte: [KurvenPunkt]

    public init(zeit: Zeitpunkt, dauerMs: Int, punkte: [KurvenPunkt]) {
        self.zeit = zeit
        self.dauerMs = dauerMs
        self.punkte = punkte
    }

    enum CodingKeys: String, CodingKey {
        case zeit
        case dauerMs = "dauer_ms"
        case punkte
    }
}

/// Die ganze Antwort für ein Video.
public struct ZahlenAntwort: Codable, Hashable, Sendable {
    public var videoId: Kennung
    /// Zeit des Abrufs am Server.
    public var stand: Zeitpunkt
    /// Ein Eintrag je Post.
    public var plattformen: [PostZahlen]
    public var kurve: ZuschauerKurve?

    public init(videoId: Kennung, stand: Zeitpunkt, plattformen: [PostZahlen], kurve: ZuschauerKurve? = nil) {
        self.videoId = videoId
        self.stand = stand
        self.plattformen = plattformen
        self.kurve = kurve
    }

    enum CodingKeys: String, CodingKey {
        case videoId = "video_id"
        case stand
        case plattformen
        case kurve
    }
}
