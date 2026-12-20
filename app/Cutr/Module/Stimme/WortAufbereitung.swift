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
