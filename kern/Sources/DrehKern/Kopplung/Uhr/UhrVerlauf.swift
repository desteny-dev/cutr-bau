import Foundation

/// Alle Uhren-Messungen eines Kamera-Geräts über den Dreh, und was daraus folgt.
///
/// Keine Zustände: Kommen Messungen dazu (auch nachträglich, in beliebiger Reihenfolge),
/// ergibt dieselbe Rechnung die neuen Werte.
///
/// Regeln:
/// - Ungültige Messungen zählen nicht. Die gültigen werden nach Zeit geordnet und in Gruppen zu je 8 geteilt
///   (die letzte Gruppe darf kleiner sein). Aus jeder Gruppe wird die Messung mit der kleinsten Laufzeit
///   Stützpunkt (gleiche Laufzeit: die frühere).
/// - Versatz zwischen zwei Stützpunkten: geradlinig. Vor dem ersten und nach dem letzten: der Versatz
///   dieses Stützpunkts (ohne Steigung; Grund in `berichte/BERICHT_S02.md`).
/// - Genauigkeit an einer Stelle: am Rand die des nächsten Stützpunkts, zwischen zwei Stützpunkten
///   deren Genauigkeit nach Abstand gewichtet (aufgerundet); dazu 1 ms je angefangene 20 s Abstand
///   zum nächsten Stützpunkt. Ohne Stützpunkt: nicht gemessen (`nil`).
public struct UhrVerlauf: Hashable, Sendable {
    public static let gruppe = 8

    public private(set) var messungen: [UhrMessung]
    /// Die Stützpunkte, nach Zeit geordnet.
    public private(set) var stuetzpunkte: [UhrStuetzpunkt]

    public init(_ messungen: [UhrMessung] = []) {
        self.messungen = messungen
        self.stuetzpunkte = UhrVerlauf.stuetzpunkte(aus: messungen)
    }

    /// Derselbe Verlauf mit weiteren Messungen (auch nachgetragene).
    public func mit(_ weitere: [UhrMessung]) -> UhrVerlauf {
        UhrVerlauf(messungen + weitere)
    }

    public var istGemessen: Bool { !stuetzpunkte.isEmpty }

    static func stuetzpunkte(aus messungen: [UhrMessung]) -> [UhrStuetzpunkt] {
        let gueltige = messungen.enumerated()
            .filter { $0.element.gueltig }
            .sorted { ($0.element.zeitMs, $0.element.t0, $0.offset) < ($1.element.zeitMs, $1.element.t0, $1.offset) }
            .map(\.element)
        var punkte: [UhrStuetzpunkt] = []
        var start = 0
        while start < gueltige.count {
            let ende = min(start + gruppe, gueltige.count)
            var beste = gueltige[start]
            for m in gueltige[start..<ende] where m.laufzeitMs < beste.laufzeitMs { beste = m }
            let punkt = UhrStuetzpunkt(beste)
            // Zwei Stützpunkte zur selben Zeit: der genauere bleibt.
            if let letzter = punkte.last, letzter.zeitMs == punkt.zeitMs {
                if punkt.genauigkeitMs < letzter.genauigkeitMs { punkte[punkte.count - 1] = punkt }
            } else {
                punkte.append(punkt)
            }
            start = ende
        }
        return punkte
    }

    // MARK: Versatz und Umrechnen

    /// Versatz (Geräte-Uhr − Regie-Uhr) zur Regie-Zeit, ungerundet. `nil` ohne Stützpunkt.
    func versatzGenau(regieMs: Double) -> Double? {
        guard let erster = stuetzpunkte.first, let letzter = stuetzpunkte.last else { return nil }
        if regieMs <= Double(erster.zeitMs) { return Double(erster.versatzMs) }
        if regieMs >= Double(letzter.zeitMs) { return Double(letzter.versatzMs) }
        let i = abschnitt(regieMs)
        let a = stuetzpunkte[i], b = stuetzpunkte[i + 1]
        let anteil = (regieMs - Double(a.zeitMs)) / Double(b.zeitMs - a.zeitMs)
        return Double(a.versatzMs) + Double(b.versatzMs - a.versatzMs) * anteil
    }

