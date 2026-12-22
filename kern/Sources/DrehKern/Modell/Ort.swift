import Foundation

/// Welche Linse für ein Video gewünscht ist (Format 3, PF1).
public enum KameraLinse: String, Codable, Hashable, Sendable, CaseIterable {
    case vorn
    case weit
    case ultraweit
    case tele
}

/// Wie hoch aufgelöst gedreht werden soll (Format 3, PF1).
public enum KameraAufloesung: String, Codable, Hashable, Sendable, CaseIterable {
    case hd
    case vierK = "4k"
}

/// Die Kamera-Vorgabe an Format (`Vorlage.kamera`) und Video (`Video.kamera`): Linse und Auflösung. Beides ist freiwillig;
/// fehlt es, gilt die Vorgabe des Geräts. Felder, die der Kern nicht kennt, bleiben erhalten.
public struct KameraAuswahl: Codable, Hashable, Sendable {
    public var linse: KameraLinse?
    public var aufloesung: KameraAufloesung?
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(linse: KameraLinse? = nil, aufloesung: KameraAufloesung? = nil) {
        self.linse = linse
        self.aufloesung = aufloesung
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case linse
        case aufloesung
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        linse = try c.lesenOptional(CodingKeys.linse)
        aufloesung = try c.lesenOptional(CodingKeys.aufloesung)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreibenOptional(linse, CodingKeys.linse)
        try c.schreibenOptional(aufloesung, CodingKeys.aufloesung)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}

/// Ein Ort, an dem gedreht wird (Format 3, PF1; Dokument `ort`, gehört zum Konto, nicht zu einem Kanal).
/// „Werkstatt Bregenz“ kann „Werkbank“ unter sich haben (`ueberId`, eine Ebene). Die Lage (`breite`, `laenge`) ist freiwillig
/// und steht nie in den Beispielen. Heißt `Ort`, nicht `MaterialOrt` (das ist die Lage einer Datei: PC oder Gerät).
public struct Ort: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb. Endgültig gelöscht wird nie.
    public var geloeschtAm: Zeitpunkt?
    public var name: String
    /// Der Ort darüber (eine Ebene, z. B. Werkbank → Werkstatt Bregenz); nil = oberster Ort.
    public var ueberId: Kennung?
    /// Breitengrad, −90 bis 90; nur zusammen mit `laenge`.
    public var breite: Double?
    /// Längengrad, −180 bis 180; nur zusammen mit `breite`.
    public var laenge: Double?
    /// Felder, die dieser Kern nicht kennt: bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        name: String,
        ueberId: Kennung? = nil,
        breite: Double? = nil,
        laenge: Double? = nil,
        geloeschtAm: Zeitpunkt? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.name = name
        self.ueberId = ueberId
        self.breite = breite
        self.laenge = laenge
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case name
        case ueberId = "ueber_id"
        case breite = "lat"
        case laenge = "lon"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        version = try c.lesen(CodingKeys.version)
        geloeschtAm = try c.lesenOptional(CodingKeys.geloeschtAm)
        name = try c.lesen(CodingKeys.name)
        ueberId = try c.lesenOptional(CodingKeys.ueberId)
        breite = try c.lesenOptional(CodingKeys.breite)
        laenge = try c.lesenOptional(CodingKeys.laenge)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(version, CodingKeys.version)
        try c.schreibenOptional(geloeschtAm, CodingKeys.geloeschtAm)
        try c.schreiben(name, CodingKeys.name)
        try c.schreibenOptional(ueberId, CodingKeys.ueberId)
        try c.schreibenOptional(breite, CodingKeys.breite)
        try c.schreibenOptional(laenge, CodingKeys.laenge)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
