import Foundation
import DrehKern

/// Die Messung eines Kopplungs-Durchgangs auf einem Gerät: `messung.json` im Ergebnis-Ordner
/// (Daten-Format: `schema/kopplung_messung.schema.json`, ausgewertet mit `pc/kopplung_auswerten.mjs`).
/// Weder der Code noch der Schlüssel kommen hier vor; die Struktur hat dafür gar kein Feld.
struct KopplungMessung: Codable, Hashable, Sendable {
    struct UhrZeile: Codable, Hashable, Sendable {
        var zeitMs: Int
        var versatzMs: Int
        var genauigkeitMs: Int
        var laufzeitMs: Int

        enum CodingKeys: String, CodingKey {
            case zeitMs = "zeit_ms"
            case versatzMs = "versatz_ms"
            case genauigkeitMs = "genauigkeit_ms"
            case laufzeitMs = "laufzeit_ms"
        }
    }

    struct AbrissZeile: Codable, Hashable, Sendable {
        var beginnMs: Int
        var dauerMs: Int
        var wiedergefunden: Bool

        enum CodingKeys: String, CodingKey {
            case beginnMs = "beginn_ms"
            case dauerMs = "dauer_ms"
            case wiedergefunden
        }
    }

    struct DauerlaufZeile: Codable, Hashable, Sendable {
        var sollMs: Int
        var istMs: Int
        var piepe: Int

        enum CodingKeys: String, CodingKey {
            case sollMs = "soll_ms"
            case istMs = "ist_ms"
            case piepe
        }
    }

    var schemaVersion: Int = Kodierung.schemaVersion
    var geraet: String
    var system: String
    /// `regie` oder `kamera`.
    var rolle: String
    /// Welche Kamera das Gerät in der Probe ist (die Regie ist A).
    var buchstabe: String
    /// `direkt` oder `gleiches_netz` (`Funkweg.messungsWort`).
    var funkweg: String
    /// Zeit bis zum Ende des Koppelns mit Code; nil = in dieser Sitzung nur wiedergefunden.
    var bisGekoppeltMs: Int?
    /// Uhr des Geräts selbst beim ersten Bild (dieselbe Uhr wie in der Uhr-Messung, nicht ab Sitzungsbeginn); nil = es gab keine Aufnahme.
    var aufnahmeBeginnMs: Int?
    var uhrMessungen: [UhrZeile]
    var abrisse: [AbrissZeile]
    var wiederholteBefehle: Int
    var dauerlauf: DauerlaufZeile?
    var dateiname: String
    var dauerMs: Int
    var dateigroesseBytes: Int
    var breite: Int?
    var hoehe: Int?
    var bildrate: Int?
    var codec: String?
    var akkuVorher: Int
    var akkuNachher: Int
    var hitze: [ProbeMessung.Hitzepunkt]
    var verloreneBilder: Int

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case geraet
        case system
        case rolle
        case buchstabe
        case funkweg
        case bisGekoppeltMs = "bis_gekoppelt_ms"
        case aufnahmeBeginnMs = "aufnahme_beginn_ms"
        case uhrMessungen = "uhr_messungen"
        case abrisse
        case wiederholteBefehle = "wiederholte_befehle"
        case dauerlauf
        case dateiname
        case dauerMs = "dauer_ms"
        case dateigroesseBytes = "dateigroesse_bytes"
        case breite
        case hoehe
        case bildrate
        case codec
        case akkuVorher = "akku_vorher"
        case akkuNachher = "akku_nachher"
        case hitze
        case verloreneBilder = "verlorene_bilder"
    }

    /// Schreibt alle Felder; `bis_gekoppelt_ms` und `aufnahme_beginn_ms` stehen als `null`, wenn sie fehlen
    /// (das Daten-Format verlangt die Schlüssel).
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(geraet, forKey: .geraet)
        try c.encode(system, forKey: .system)
        try c.encode(rolle, forKey: .rolle)
        try c.encode(buchstabe, forKey: .buchstabe)
        try c.encode(funkweg, forKey: .funkweg)
        if let bisGekoppeltMs { try c.encode(bisGekoppeltMs, forKey: .bisGekoppeltMs) } else { try c.encodeNil(forKey: .bisGekoppeltMs) }
        if let aufnahmeBeginnMs { try c.encode(aufnahmeBeginnMs, forKey: .aufnahmeBeginnMs) } else { try c.encodeNil(forKey: .aufnahmeBeginnMs) }
        try c.encode(uhrMessungen, forKey: .uhrMessungen)
        try c.encode(abrisse, forKey: .abrisse)
        try c.encode(wiederholteBefehle, forKey: .wiederholteBefehle)
        try c.encodeIfPresent(dauerlauf, forKey: .dauerlauf)
        try c.encode(dateiname, forKey: .dateiname)
        try c.encode(dauerMs, forKey: .dauerMs)
        try c.encode(dateigroesseBytes, forKey: .dateigroesseBytes)
        try c.encodeIfPresent(breite, forKey: .breite)
        try c.encodeIfPresent(hoehe, forKey: .hoehe)
        try c.encodeIfPresent(bildrate, forKey: .bildrate)
        try c.encodeIfPresent(codec, forKey: .codec)
        try c.encode(akkuVorher, forKey: .akkuVorher)
        try c.encode(akkuNachher, forKey: .akkuNachher)
        try c.encode(hitze, forKey: .hitze)
        try c.encode(verloreneBilder, forKey: .verloreneBilder)
    }
}

