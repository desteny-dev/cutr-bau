import Foundation

// Auftrag E02: Was man aus den Wörtern mit Zeiten über das Sprechen lesen kann: wie viele Wörter, wie schnell, wie lang
// die Pausen sind, ob die Zeiten möglich sind. Die App speichert die Pausen-Längen in `messung.json`, der PC-Lauf
// (`drehkern-messen`) schreibt die Tabelle dazu. Die Rechnung steht nur hier.

/// Die Zahlen zu einem Durchgang.
public struct Sprechwerte: Hashable, Sendable {
    public var woerter = 0
    /// Vom Anfang des ersten bis zum Ende des letzten Worts (ms).
    public var spanneMs = 0
    /// Alle Pausen ab `Sprechauswertung.pauseMindestMs`, in der Reihenfolge, in ms.
    public var pausenMs: [Int] = []
    /// Wörter, deren Zeit nicht stimmen kann (rückwärts, ohne Länge, über 2 s lang, mehr als 50 ms im Vorgänger).
    public var unplausibel = 0

    public init() {}

    public var woerterProMinute: Double { spanneMs <= 0 ? 0 : Double(woerter) * 60_000 / Double(spanneMs) }

    public var laengstePauseMs: Int { pausenMs.max() ?? 0 }

    /// Mittlere Pause (Median), 0 ohne Pausen.
    public var medianPauseMs: Int {
        guard !pausenMs.isEmpty else { return 0 }
        let sortiert = pausenMs.sorted()
        let mitte = sortiert.count / 2
        return sortiert.count % 2 == 1 ? sortiert[mitte] : (sortiert[mitte - 1] + sortiert[mitte]) / 2
    }

    /// Wie viele Pausen mindestens so lang sind.
    public func pausen(ab schwelleMs: Int) -> Int {
        pausenMs.filter { $0 >= schwelleMs }.count
    }
}

public enum Sprechauswertung {
    /// Kürzere Lücken zwischen zwei Wörtern sind Atem, keine Pause.
    public static let pauseMindestMs = 300
    /// Pausen-Schwellen (DA_KONZEPT 3.8, Startwerte; M0 misst, ob sie passen).
    public static let schwelleFreiMs = 1200
    public static let schwelleAblesenMs = 3000
    /// Ein einzelnes Wort länger als das ist nicht möglich.
    public static let wortMaxMs = 2000
    /// So viel darf ein Wort in das Ende des vorigen hineinragen.
    public static let ueberlappungMaxMs = 50

    /// Rechnet die Wörter eines Durchgangs aus (in der Reihenfolge, wie die Erkennung sie lieferte).
    public static func auswerten(_ woerter: [Wort]) -> Sprechwerte {
        var w = Sprechwerte()
        guard let erstes = woerter.first else { return w }
        w.woerter = woerter.count
        var letzteVon = erstes.vonMs
        var letztesBis = erstes.vonMs
        var groesstesBis = erstes.vonMs
        for (i, wort) in woerter.enumerated() {
            var gut = wort.bisMs > wort.vonMs && wort.bisMs - wort.vonMs <= wortMaxMs
            if i > 0 {
                if wort.vonMs < letzteVon || wort.vonMs < groesstesBis - ueberlappungMaxMs { gut = false }
                let luecke = wort.vonMs - letztesBis
                if luecke >= pauseMindestMs { w.pausenMs.append(luecke) }
            }
            if !gut { w.unplausibel += 1 }
            letzteVon = wort.vonMs
            letztesBis = wort.bisMs
            groesstesBis = max(groesstesBis, wort.bisMs)
        }
        w.spanneMs = max(0, groesstesBis - erstes.vonMs)
        return w
    }

    /// Eine Zeile der Tabelle: Name des Durchgangs und seine Zahlen.
    public struct Zeile: Hashable, Sendable {
        public var name: String
        public var werte: Sprechwerte

        public init(name: String, werte: Sprechwerte) {
            self.name = name
            self.werte = werte
        }
    }

    /// „1,2 s“ (eine Stelle, Komma).
    static func sekundenText(ms: Int) -> String {
        String(format: "%.1f", Double(ms) / 1000).replacingOccurrences(of: ".", with: ",") + " s"
    }

    /// Die Zeilen als Markdown-Tabelle (für Durchgänge ohne Text, aber auch zusätzlich beim Ablesen).
    public static func tabelle(_ zeilen: [Zeile]) -> String {
        let frei = sekundenText(ms: schwelleFreiMs)
        let ablesen = sekundenText(ms: schwelleAblesenMs)
        var aus = [
            "| Durchgang | Dauer | Wörter | Wörter je Minute | Pausen ≥ \(frei) | Pausen ≥ \(ablesen) | längste Pause | mittlere Pause | unplausible Zeiten |",
            "|---|---|---|---|---|---|---|---|---|",
        ]
        for z in zeilen {
            let w = z.werte
            let proMinute = String(format: "%.0f", w.woerterProMinute)
            let mittel = w.pausenMs.isEmpty ? "–" : sekundenText(ms: w.medianPauseMs)
            let laengste = w.pausenMs.isEmpty ? "–" : sekundenText(ms: w.laengstePauseMs)
            let zellen = [
                z.name, DauerText.uhr(ms: w.spanneMs), String(w.woerter), proMinute,
                String(w.pausen(ab: schwelleFreiMs)), String(w.pausen(ab: schwelleAblesenMs)),
                laengste, mittel, String(w.unplausibel),
            ]
            aus.append("| " + zellen.joined(separator: " | ") + " |")
        }
        aus.append("")
        aus.append("Pausen: Lücken zwischen zwei Wörtern ab \(sekundenText(ms: pauseMindestMs)). "
            + "Unplausible Zeiten sind Wörter mit Länge 0, über \(sekundenText(ms: wortMaxMs)), rückwärts oder überlappend. "
            + "Der echte Fehler der Wort-Zeiten ist ohne Vergleichsaufnahme nicht messbar.")
        return aus.joined(separator: "\n")
    }
}
