import Foundation

/// Farbe eines Formats (Format-Palette; getrennt von den Folge-Farben).
public enum FormatFarbe: String, Codable, Hashable, Sendable, CaseIterable {
    case violett
    case pink
    case blau
    case tuerkis
    case gruen
    case sand
    case grau
}

/// Vorlage eines Formats: Bildformat und Ziel-Länge neuer Videos.
public struct Vorlage: Codable, Hashable, Sendable {
    public var bildformat: Bildformat
    public var zielLaengeMs: Int
    /// Format 3 (PF1): Linse und Auflösung, mit denen Videos dieses Formats gedreht werden; nil = Vorgabe des Geräts.
    public var kamera: KameraAuswahl?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(bildformat: Bildformat, zielLaengeMs: Int, kamera: KameraAuswahl? = nil) {
        self.bildformat = bildformat
        self.zielLaengeMs = zielLaengeMs
        self.kamera = kamera
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case bildformat
        case zielLaengeMs = "ziel_laenge_ms"
        case kamera
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        bildformat = try c.lesen(CodingKeys.bildformat)
        zielLaengeMs = try c.lesen(CodingKeys.zielLaengeMs)
        kamera = try c.lesenOptional(CodingKeys.kamera)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(bildformat, CodingKeys.bildformat)
        try c.schreiben(zielLaengeMs, CodingKeys.zielLaengeMs)
        try c.schreibenOptional(kamera, CodingKeys.kamera)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}

/// Ein Format eines Kanals (z. B. „60 Days“, Kürzel `D`).
public struct Format: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb. Endgültig gelöscht wird nie.
    public var geloeschtAm: Zeitpunkt?
    public var kanalId: Kennung
    public var name: String
    public var farbe: FormatFarbe
    /// 1–3 Großbuchstaben; Video-Kürzel = Format-Kürzel + Folge-Nummer (z. B. `D13`).
    public var kuerzel: String
    public var taktZiel: TaktZiel
    public var vorlage: Vorlage
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        kanalId: Kennung,
        name: String,
        farbe: FormatFarbe,
        kuerzel: String,
        taktZiel: TaktZiel,
        vorlage: Vorlage,
        geloeschtAm: Zeitpunkt? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.kanalId = kanalId
        self.name = name
        self.farbe = farbe
        self.kuerzel = kuerzel
        self.taktZiel = taktZiel
        self.vorlage = vorlage
    }

    /// Prüft das Kürzel: 1 bis 3 Großbuchstaben A–Z.
    public static func istGueltigesKuerzel(_ kuerzel: String) -> Bool {
        let zeichen = Array(kuerzel.utf8)
        return (1...3).contains(zeichen.count)
            && zeichen.allSatisfy { $0 >= UInt8(ascii: "A") && $0 <= UInt8(ascii: "Z") }
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case kanalId = "kanal_id"
        case name
        case farbe
        case kuerzel
        case taktZiel = "takt_ziel"
        case vorlage
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        version = try c.lesen(CodingKeys.version)
        geloeschtAm = try c.lesenOptional(CodingKeys.geloeschtAm)
        kanalId = try c.lesen(CodingKeys.kanalId)
        name = try c.lesen(CodingKeys.name)
        farbe = try c.lesen(CodingKeys.farbe)
        kuerzel = try c.lesen(CodingKeys.kuerzel)
        taktZiel = try c.lesen(CodingKeys.taktZiel)
        vorlage = try c.lesen(CodingKeys.vorlage)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(version, CodingKeys.version)
        try c.schreibenOptional(geloeschtAm, CodingKeys.geloeschtAm)
        try c.schreiben(kanalId, CodingKeys.kanalId)
        try c.schreiben(name, CodingKeys.name)
        try c.schreiben(farbe, CodingKeys.farbe)
        try c.schreiben(kuerzel, CodingKeys.kuerzel)
        try c.schreiben(taktZiel, CodingKeys.taktZiel)
        try c.schreiben(vorlage, CodingKeys.vorlage)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