/// Wie der Ergebnis-Ordner der Kopplungs-Probe heißt. Die Dateinamen darin sind die der Probe (`ProbeOrdner`).
enum KopplungOrdner {
    /// `Probe_<JJJJ-MM-TT_HHMMSS>_<Buchstabe>`, z. B. `Probe_2026-12-12_143005_A` (A = Regie, B = Kamera).
    /// Ein Ordner der Hör-Probe (VG1) endet auf den Weg; welche Art es ist, steht in `messung.json` (`funkweg` nur hier).
    static func name(datum: Date, buchstabe: KameraBuchstabe) -> String {
        let kalender = Calendar(identifier: .gregorian)
        let teile = kalender.dateComponents(in: TimeZone.current, from: datum)
        let jahr = Ziffer.vier(teile.year ?? 0)
        let rest = [teile.month, teile.day].map { Ziffer.zwei($0 ?? 0) }.joined(separator: "-")
        let zeit = [teile.hour, teile.minute, teile.second].map { Ziffer.zwei($0 ?? 0) }.joined()
        return "Probe_\(jahr)-\(rest)_\(zeit)_\(buchstabe.rawValue)"
    }
}

/// Die Zähler der Probe, ohne Oberfläche: Abrisse, längster Abriss, wiederholte Befehle, Uhr-Messungen.
/// Reine Rechnung; der Ablauf füttert sie mit den Meldungen der Leitung.
struct KopplungZaehler: Equatable, Sendable {
    var abrisse: [KopplungMessung.AbrissZeile] = []
    var wiederholteBefehle = 0
    var uhrMessungen: [KopplungMessung.UhrZeile] = []
    /// Beginn eines Abrisses, der noch offen ist (Uhr der Sitzung in ms).
    private(set) var offenSeitMs: Int?

    /// Die Strecke ist abgerissen. Ein zweiter Abriss, während einer offen ist, zählt nicht doppelt.
    mutating func abriss(beginnMs: Int) {
        guard offenSeitMs == nil else { return }
        offenSeitMs = beginnMs
    }

    /// Die Strecke steht wieder (wiedergefunden). Ohne offenen Abriss zählt es nicht.
    mutating func wiedergefunden(zeitMs: Int) {
        guard let beginn = offenSeitMs else { return }
        abrisse.append(KopplungMessung.AbrissZeile(beginnMs: beginn, dauerMs: max(0, zeitMs - beginn), wiedergefunden: true))
        offenSeitMs = nil
    }

    /// Zum Schluss: ein noch offener Abriss zählt bis `endeMs` (nicht wiedergefunden).
    mutating func abschliessen(endeMs: Int) {
        guard let beginn = offenSeitMs else { return }
        abrisse.append(KopplungMessung.AbrissZeile(beginnMs: beginn, dauerMs: max(0, endeMs - beginn), wiedergefunden: false))
        offenSeitMs = nil
    }

    var laengsterAbrissMs: Int {
        var groesster = 0
        for zeile in abrisse where zeile.dauerMs > groesster { groesster = zeile.dauerMs }
        return groesster
    }

    /// Eine Uhr-Messung der Regie (nur gültige zählen; sonst sind die Zahlen sinnlos).
    mutating func uhr(_ messung: UhrMessung, zeitMs: Int) {
        guard messung.gueltig else { return }
        uhrMessungen.append(KopplungMessung.UhrZeile(
            zeitMs: max(0, zeitMs), versatzMs: messung.versatzMs,
            genauigkeitMs: messung.genauigkeitMs, laufzeitMs: messung.laufzeitMs))
    }
}
