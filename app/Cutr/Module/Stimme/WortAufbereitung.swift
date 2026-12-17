import Foundation
import DrehKern

// Aus dem, was die Spracherkennung liefert, werden `Wort`-Werte des Kerns (Auftrag VG1). Reine Rechnung ohne Speech-Framework,
// damit sie getestet werden kann.

enum WortBildner {
    /// Teilt ein Stück Text (ein Lauf der Erkennung, meist ein Wort, manchmal mehrere) in Wörter. Die Zeit `vonMs`…`bisMs`
    /// wird gleichmäßig auf die Wörter verteilt. Leere Stücke ergeben nichts.
    static func woerter(text: String, vonMs: Int, bisMs: Int) -> [Wort] {
        let teile = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !teile.isEmpty else { return [] }
        let bis = max(bisMs, vonMs)
        let gesamt = bis - vonMs
        var liste: [Wort] = []
        for (i, teil) in teile.enumerated() {
            let a = vonMs + gesamt * i / teile.count
            let b = vonMs + gesamt * (i + 1) / teile.count
            liste.append(Wort(wort: teil, vonMs: a, bisMs: b))
        }
        return liste
    }
}

/// Jedes Wort kommt genau einmal (Regel der Schnittstelle `Zuhoerer`): Die Erkennung schickt erst vorläufige Ergebnisse
/// (die sich ändern können), dann das endgültige. Aus einem vorläufigen Ergebnis geben wir alle Wörter bis auf das letzte
/// weiter (das letzte ist noch nicht sicher), aus einem endgültigen alle. Ein Wort, das vor dem Ende des zuletzt
/// weitergegebenen liegt, kam schon und wird übergangen.
struct WortFilter: Sendable {
    /// So weit darf ein Wort vor dem letzten Ende beginnen und noch als neu gelten (ms).
    static let toleranzMs = 30

    private(set) var letztesBisMs = 0

    mutating func neu(_ woerter: [Wort], endgueltig: Bool) -> [Wort] {
        let kandidaten = endgueltig ? woerter : Array(woerter.dropLast())
        var aus: [Wort] = []
        for w in kandidaten where w.vonMs >= letztesBisMs - Self.toleranzMs {
            aus.append(w)
            letztesBisMs = max(letztesBisMs, w.bisMs)
        }
        return aus
    }
}
