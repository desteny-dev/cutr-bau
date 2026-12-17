import Foundation

/// Rechnungen am Plan: Dauer, Warnung, Kürzen-Vorschau. Alles in ganzen Millisekunden.
public enum PlanRechnung {
    /// Tempo (Wörter je Minute), wenn der Kanal keins oder 0 hat.
    public static let standardTempo = 150
    /// Dauer eines Teils ohne Sprechtext, wenn keine feste Dauer gesetzt ist.
    public static let standardTeilDauerMs = 10_000

    /// Das Tempo, mit dem gerechnet wird: fehlend, 0 oder negativ ergibt 150.
    public static func tempo(_ wert: Int?) -> Int {
        guard let wert, wert > 0 else { return standardTempo }
        return wert
    }

    // MARK: Wörter

    /// Zahl der Wörter: durch Leerraum getrennte Stücke, die mindestens einen Buchstaben oder eine Ziffer enthalten.
    public static func woerter(in text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace })
            .filter { stueck in stueck.contains(where: { $0.isLetter || $0.isNumber }) }
            .count
    }

    /// Wörter des Textes eines Teils (alle Sätze).
    public static func woerter(teil: Teil) -> Int {
        woerter(saetze: teil.text)
    }

    /// Wörter eines Abschnitts: nur Teile, die gesprochen werden (`wirdGesprochen`).
    public static func woerter(abschnitt: Abschnitt) -> Int {
        abschnitt.teile.reduce(0) { $0 + (wirdGesprochen($1) ? woerter(teil: $1) : 0) }
    }

    /// Wörter des ganzen Plans.
    public static func woerter(plan: Plan) -> Int {
        plan.abschnitte.reduce(0) { $0 + woerter(abschnitt: $1) }
    }

    // MARK: Dauer

    /// Dauer von `anzahl` Wörtern bei diesem Tempo, auf ganze Millisekunden gerundet (halbe aufwärts).
    public static func dauerMs(woerter anzahl: Int, tempo: Int?) -> Int {
        let t = Self.tempo(tempo)
        return (anzahl * 60_000 + t / 2) / t
    }

    /// Dauer eines Teils: wird er gesprochen (`wirdGesprochen`), Wörter ÷ Tempo; sonst die feste Dauer, fehlt sie 10 s.
    public static func dauerMs(teil: Teil, tempo: Int?) -> Int {
        if wirdGesprochen(teil) { return dauerMs(woerter: woerter(teil: teil), tempo: tempo) }
        return max(0, teil.festeDauerMs ?? standardTeilDauerMs)
    }

    /// Dauer eines Abschnitts: Summe seiner Teile; ohne Teile seine Ziel-Dauer.
    public static func dauerMs(abschnitt: Abschnitt, tempo: Int?) -> Int {
        if abschnitt.teile.isEmpty { return max(0, abschnitt.zielDauerMs) }
        return abschnitt.teile.reduce(0) { $0 + dauerMs(teil: $1, tempo: tempo) }
    }

    /// Dauer des Videos: Summe der Abschnitte.
    public static func dauerMs(plan: Plan, tempo: Int?) -> Int {
        plan.abschnitte.reduce(0) { $0 + dauerMs(abschnitt: $1, tempo: tempo) }
    }
    // Anzeige einer Dauer: `DauerText.uhr(ms:)`.
}
