import Foundation

/// Art eines Teils.
public enum TeilArt: String, Codable, Hashable, Sendable, CaseIterable {
    case sprechen
    case handlung
    case bRoll = "b_roll"
    case bildschirm
}

/// Was im Dreh zum Teil gezeigt wird: der ganze Text oder nur die Stichworte.
public enum DrehAnzeige: String, Codable, Hashable, Sendable, CaseIterable {
    case text
    case stichworte
}

/// Art einer Zugabe zu einem Teil (Detail-Zeilen im Streifen).
public enum DazuArt: String, Codable, Hashable, Sendable, CaseIterable {
    case tafel
    case bRoll = "b_roll"
    case overlay
    case sound
}

/// Zugabe zu einem Teil: Tafel, B-Roll, Overlay oder Sound. Aus dem Material eingefügt: mit `materialId`.
public struct Dazu: Codable, Hashable, Sendable {
    public var art: DazuArt
    public var text: String
    /// Eintrag im Material (siehe `MaterialEinfuegen`); fehlt bei frei geschriebenen Zugaben.
    public var materialId: Kennung?
    /// Feste Kennung der Zugabe (FK3A): bleibt gleich, wenn davor eine Zugabe eingefügt oder entfernt wird. Korrekturen
    /// (`dazu_id`) zeigen auf sie. Fehlt sie (alte Pläne, Zugaben von Claude): `Dazu.kennung(teil:stelle:)`, siehe `Dazu.festeKennung`.
    public var id: Kennung?

    public init(art: DazuArt, text: String, materialId: Kennung? = nil, id: Kennung? = nil) {
        self.art = art
        self.text = text
        self.materialId = materialId
        self.id = id
    }

    enum CodingKeys: String, CodingKey {
        case art
        case text
        case materialId = "material_id"
        case id
    }
}

/// Marker in einem Teil, optional an einer Stelle (ms ab Beginn des Teils).
public struct Marker: Codable, Hashable, Sendable {
    public var text: String
    public var stelleMs: Int?

    public init(text: String, stelleMs: Int? = nil) {
        self.text = text
        self.stelleMs = stelleMs
    }

    enum CodingKeys: String, CodingKey {
        case text
        case stelleMs = "stelle_ms"
    }
}

/// Die dritte Ebene des Plans (Auftrag D8): ein „Abschnitt“ gliedert die Sätze einer Szene. Er hat keinen eigenen Text; er beginnt
/// bei einem Satz der Szene und reicht bis zum nächsten Abschnitt (oder zum Ende der Szene). Der Name darf fehlen:
/// dann steht dort „Abschnitt 1“ (`PlanNamen`). Die dritte Ebene darf auch ganz fehlen (`Teil.abschnitte == nil`).
public struct TeilAbschnitt: Codable, Hashable, Sendable {
    public var id: Kennung
    /// Der Name, den der Nutzer eingegeben hat; nil oder leer = „Abschnitt N“.
    public var titel: String?
    /// Nummer des ersten Satzes (ab 0) im Text der Szene.
    public var abSatz: Int
    /// Gewünschte Kamera für diesen Abschnitt (DA01); nil = es gilt der Wunsch der Szene (`Teil.kameraWunsch`).
    public var kameraWunsch: KameraBuchstabe?

    public init(id: Kennung = Kennung(), titel: String? = nil, abSatz: Int, kameraWunsch: KameraBuchstabe? = nil) {
        self.id = id
        self.titel = titel
        self.abSatz = abSatz
        self.kameraWunsch = kameraWunsch
    }

    enum CodingKeys: String, CodingKey {
        case id
        case titel
        case abSatz = "ab_satz"
        case kameraWunsch = "kamera_wunsch"
    }
}

/// Ein Teil eines Abschnitts. In der Oberfläche heißt der Abschnitt des Modells „Kapitel“ und der Teil „Szene“ (Auftrag D8);
/// „Abschnitt“ ist dort die dritte Ebene (`TeilAbschnitt`). Die Namen im Code bleiben (öffentliche Namen werden nicht umbenannt).
public struct Teil: Codable, Hashable, Sendable {
    public var id: Kennung
    public var titel: String
    public var art: TeilArt
    /// Der Text in Sätzen (ein Eintrag je Satz). Leer bei Teilen ohne Sprechen.
    public var text: [String]
    public var stichworte: [String]
    public var kameraWunsch: KameraBuchstabe?
    public var dazu: [Dazu]
    public var marker: [Marker]
    public var imDrehZeigen: DrehAnzeige
    /// Feste Dauer bei Teilen ohne Sprechen.
    public var festeDauerMs: Int?
    /// Die dritte Ebene (Auftrag D8); nil = die Szene hat keine Abschnitte.
    public var abschnitte: [TeilAbschnitt]?

    public init(
        id: Kennung = Kennung(),
        titel: String,
        art: TeilArt,
        text: [String] = [],
        stichworte: [String] = [],
        kameraWunsch: KameraBuchstabe? = nil,
        dazu: [Dazu] = [],
        marker: [Marker] = [],
        imDrehZeigen: DrehAnzeige = .text,
        festeDauerMs: Int? = nil,
        abschnitte: [TeilAbschnitt]? = nil
    ) {
        self.id = id
        self.titel = titel
        self.art = art
        self.text = text
        self.stichworte = stichworte
        self.kameraWunsch = kameraWunsch
        self.dazu = dazu
        self.marker = marker
        self.imDrehZeigen = imDrehZeigen
        self.festeDauerMs = festeDauerMs
        self.abschnitte = abschnitte
    }

    enum CodingKeys: String, CodingKey {
        case id
        case titel
        case art
        case text
        case stichworte
        case kameraWunsch = "kamera_wunsch"
        case dazu
        case marker
        case imDrehZeigen = "im_dreh_zeigen"
        case festeDauerMs = "feste_dauer_ms"
        case abschnitte
    }
}

/// Ein Abschnitt des Plans.
public struct Abschnitt: Codable, Hashable, Sendable {
    public var id: Kennung
    public var titel: String
    /// Ton 1–5 der Abschnitt-Farbe (welche Farbe, legt `design/` fest).
    public var farbe: Int
    public var zielDauerMs: Int
    public var teile: [Teil]

    public init(id: Kennung = Kennung(), titel: String, farbe: Int, zielDauerMs: Int, teile: [Teil] = []) {
        self.id = id
        self.titel = titel
        self.farbe = farbe
        self.zielDauerMs = zielDauerMs
        self.teile = teile
    }

    enum CodingKeys: String, CodingKey {
        case id
        case titel
        case farbe
        case zielDauerMs = "ziel_dauer_ms"
        case teile
    }
}

/// Der Plan eines Videos (ein Dokument je Video, mit Version).
public struct Plan: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb. Endgültig gelöscht wird nie.
    public var geloeschtAm: Zeitpunkt?
    public var videoId: Kennung
    public var abschnitte: [Abschnitt]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        videoId: Kennung,
        abschnitte: [Abschnitt] = [],
        geloeschtAm: Zeitpunkt? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.videoId = videoId
        self.abschnitte = abschnitte
    }

    /// Alle Teile in Reihenfolge.
    public var alleTeile: [Teil] {
        abschnitte.flatMap(\.teile)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case videoId = "video_id"
        case abschnitte
    }
}
