import Foundation

/// Wohin ein Clip gehört: zu einem Video oder ins Material.
public enum ClipZiel: String, Codable, Hashable, Sendable, CaseIterable {
    case video
    case material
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

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        drehId: Kennung,
        geraetId: Kennung,
        dateiname: String,
        start: Zeitpunkt,
        dauerMs: Int,
        bildrate: Int = 25,
        ziel: ClipZiel = .video,
        startDrehMs: Int? = nil,
        uhrGenauigkeitMs: Int? = nil,
        vorschauDateiname: String? = nil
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
    }

    enum CodingKeys: String, CodingKey {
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
    }
}

extension Clip {
    /// Auftrag E03: der Eintrag zu einer fertigen Aufnahme (`Kamera.stoppen`): Name der Datei, Uhrzeit des ersten Bildes, Dauer,
    /// Bildrate. `startDrehMs` bleibt leer: Es kommt aus der Dreh-Zeit (`DrehZeit`, `RegieAblauf.eigenerClip`), nie von hier.
    public init(id: Kennung = Kennung(), drehId: Kennung, geraetId: Kennung, aufnahme: KameraClip, ziel: ClipZiel = .video) {
        self.init(id: id, drehId: drehId, geraetId: geraetId, dateiname: aufnahme.datei.lastPathComponent,
                  start: aufnahme.start, dauerMs: aufnahme.dauerMs, bildrate: aufnahme.bildrate, ziel: ziel)
    }
}
