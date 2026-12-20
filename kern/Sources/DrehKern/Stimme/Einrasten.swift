import Foundation

// Auftrag DA16: Grenzen, die aus Wort-Zeiten kommen, rasten an gemessener Stille ein. Eine Stelle für Take-Grenzen
// (`Erkennung`) und Stille-Auslassungen (`Auslassungen.stille`).
//
// Regel:
// - Wort-Zeiten liegen oft Zehntelsekunden daneben (DA_KONZEPT, Ungenau 3). Der Pegel zeigt, wo wirklich gesprochen wird.
// - Nur nach außen: Klingt es nach dem letzten Wort noch (Ausatmen, ein leises Wortende), endet das Sprechen erst dort, wo
//   die nächste echte Stille beginnt; klingt es vor dem ersten Wort schon, beginnt es am Ende der Stille davor. Was die
//   Erkennung als Wort hört, bleibt immer drin (ein leiser Laut unter der Schwelle wird nicht abgeschnitten).
// - Gesucht wird höchstens `fensterMs` über die Wort-Zeit hinaus und nie über ein Nachbar-Wort hinweg. Findet sich dort keine
//   Stille (oder gibt es keinen Pegel): die Wort-Zeit, wie vor DA16.
// - Der Rand (0,25 s, `Erkennung.randMs` und `StilleEinstellung.randMs`) bleibt; er zählt ab dem eingerasteten Punkt.

/// Wo das Sprechen wirklich beginnt und endet (Regel oben). `stille`: gemessene Stille in derselben Zeit wie die Wörter
/// (`Pegel.stille(abMs:)`), geordnet, ohne Überlappung; leer = ohne Pegel.
public enum Einrasten {
    /// So weit über die Wort-Zeit hinaus wird nach Stille gesucht (ms).
    public static let fensterMs = 500

    /// Das Ende des Sprechens nach einem Wort, das bei `wortMs` endet: der Beginn der nächsten Stille, wenn es bei `wortMs`
    /// noch klingt und sie höchstens `fensterMs` und nicht nach `spaetestens` (dem nächsten Wort) beginnt; sonst `wortMs`.
    public static func sprechEnde(nachWort wortMs: Int, stille: [DrehSpanne], spaetestens: Int? = nil) -> Int {
        guard !stille.isEmpty else { return wortMs }
        if stille.contains(where: { $0.vonMs <= wortMs && wortMs < $0.bisMs }) { return wortMs }
        guard let naechste = stille.first(where: { $0.vonMs > wortMs }),
              naechste.vonMs - wortMs <= fensterMs,
              spaetestens.map({ naechste.vonMs <= $0 }) ?? true
        else { return wortMs }
        return naechste.vonMs
    }

    /// Der Beginn des Sprechens vor einem Wort, das bei `wortMs` beginnt: das Ende der Stille davor, wenn es bei `wortMs`
    /// schon klingt und sie höchstens `fensterMs` und nicht vor `fruehestens` (dem Wort davor) endet; sonst `wortMs`.
    public static func sprechAnfang(vorWort wortMs: Int, stille: [DrehSpanne], fruehestens: Int? = nil) -> Int {
        guard !stille.isEmpty else { return wortMs }
        if stille.contains(where: { $0.vonMs <= wortMs && wortMs < $0.bisMs }) { return wortMs }
        guard let davor = stille.last(where: { $0.bisMs <= wortMs }),
              wortMs - davor.bisMs <= fensterMs,
              fruehestens.map({ davor.bisMs >= $0 }) ?? true
        else { return wortMs }
        return davor.bisMs
    }
}
