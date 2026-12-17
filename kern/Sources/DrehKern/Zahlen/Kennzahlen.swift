import Foundation

/// Die vier Kennzahlen oben im Modus „Zahlen“.
public struct Kennzahlen: Hashable, Sendable {
    /// Summe über alle Posts; nil, wenn kein Post den Wert liefert.
    public var aufrufe: Int?
    public var kommentare: Int?
    public var likes: Int?
    /// Ø Dauer = mittlerer Anteil der Kurve × Dauer (ms); nil ohne Kurve.
    public var durchschnittDauerMs: Int?

    /// Im Kurz-Format („15k“) bzw. „–“.
    public var aufrufeText: String { ZahlenText.kurz(aufrufe) }
    public var kommentareText: String { ZahlenText.kurz(kommentare) }
    public var likesText: String { ZahlenText.kurz(likes) }
    /// „3:18“ bzw. „–“.
    public var durchschnittDauerText: String {
        durchschnittDauerMs.map { DauerText.uhr(ms: $0) } ?? ZahlenText.fehlt
    }
}

/// Texte für Zahlen.
public enum ZahlenText {
    /// Steht da, wo ein Wert fehlt.
    public static let fehlt = "–"

    /// Kurz-Format, deutsch, kaufmännisch gerundet:
    /// 0–999 genau · „1,2k“ bis 9 999 · „12k“ bis 999 499 · „1,2 Mio“ darüber (ab 10 Mio ohne Komma: „12 Mio“).
    /// Eine Null nach dem Komma entfällt („1k“, „1 Mio“). Gerundet wird zuerst; wer dabei die Grenze
    /// erreicht, rutscht in die nächste Stufe (9 999 → „10k“, 999 500 → „1 Mio“, nie „1000k“).
    public static func kurz(_ zahl: Int) -> String {
        if zahl < 0 { return "−" + kurz(-zahl) }
        if zahl < 1000 { return String(zahl) }
        let zehntelK = (zahl + 50) / 100  // Zehntel-Tausend, halb aufwärts
        if zehntelK < 100 { return mitKomma(zehntelK) + "k" }
        let tausend = (zahl + 500) / 1000
        if tausend < 1000 { return "\(tausend)k" }
        let zehntelMio = (zahl + 50_000) / 100_000
        if zehntelMio < 100 { return mitKomma(zehntelMio) + " Mio" }
        return "\((zahl + 500_000) / 1_000_000) Mio"
    }

    /// Wie `kurz`, ohne Wert „–“.
    public static func kurz(_ zahl: Int?) -> String {
        zahl.map { kurz($0) } ?? fehlt
    }

    /// Anteil in Promille als Prozent, kaufmännisch gerundet: 612 → „61 %“, 1120 → „112 %“.
    public static func prozent(promille: Double) -> String {
        "\(prozentZahl(promille: promille)) %"
    }

    /// Prozentpunkte aus Promille, kaufmännisch gerundet.
    public static func prozentZahl(promille: Double) -> Int {
        guard promille.isFinite else { return 0 }
        return Int((promille / 10).rounded(.toNearestOrAwayFromZero))
    }

    /// 12 → „1,2“; 10 → „1“.
    static func mitKomma(_ zehntel: Int) -> String {
        zehntel % 10 == 0 ? "\(zehntel / 10)" : "\(zehntel / 10),\(zehntel % 10)"
    }
}

/// Rechnungen für den Modus „Zahlen“.
public enum Zahlen {
    /// Aufrufe, Kommentare, Likes als Summe über die letzten Messpunkte aller Posts (fehlende Werte zählen nicht);
    /// Ø Dauer aus der Kurve.
    public static func kennzahlen(_ antwort: ZahlenAntwort) -> Kennzahlen {
        let letzte = antwort.plattformen.compactMap(\.letzter)
        func summe(_ wert: (Messpunkt) -> Int?) -> Int? {
            let werte = letzte.compactMap(wert)
            return werte.isEmpty ? nil : werte.reduce(0, +)
        }
        return Kennzahlen(
            aufrufe: summe(\.aufrufe),
            kommentare: summe(\.kommentare),
            likes: summe(\.likes),
            durchschnittDauerMs: antwort.kurve.flatMap { Zahlen.durchschnittDauerMs($0) })
    }

    /// Mittlerer Anteil × Dauer in ganzen ms (halb aufwärts); nil ohne Punkte oder ohne Dauer.
    public static func durchschnittDauerMs(_ kurve: ZuschauerKurve) -> Int? {
        guard !kurve.punkte.isEmpty, kurve.dauerMs > 0 else { return nil }
        let summe = kurve.punkte.reduce(0) { $0 + max(0, $1.anteilPromille) }
        let nenner = kurve.punkte.count * 1000
        return (2 * kurve.dauerMs * summe + nenner) / (2 * nenner)
    }
}
