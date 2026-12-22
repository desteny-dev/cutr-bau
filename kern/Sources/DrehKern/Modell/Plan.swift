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
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(art: DazuArt, text: String, materialId: Kennung? = nil, id: Kennung? = nil) {
        self.art = art
        self.text = text
        self.materialId = materialId
        self.id = id
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case art
        case text
        case materialId = "material_id"
        case id
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        art = try c.lesen(CodingKeys.art)
        text = try c.lesen(CodingKeys.text)
        materialId = try c.lesenOptional(CodingKeys.materialId)
        id = try c.lesenOptional(CodingKeys.id)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(art, CodingKeys.art)
        try c.schreiben(text, CodingKeys.text)
        try c.schreibenOptional(materialId, CodingKeys.materialId)
        try c.schreibenOptional(id, CodingKeys.id)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}

/// Marker in einem Teil, optional an einer Stelle (ms ab Beginn des Teils).
public struct Marker: Codable, Hashable, Sendable {
    public var text: String
    public var stelleMs: Int?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(text: String, stelleMs: Int? = nil) {
        self.text = text
        self.stelleMs = stelleMs
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case text
        case stelleMs = "stelle_ms"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        text = try c.lesen(CodingKeys.text)
        stelleMs = try c.lesenOptional(CodingKeys.stelleMs)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(text, CodingKeys.text)
        try c.schreibenOptional(stelleMs, CodingKeys.stelleMs)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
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
    /// Format 3 (PF1): der Ort dieses Abschnitts; nil = er erbt (`PlanErbe.ort`).
    public var ortId: Kennung?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(id: Kennung = Kennung(), titel: String? = nil, abSatz: Int, kameraWunsch: KameraBuchstabe? = nil,
                ortId: Kennung? = nil) {
        self.id = id
        self.titel = titel
        self.abSatz = abSatz
        self.kameraWunsch = kameraWunsch
        self.ortId = ortId
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case titel
        case abSatz = "ab_satz"
        case kameraWunsch = "kamera_wunsch"
        case ortId = "ort_id"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        titel = try c.lesenOptional(CodingKeys.titel)
        abSatz = try c.lesen(CodingKeys.abSatz)
        kameraWunsch = try c.lesenOptional(CodingKeys.kameraWunsch)
        ortId = try c.lesenOptional(CodingKeys.ortId)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreibenOptional(titel, CodingKeys.titel)
        try c.schreiben(abSatz, CodingKeys.abSatz)
        try c.schreibenOptional(kameraWunsch, CodingKeys.kameraWunsch)
        try c.schreibenOptional(ortId, CodingKeys.ortId)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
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
    /// Format 3 (PF1): der Ort dieser Szene; nil = sie erbt vom Kapitel (`PlanErbe.ort`).
    public var ortId: Kennung?
    /// Format 3 (PF1): wie in dieser Szene gesprochen wird; nil = sie erbt vom Kapitel.
    public var sprechArt: DrehTextModus?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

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
        abschnitte: [TeilAbschnitt]? = nil,
        ortId: Kennung? = nil,
        sprechArt: DrehTextModus? = nil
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
        self.ortId = ortId
        self.sprechArt = sprechArt
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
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
        case ortId = "ort_id"
        case sprechArt = "sprech_art"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        titel = try c.lesen(CodingKeys.titel)
        art = try c.lesen(CodingKeys.art)
        text = try c.lesen(CodingKeys.text)
        stichworte = try c.lesen(CodingKeys.stichworte)
        kameraWunsch = try c.lesenOptional(CodingKeys.kameraWunsch)
        dazu = try c.lesen(CodingKeys.dazu)
        marker = try c.lesen(CodingKeys.marker)
        imDrehZeigen = try c.lesen(CodingKeys.imDrehZeigen)
        festeDauerMs = try c.lesenOptional(CodingKeys.festeDauerMs)
        abschnitte = try c.lesenOptional(CodingKeys.abschnitte)
        ortId = try c.lesenOptional(CodingKeys.ortId)
        sprechArt = try c.lesenOptional(CodingKeys.sprechArt)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(titel, CodingKeys.titel)
        try c.schreiben(art, CodingKeys.art)
        try c.schreiben(text, CodingKeys.text)
        try c.schreiben(stichworte, CodingKeys.stichworte)
        try c.schreibenOptional(kameraWunsch, CodingKeys.kameraWunsch)
        try c.schreiben(dazu, CodingKeys.dazu)
        try c.schreiben(marker, CodingKeys.marker)
        try c.schreiben(imDrehZeigen, CodingKeys.imDrehZeigen)
        try c.schreibenOptional(festeDauerMs, CodingKeys.festeDauerMs)
        try c.schreibenOptional(abschnitte, CodingKeys.abschnitte)
        try c.schreibenOptional(ortId, CodingKeys.ortId)
        try c.schreibenOptional(sprechArt, CodingKeys.sprechArt)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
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
    /// Format 3 (PF1): der Ort dieses Kapitels; er gilt für alle Szenen darunter, bis eine Szene einen eigenen nennt
    /// (`PlanErbe.ort`). nil = das Kapitel erbt vom Video.
    public var ortId: Kennung?
    /// Format 3 (PF1): gewünschte Kamera für das ganze Kapitel; nil = das Kapitel erbt vom Video.
    public var kameraWunsch: KameraBuchstabe?
    /// Format 3 (PF1): wie in diesem Kapitel gesprochen wird; nil = es erbt vom Video bzw. vom Konto.
    public var sprechArt: DrehTextModus?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(id: Kennung = Kennung(), titel: String, farbe: Int, zielDauerMs: Int, teile: [Teil] = [],
                ortId: Kennung? = nil, kameraWunsch: KameraBuchstabe? = nil, sprechArt: DrehTextModus? = nil) {
        self.id = id
        self.titel = titel
        self.farbe = farbe
        self.zielDauerMs = zielDauerMs
        self.teile = teile
        self.ortId = ortId
        self.kameraWunsch = kameraWunsch
        self.sprechArt = sprechArt
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case titel
        case farbe
        case zielDauerMs = "ziel_dauer_ms"
        case teile
        case ortId = "ort_id"
        case kameraWunsch = "kamera_wunsch"
        case sprechArt = "sprech_art"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        titel = try c.lesen(CodingKeys.titel)
        farbe = try c.lesen(CodingKeys.farbe)
        zielDauerMs = try c.lesen(CodingKeys.zielDauerMs)
        teile = try c.lesen(CodingKeys.teile)
        ortId = try c.lesenOptional(CodingKeys.ortId)
        kameraWunsch = try c.lesenOptional(CodingKeys.kameraWunsch)
        sprechArt = try c.lesenOptional(CodingKeys.sprechArt)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(titel, CodingKeys.titel)
        try c.schreiben(farbe, CodingKeys.farbe)
        try c.schreiben(zielDauerMs, CodingKeys.zielDauerMs)
        try c.schreiben(teile, CodingKeys.teile)
        try c.schreibenOptional(ortId, CodingKeys.ortId)
        try c.schreibenOptional(kameraWunsch, CodingKeys.kameraWunsch)
        try c.schreibenOptional(sprechArt, CodingKeys.sprechArt)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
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
    /// Format 3 (PF1): der Ort des ganzen Videos; er gilt überall, bis ein Kapitel, eine Szene oder ein Abschnitt einen
    /// eigenen nennt (`PlanErbe.ort`). nil = ohne Ort.
    public var ortId: Kennung?
    /// Format 3 (PF1): gewünschte Kamera für das ganze Video; nil = ohne Wunsch.
    public var kameraWunsch: KameraBuchstabe?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        videoId: Kennung,
        abschnitte: [Abschnitt] = [],
        geloeschtAm: Zeitpunkt? = nil,
        ortId: Kennung? = nil,
        kameraWunsch: KameraBuchstabe? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.videoId = videoId
        self.abschnitte = abschnitte
        self.ortId = ortId
        self.kameraWunsch = kameraWunsch
    }

    /// Alle Teile in Reihenfolge.
    public var alleTeile: [Teil] {
        abschnitte.flatMap(\.teile)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case videoId = "video_id"
        case abschnitte
        case ortId = "ort_id"
        case kameraWunsch = "kamera_wunsch"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        version = try c.lesen(CodingKeys.version)
        geloeschtAm = try c.lesenOptional(CodingKeys.geloeschtAm)
        videoId = try c.lesen(CodingKeys.videoId)
        abschnitte = try c.lesen(CodingKeys.abschnitte)
        ortId = try c.lesenOptional(CodingKeys.ortId)
        kameraWunsch = try c.lesenOptional(CodingKeys.kameraWunsch)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(version, CodingKeys.version)
        try c.schreibenOptional(geloeschtAm, CodingKeys.geloeschtAm)
        try c.schreiben(videoId, CodingKeys.videoId)
        try c.schreiben(abschnitte, CodingKeys.abschnitte)
        try c.schreibenOptional(ortId, CodingKeys.ortId)
        try c.schreibenOptional(kameraWunsch, CodingKeys.kameraWunsch)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
