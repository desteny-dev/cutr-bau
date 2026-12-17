import Foundation
import DrehKern

/// Auftrag 13: die Übergabe auf dem iPhone. Schreibt die Mappe `Dreh_<Kürzel>_<JJJJ-MM-TT>/` nach „Dokumente“ der App:
/// `<Kürzel>.fcpxml`, `erwartet.json`, `LIESMICH.txt`, `wort/<Clip>.json` (Inhalt aus dem Kern, `Uebergabe.mappe`) und
/// die Clips des Videos. Die Clips werden **verschoben**, nicht kopiert (auf dem iPhone ist kein Platz für zwei Fassungen).
/// Was hier steht, rechnet nichts: Namen, Inhalte, Platz und Zahlen kommen aus dem Kern.
/// Stand 10.12.: geschrieben, noch nie gebaut (GitHub Actions gesperrt, kein Mac).

/// Wie weit die Übergabe ist; nach jeder Datei einmal gemeldet.
struct UebergabeFortschritt: Hashable, Sendable {
    /// Fertige Dateien (Text-Dateien und Clips).
    var erledigt: Int
    var gesamt: Int
    /// Die Datei, die gerade fertig wurde (Pfad in der Mappe).
    var datei: String

    /// 0…1 für den Balken.
    var anteil: Double { gesamt == 0 ? 1 : Double(erledigt) / Double(gesamt) }
}

/// Das Ergebnis: wo die Mappe liegt und die Zahlen für die Seite (Teile, fehlende, Clips, Größe).
struct UebergabeErgebnis: Hashable, Sendable {
    var ordner: URL
    var zahlen: UebergabeZahlen
    /// Clips, die ausgelassen wurden (fehlen, falscher Name, kürzer als ein Bild); aus dem Kern (FP3 M5).
    var ausgelassen: [AusgelasseneDatei] = []
}

enum UebergabeFehler: Error, Hashable, Sendable {
    /// Auf dem iPhone ist zu wenig Platz frei (Bytes).
    case zuWenigPlatz(noetig: Int64, frei: Int64)
}

/// Baut die Übergabe-Mappe auf dem iPhone.
struct UebergabeSchreiber: Sendable {
    /// Ordner, in dem die Clips nach der Aufnahme liegen.
    var clipOrdner: URL
    /// Ziel; nil = „Dokumente“ der App (dort sieht man die Mappe in der Dateien-App).
    var ziel: URL?

    init(clipOrdner: URL, ziel: URL? = nil) {
        self.clipOrdner = clipOrdner
        self.ziel = ziel
    }

    /// Prüft zuerst den freien Platz, schreibt dann die Text-Dateien und verschiebt danach die Clips.
    /// Bricht es mitten drin ab, kann man es noch einmal aufrufen: Clips, die schon in der Mappe liegen, bleiben dort.
    func bauen(
        _ eingabe: UebergabeEingabe,
        fortschritt: (UebergabeFortschritt) -> Void = { _ in }
    ) throws -> UebergabeErgebnis {
        let dateien = FileManager.default
        var mappe = try Uebergabe.mappe(eingabe)
        let basis = try ziel ?? dateien.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let ordner = basis.appendingPathComponent(mappe.ordner, isDirectory: true)

        // Ein Clip der Regie, der weder im Clip-Ordner noch schon in der Mappe liegt, hält die Übergabe nicht auf (FP3 M5):
        // der Kern lässt ihn aus (braucht ihn ein Teil, wird der Teil „FEHLT“) und nennt ihn in `ausgelassen`.
        let fehlend = Set(mappe.clips.filter { name in
            !dateien.fileExists(atPath: clipOrdner.appendingPathComponent(name).path)
                && !dateien.fileExists(atPath: ordner.appendingPathComponent(name).path)
        })
        if !fehlend.isEmpty { mappe = try Uebergabe.mappe(eingabe, fehlendeDateien: fehlend) }

        // Wo liegt jeder Clip, wie groß ist er?
        var quellen: [String: URL] = [:]
        var clipBytes: [String: Int64] = [:]
        var nochZuVerschieben: [String: Int64] = [:]
        for name in mappe.clips {
            let quelle = clipOrdner.appendingPathComponent(name)
            let schonDa = ordner.appendingPathComponent(name)
            if dateien.fileExists(atPath: quelle.path) {
                let groesse = try Self.groesse(quelle)
                quellen[name] = quelle
                clipBytes[name] = groesse
                nochZuVerschieben[name] = groesse
                // Liegt unter dem Namen schon eine andere Datei, bricht die Übergabe mit ihrem Namen ab (FP2 M7).
                if dateien.fileExists(atPath: schonDa.path) {
                    let zielGroesse = try Self.groesse(schonDa)
                    // Gleich groß = derselbe Clip, kleiner = nicht fertig (wird ersetzt), größer = fremd (FP3 G5, FP2 M7).
                    try Uebergabe.pruefeErsetzen(name: name, bytesQuelle: groesse, bytesZiel: zielGroesse)
                }
            } else if dateien.fileExists(atPath: schonDa.path) {
                clipBytes[name] = try Self.groesse(schonDa)
            }
        }

        // Platz: verschoben wird auf demselben Laufwerk, es braucht also nur die Text-Dateien und die Reserve.
        let noetig = Uebergabe.platzNoetig(mappe, clipBytes: nochZuVerschieben, verschieben: true)
        let frei = try Self.freierPlatz(basis)
        guard frei >= noetig else { throw UebergabeFehler.zuWenigPlatz(noetig: noetig, frei: frei) }

        let gesamt = mappe.dateien.count + mappe.clips.count
        var erledigt = 0
        try dateien.createDirectory(at: ordner, withIntermediateDirectories: true)
        for datei in mappe.dateien {
            let ziel = ordner.appendingPathComponent(datei.pfad)
            try dateien.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
            try datei.inhalt.write(to: ziel, options: .atomic)
            erledigt += 1
            fortschritt(UebergabeFortschritt(erledigt: erledigt, gesamt: gesamt, datei: datei.pfad))
        }
        for name in mappe.clips {
            if let quelle = quellen[name] {
                let ziel = ordner.appendingPathComponent(name)
                // Liegt schon eine Fassung in der Mappe (abgebrochener Lauf), gilt die aus dem Clip-Ordner.
                if dateien.fileExists(atPath: ziel.path) { try dateien.removeItem(at: ziel) }
                try dateien.moveItem(at: quelle, to: ziel)
            }
            erledigt += 1
            fortschritt(UebergabeFortschritt(erledigt: erledigt, gesamt: gesamt, datei: name))
        }
        return UebergabeErgebnis(
            ordner: ordner, zahlen: Uebergabe.zahlen(mappe, clipBytes: clipBytes), ausgelassen: mappe.ausgelassen)
    }

    private static func groesse(_ datei: URL) throws -> Int64 {
        let werte = try datei.resourceValues(forKeys: [.fileSizeKey])
        return Int64(werte.fileSize ?? 0)
    }

    /// Freier Platz, wie iOS ihn für wichtige Daten zusagt (zählt Platz mit, den iOS durch Aufräumen frei machen kann).
    private static func freierPlatz(_ ordner: URL) throws -> Int64 {
        let werte = try ordner.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
        ])
        if let wichtig = werte.volumeAvailableCapacityForImportantUsage { return wichtig }
        return Int64(werte.volumeAvailableCapacity ?? 0)
    }
}
