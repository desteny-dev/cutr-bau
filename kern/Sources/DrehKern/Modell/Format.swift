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

    public init(bildformat: Bildformat, zielLaengeMs: Int) {
        self.bildformat = bildformat
        self.zielLaengeMs = zielLaengeMs
    }

    enum CodingKeys: String, CodingKey {
        case bildformat
        case zielLaengeMs = "ziel_laenge_ms"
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

    enum CodingKeys: String, CodingKey {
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
}
