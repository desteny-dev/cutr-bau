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
    // Dynamischer Dreh (DA01). Inhalt und Lesen: `DynamischesEreignis` (DynamischerDreh.swift). Die bestehende Ableitung der Takes
    // übergeht sie (`default`); die neue Ableitung kommt in DA02.
    /// Einmal am Ende jeder Aufnahme: die erkannten Takes und Prüf-Stücke (Daten: `clip`, `takes`, `pruefen`).
    case takesErkannt = "takes_erkannt"
    /// Der Nutzer zieht die Grenzen eines Takes (Daten: `take_id`, `von_ms`, `bis_ms`).
    case takeGrenzen = "take_grenzen"
    /// Ein Take ist verworfen oder zurückgeholt (Daten: `take_id`, `verworfen`).
    case takeVerworfen = "take_verworfen"
    /// Ein Prüf-Stück ist gelöst (Daten: `pruef_id`, `loesung`; bei „gehört zu“ auch `bereich_id` und die neue `take_id`).
    case pruefenGeloest = "pruefen_geloest"
    /// Welche Kamera für einen Take (oder ein Stück davon) gilt (Daten: `take_id`, `geraet_id`, wahlweise `von_ms` und `bis_ms`).
    case takeKamera = "take_kamera"
    // Format 2 (DA17). Inhalt und Lesen: `DynamischesEreignis` (DynamischerDreh.swift), Typen in `DrehFormat2.swift`.
    /// Ein Tipp während der Aufnahme: Nochmal, Weiter oder eine andere Pille (Daten: `tipp`, wahlweise `bereich_id`, `ziel_bereich_id`).
    case grenze
    /// Eine Empfehlung (App-Regel oder KI) und/oder die Bewertung des Nutzers für einen Take (Daten: `take_id`, `empfehlung`, `nutzer`).
    case takeBewertet = "take_bewertet"
    /// Die gehörten Wörter eines Takes für Claude (VS12; Daten: `take_id`, `bereich_id`, `von_ms`, `bis_ms`, `woerter`). Ein neueres Ereignis zum selben Take ersetzt das ältere.
    case takeWoerter = "take_woerter"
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
