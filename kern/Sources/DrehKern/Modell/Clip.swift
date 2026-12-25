import Foundation

/// Wohin ein Clip gehört: zu einem Video oder ins Material.
public enum ClipZiel: String, Codable, Hashable, Sendable, CaseIterable {
    case video
    case material
}

/// Wie ein Clip an seine Stelle in der Dreh-Zeit kam (Format 3, PF1): über die Ton-Marke (Piep am Anfang), über den Vergleich
/// des Tons der Kamera mit dem des iPhones oder von Hand verschoben.
public enum ClipAbgleich: String, Codable, Hashable, Sendable, CaseIterable {
    case tonMarke = "ton_marke"
    case tonVergleich = "ton_vergleich"
    case hand
}

/// Eine Aufnahme-Datei eines Geräts in einem Dreh.
public struct Clip: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var drehId: Kennung
    public var geraetId: Kennung
    /// Fester Name, z. B. `D13_L02_D_001.mov` (Video-Kürzel, Dreh-Nummer, Gerät, Nummer).
    public var dateiname: String
    public var start: Zeitpunkt
    public var dauerMs: Int
    /// Bilder je Sekunde (ganze Zahl, z. B. 25).
    public var bildrate: Int
    public var ziel: ClipZiel
    /// Zeit des ersten Bildes in Dreh-Zeit (ms ab Ende des Countdowns auf der Uhr der Regie, `RegieAblauf.regieNullMs`;
    /// darf negativ sein).
    /// Wird aus dem Uhren-Abgleich berechnet (`DrehUhren.clipEintragen`), nie von Hand gesetzt.
    public var startDrehMs: Int?
    /// Wie genau `startDrehMs` bekannt ist, in ms (Regie: 0). Fehlt = nicht gemessen.
    public var uhrGenauigkeitMs: Int?
    /// Name der kleinen Vorschau-Kopie neben dem Original (optional).
    public var vorschauDateiname: String?
    /// Format 3 (PF1): der Ort der Aufnahme (beim Dreh der wirksame Ort des Bereichs); nil = ohne Ort.
    public var ortId: Kennung?
    /// Format 3 (PF1): wie der Clip abgeglichen wurde; nil = wie bisher (Ton-Marke bzw. nicht gemessen).
    public var abgleich: ClipAbgleich?
    /// Format 3 (PF1): um wie viele ms der Abgleich den Clip gegen seine Uhr-Zeit verschoben hat (darf negativ sein); nil = nicht verschoben.
    public var versatzMs: Int?
    /// Auftrag AF: zu welcher Aufnahme des Drehs diese Datei gehört: die Kennung des Ereignisses `aufnahme_start`, das beim Start der
    /// Kamera geschrieben wurde. Das ist die feste Zuordnung (`DrehZeit`); nil = Eintrag aus einem älteren Build oder Clip einer
    /// anderen Kamera (dann gilt wie bisher die Nummer im Dateinamen).
    public var aufnahmeId: Kennung?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        drehId: Kennung,
        geraetId: Kennung,
        dateiname: String,
        start: Zeitpunkt,
        dauerMs: Int,
        bildrate: Int = KameraFormat.zielBildrate,
        ziel: ClipZiel = .video,
        startDrehMs: Int? = nil,
        uhrGenauigkeitMs: Int? = nil,
        vorschauDateiname: String? = nil,
        ortId: Kennung? = nil,
        abgleich: ClipAbgleich? = nil,
        versatzMs: Int? = nil,
        aufnahmeId: Kennung? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.drehId = drehId
        self.geraetId = geraetId
        self.dateiname = dateiname
        self.start = start
        self.dauerMs = dauerMs
        self.bildrate = bildrate
        self.ziel = ziel
        self.startDrehMs = startDrehMs
        self.uhrGenauigkeitMs = uhrGenauigkeitMs
        self.vorschauDateiname = vorschauDateiname
        self.ortId = ortId
        self.abgleich = abgleich
        self.versatzMs = versatzMs
        self.aufnahmeId = aufnahmeId
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case drehId = "dreh_id"
        case geraetId = "geraet_id"
        case dateiname
        case start
        case dauerMs = "dauer_ms"
        case bildrate
        case ziel
        case startDrehMs = "start_dreh_ms"
        case uhrGenauigkeitMs = "uhr_genauigkeit_ms"
        case vorschauDateiname = "vorschau_dateiname"
        case ortId = "ort_id"
        case abgleich
        case versatzMs = "versatz_ms"
        case aufnahmeId = "aufnahme_id"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        drehId = try c.lesen(CodingKeys.drehId)
        geraetId = try c.lesen(CodingKeys.geraetId)
        dateiname = try c.lesen(CodingKeys.dateiname)
        start = try c.lesen(CodingKeys.start)
        dauerMs = try c.lesen(CodingKeys.dauerMs)
        bildrate = try c.lesen(CodingKeys.bildrate)
        ziel = try c.lesen(CodingKeys.ziel)
        startDrehMs = try c.lesenOptional(CodingKeys.startDrehMs)
        uhrGenauigkeitMs = try c.lesenOptional(CodingKeys.uhrGenauigkeitMs)
        vorschauDateiname = try c.lesenOptional(CodingKeys.vorschauDateiname)
        ortId = try c.lesenOptional(CodingKeys.ortId)
        abgleich = try c.lesenOptional(CodingKeys.abgleich)
        versatzMs = try c.lesenOptional(CodingKeys.versatzMs)
        aufnahmeId = try c.lesenOptional(CodingKeys.aufnahmeId)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(drehId, CodingKeys.drehId)
        try c.schreiben(geraetId, CodingKeys.geraetId)
        try c.schreiben(dateiname, CodingKeys.dateiname)
        try c.schreiben(start, CodingKeys.start)
        try c.schreiben(dauerMs, CodingKeys.dauerMs)
        try c.schreiben(bildrate, CodingKeys.bildrate)
        try c.schreiben(ziel, CodingKeys.ziel)
        try c.schreibenOptional(startDrehMs, CodingKeys.startDrehMs)
        try c.schreibenOptional(uhrGenauigkeitMs, CodingKeys.uhrGenauigkeitMs)
        try c.schreibenOptional(vorschauDateiname, CodingKeys.vorschauDateiname)
        try c.schreibenOptional(ortId, CodingKeys.ortId)
        try c.schreibenOptional(abgleich, CodingKeys.abgleich)
        try c.schreibenOptional(versatzMs, CodingKeys.versatzMs)
        try c.schreibenOptional(aufnahmeId, CodingKeys.aufnahmeId)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}

extension Clip {
    /// Auftrag E03: der Eintrag zu einer fertigen Aufnahme (`Kamera.stoppen`): Name der Datei, Uhrzeit des ersten Bildes, Dauer,
    /// Bildrate. `startDrehMs` bleibt leer: Es kommt von der Uhr des Drehs (`DrehSteuerung.clipZeitSenke`, `RegieAblauf.eigenerClip`)
    /// oder beim Lesen aus den Ereignissen (`DrehZeit`), nie von hier. `aufnahmeId`: die Aufnahme, zu der die Datei gehört.
    public init(id: Kennung = Kennung(), drehId: Kennung, geraetId: Kennung, aufnahme: KameraClip, ziel: ClipZiel = .video,
                aufnahmeId: Kennung? = nil) {
        self.init(id: id, drehId: drehId, geraetId: geraetId, dateiname: aufnahme.datei.lastPathComponent,
                  start: aufnahme.start, dauerMs: aufnahme.dauerMs, bildrate: aufnahme.bildrate, ziel: ziel,
                  aufnahmeId: aufnahmeId)
    }
}
