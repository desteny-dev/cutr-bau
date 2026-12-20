import Foundation
import DrehKern

/// Die Messung eines Probe-Durchgangs: `messung.json` im Ergebnis-Ordner (Daten-Format: `schema/messung.schema.json`,
/// ausgewertet mit `pc/t1_auswerten.mjs`).
struct ProbeMessung: Codable, Hashable, Sendable {
    struct Hitzepunkt: Codable, Hashable, Sendable {
        var zeitMs: Int
        var stufe: Hitze

        enum CodingKeys: String, CodingKey {
            case zeitMs = "zeit_ms"
            case stufe
        }
    }

    var schemaVersion: Int = Kodierung.schemaVersion
    var geraet: String
    var system: String
    var breite: Int
    var hoehe: Int
    var bildrate: Int
    var codec: String
    var istZiel: Bool
    /// `A` oder `B` (siehe `ZuhoerWeg`).
    var weg: String
    var sprache: String
    var dateiname: String
    var dauerMs: Int
    var dateigroesseBytes: Int
    var akkuVorher: Int
    var akkuNachher: Int
    var hitze: [Hitzepunkt]
    var verloreneBilder: Int
    // E02 (alle optional: ältere Ordner haben sie nicht)
    /// `ablesen`, `frei` oder `lang` (siehe `ProbeArt`).
    var modus: String?
    /// Alle Pausen zwischen zwei Wörtern ab `Sprechauswertung.pauseMindestMs`, in ms (aus den endgültigen Wörtern).
    var pausenMs: [Int]?
    /// Pausen-Schwelle des Modus in ms (Frei 1,2 s, Ablesen 3 s; Startwerte, M0 misst).
    var pauseSchwelleMs: Int?
    /// `true`: `transkript.json` enthält nur endgültige Wörter; `false`: der Zuhörer unterscheidet nicht.
    var endgueltig: Bool?
    /// Wie viele Wörter der Zuhörer live gemeldet hat (zum Vergleich mit dem Transkript).
    var woerterLive: Int?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case geraet
        case system
        case breite
        case hoehe
        case bildrate
        case codec
        case istZiel = "ist_ziel"
        case weg
        case sprache
        case dateiname
        case dauerMs = "dauer_ms"
        case dateigroesseBytes = "dateigroesse_bytes"
        case akkuVorher = "akku_vorher"
        case akkuNachher = "akku_nachher"
        case hitze
        case verloreneBilder = "verlorene_bilder"
        case modus
        case pausenMs = "pausen_ms"
        case pauseSchwelleMs = "pause_schwelle_ms"
        case endgueltig
        case woerterLive = "woerter_live"
    }
}

/// Wie der Ergebnis-Ordner eines Durchgangs heißt und heißt, was darin liegt.
enum ProbeOrdner {
    static let ereignisse = "ereignisse.jsonl"
    static let transkript = "transkript.json"
    static let messung = "messung.json"
    /// G1 (A3): wo die Zeit der Erkennung blieb (`ErkennungsMessung`), nur beim echten Zuhörer.
    static let erkennung = "erkennung.json"

    /// `Probe_<JJJJ-MM-TT_HHMMSS>_<Weg>`, z. B. `Probe_2026-12-11_143005_A`; mit `art` (E02) hängt die Art an:
    /// `Probe_2026-12-11_143005_A_frei`, damit man die drei Ordner der Messung M0 am Namen erkennt.
    static func name(datum: Date, weg: ZuhoerWeg, art: ProbeArt? = nil) -> String {
        let kalender = Calendar(identifier: .gregorian)
        let teile = kalender.dateComponents(in: TimeZone.current, from: datum)
        let jahr = Ziffer.vier(teile.year ?? 0)
        let rest = [teile.month, teile.day].map { Ziffer.zwei($0 ?? 0) }.joined(separator: "-")
        let zeit = [teile.hour, teile.minute, teile.second].map { Ziffer.zwei($0 ?? 0) }.joined()
        let ende = art.map { "_" + $0.rawValue } ?? ""
        return "Probe_\(jahr)-\(rest)_\(zeit)_\(weg.rawValue)\(ende)"
    }
}

enum Ziffer {
    static func zwei(_ wert: Int) -> String { wert < 10 ? "0\(wert)" : "\(wert)" }
    static func vier(_ wert: Int) -> String {
        let roh = String(wert)
        return String(repeating: "0", count: max(0, 4 - roh.count)) + roh
    }
}