    /// Index i mit stuetzpunkte[i].zeit ≤ regieMs ≤ stuetzpunkte[i+1].zeit (nur innen aufrufen).
    private func abschnitt(_ regieMs: Double) -> Int {
        var unten = 0, oben = stuetzpunkte.count - 1
        while oben - unten > 1 {
            let mitte = (unten + oben) / 2
            if Double(stuetzpunkte[mitte].zeitMs) <= regieMs { unten = mitte } else { oben = mitte }
        }
        return unten
    }

    /// Geräte-Uhr zur Regie-Zeit, ungerundet.
    func geraeteZeitGenau(regieMs: Double) -> Double? {
        versatzGenau(regieMs: regieMs).map { regieMs + $0 }
    }

    /// Regie-Zeit zur Geräte-Uhr, ungerundet: genaue Umkehrung von `geraeteZeitGenau`.
    func regieZeitGenau(geraetMs: Double) -> Double? {
        guard let erster = stuetzpunkte.first, let letzter = stuetzpunkte.last else { return nil }
        func k(_ p: UhrStuetzpunkt) -> Double { Double(p.zeitMs + p.versatzMs) }
        if geraetMs <= k(erster) { return geraetMs - Double(erster.versatzMs) }
        if geraetMs >= k(letzter) { return geraetMs - Double(letzter.versatzMs) }
        // Abschnitt nach der Geräte-Uhr suchen (steigt mit der Regie-Zeit, solange die Uhren laufen).
        var unten = 0, oben = stuetzpunkte.count - 1
        while oben - unten > 1 {
            let mitte = (unten + oben) / 2
            if k(stuetzpunkte[mitte]) <= geraetMs { unten = mitte } else { oben = mitte }
        }
        let a = stuetzpunkte[unten], b = stuetzpunkte[oben]
        let breite = k(b) - k(a)
        guard breite > 0 else { return geraetMs - Double(a.versatzMs) }
        return Double(a.zeitMs) + (geraetMs - k(a)) * Double(b.zeitMs - a.zeitMs) / breite
    }

    /// Versatz zur Regie-Zeit in ganzen ms. `nil` = nicht gemessen.
    public func versatz(regieMs: Int) -> Int? {
        versatzGenau(regieMs: Double(regieMs)).map(UhrRechnung.halbAuf)
    }

    /// Zeit des Kamera-Geräts → Regie-Zeit. `nil` = nicht gemessen.
    public func regieZeit(geraetMs: Int) -> Int? {
        regieZeitGenau(geraetMs: Double(geraetMs)).map(UhrRechnung.halbAuf)
    }

    /// Regie-Zeit → Zeit des Kamera-Geräts. `nil` = nicht gemessen.
    public func geraeteZeit(regieMs: Int) -> Int? {
        geraeteZeitGenau(regieMs: Double(regieMs)).map(UhrRechnung.halbAuf)
    }

    // MARK: Genauigkeit

    /// Wie genau der Versatz an dieser Stelle der Regie-Uhr bekannt ist (ms). `nil` = nicht gemessen.
    public func genauigkeit(regieMs: Int) -> Int? {
        guard let erster = stuetzpunkte.first, let letzter = stuetzpunkte.last else { return nil }
        if regieMs <= erster.zeitMs {
            return erster.genauigkeitMs + UhrRechnung.abstandZuschlag(erster.zeitMs - regieMs)
        }
        if regieMs >= letzter.zeitMs {
            return letzter.genauigkeitMs + UhrRechnung.abstandZuschlag(regieMs - letzter.zeitMs)
        }
        let i = abschnitt(Double(regieMs))
        let a = stuetzpunkte[i], b = stuetzpunkte[i + 1]
        let breite = b.zeitMs - a.zeitMs
        let gewichtet = UhrRechnung.aufgerundet(
            a.genauigkeitMs * (b.zeitMs - regieMs) + b.genauigkeitMs * (regieMs - a.zeitMs),
            geteiltDurch: breite)
        return gewichtet + UhrRechnung.abstandZuschlag(min(regieMs - a.zeitMs, b.zeitMs - regieMs))
    }

    /// Uhr des Geräts jetzt (für „Bereit“ und die Anzeige im Dreh). `nil` = nicht gemessen.
    public func stand(regieJetztMs: Int) -> UhrStand? {
        guard let versatz = versatz(regieMs: regieJetztMs),
              let genauigkeit = genauigkeit(regieMs: regieJetztMs) else { return nil }
        return UhrStand(versatzMs: versatz, genauigkeitMs: genauigkeit)
    }
}
