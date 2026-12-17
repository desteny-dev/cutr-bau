import Foundation

/// Art eines Ereignisses im Dreh.
public enum EreignisArt: String, Codable, Hashable, Sendable, CaseIterable {
    case aufnahmeStart = "aufnahme_start"
    case aufnahmeEnde = "aufnahme_ende"
    case takeStart = "take_start"
    case takeEnde = "take_ende"
    case merken
    case pause
    case tonMarke = "ton_marke"
    case textModus = "text_modus"
    case stelleImText = "stelle_im_text"
    case neustartErkannt = "neustart_erkannt"
    case zuordnungBestaetigt = "zuordnung_bestaetigt"
    case zuordnungGeaendert = "zuordnung_geaendert"
    case urteilGesetzt = "urteil_gesetzt"
    case besterTake = "bester_take"
    case rueckgaengig
    // Kopplung (Stufe 1, S01). Die Ableitung der Takes übergeht sie.
    /// Ein Gerät ist zum Dreh gekommen (Daten: `geraet_id`, `buchstabe`).
    case geraetDa = "geraet_da"
    /// Ein Gerät ist gegangen oder nicht mehr erreichbar (Daten: `geraet_id`).
    case geraetWeg = "geraet_weg"
    /// Uhr eines Geräts gemessen (Daten: `geraet_id`, `versatz_ms`, `genauigkeit_ms`).
    case uhrGemessen = "uhr_gemessen"
    /// Diese Kamera zeigt jetzt das Live-Bild (Daten: `geraet_id`).
    case kameraGewaehlt = "kamera_gewaehlt"
}

/// Ein Ereignis eines Drehs. Ereignisse werden nur angehängt, nie geändert.
public struct Ereignis: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var drehId: Kennung
    public var geraetId: Kennung
    /// Zeit in ms ab Start des Drehs (nie unter 0: das Daten-Format nimmt das nicht an).
    public var zeitMs: Int
    public var art: EreignisArt
    /// Angaben zur Art (z. B. Teil, Urteil); frei geformt.
    public var daten: [String: JSONWert]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        drehId: Kennung,
        geraetId: Kennung,
        zeitMs: Int,
        art: EreignisArt,
        daten: [String: JSONWert] = [:]
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.drehId = drehId
        self.geraetId = geraetId
        self.zeitMs = max(0, zeitMs)  // FKA, G6: der Kern baut kein Ereignis, das das Daten-Format ablehnt.
        self.art = art
        self.daten = daten
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case drehId = "dreh_id"
        case geraetId = "geraet_id"
        case zeitMs = "zeit_ms"
        case art
        case daten
    }
}
