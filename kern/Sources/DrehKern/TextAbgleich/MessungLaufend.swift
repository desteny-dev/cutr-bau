import Foundation

/// Erkennung laufend an einer Probe (Auftrag DA04): alle Aufnahmen Wort für Wort nachgespielt, mit End-Durchgang.
public struct LaufMessung: Hashable, Sendable {
    public var name: String
    public var aufnahmen = 0
    public var woerter = 0
    /// Wie oft das offene Ende gerechnet wurde.
    public var rechnungen = 0
    public var festeTakes = 0
    public var takesEnde = 0
    /// Was der End-Durchgang anders zuordnet als die feste laufende Rechnung (Ziel: keine).
    public var abweichungen: [String] = []
    /// Größter Abstand einer Grenze zwischen festem Take und seinem Take im Ende, in ms.
    public var groessteVerschiebungMs = 0
    /// Aufnahmen, deren End-Durchgang nicht dasselbe ergibt wie die Erkennung danach (Ziel: 0).
    public var endeAnders = 0
    /// Rechenzeit aller Eingaben (Wörter, Tipps, Uhr) zusammen, ohne End-Durchgang.
    public var zeitGesamt: Duration = .zero
    /// Längste einzelne Eingabe (mit der Rechnung, die sie auslöste).
    public var zeitHoechst: Duration = .zero
    /// Längster End-Durchgang einer Aufnahme.
    public var zeitEnde: Duration = .zero

    public init(name: String) {
        self.name = name
    }

    /// Mittlere Rechenzeit je Wort in ms (alle Eingaben geteilt durch die Wörter).
    public var msJeWort: Double { woerter == 0 ? 0 : Messung.ms(zeitGesamt) / Double(woerter) }
}

extension Messung {
    /// Ziel (Auftrag DA04): Rechenzeit je Wort unter so vielen ms auf dem PC.
    public static let zielMsJeWort = 5.0

    /// Spielt jede Aufnahme der Probe nach (`LaufendeErkennung.eingaben`), misst die Zeit je Eingabe und vergleicht am Ende:
    /// feste Takes mit dem End-Durchgang (`abweichungen`) und den End-Durchgang mit der Erkennung danach.
    public static func messenLaufend(_ probe: Probe, regeln: AbgleichRegeln = .standard) -> LaufMessung {
        var m = LaufMessung(name: probe.name)
        let uhr = ContinuousClock()
        var clip = 1
        while let e = Erkennung.eingang(bereiche: probe.teilTexte, woerter: probe.woerter, ereignisse: probe.ereignisse,
                                        clip: clip, sprache: probe.sprache) {
            var laufend = LaufendeErkennung(e, regeln: regeln)
            for x in LaufendeErkennung.eingaben(e) {
                let anfang = uhr.now
                laufend.anwenden(x)
                let dauer = uhr.now - anfang
                m.zeitGesamt += dauer
                m.zeitHoechst = max(m.zeitHoechst, dauer)
            }
            let anfang = uhr.now
            let ende = laufend.ende(endeMs: e.aufnahme.endeMs)
            m.zeitEnde = max(m.zeitEnde, uhr.now - anfang)

            m.aufnahmen += 1
            m.woerter += e.woerter.count
            m.rechnungen += laufend.rechnungen
            let feste = laufend.stand.takes.filter { $0.fest }.map { $0.take }
            m.festeTakes += feste.count
            for f in feste {
                guard let t = ende.takes.first(where: { $0.takeId == f.takeId }) else { continue }
                m.groessteVerschiebungMs = max(m.groessteVerschiebungMs, abs(t.vonMs - f.vonMs), abs(t.bisMs - f.bisMs))
            }
            m.takesEnde += ende.takes.count
            m.abweichungen += laufend.abweichungen(zu: ende).map { "Aufnahme \(clip): \($0)" }
            if ohneKennungen(ende) != ohneKennungen(Erkennung.erkennen(e, regeln: regeln)) { m.endeAnders += 1 }
            clip += 1
        }
        return m
    }

    /// Takes und Prüf-Stücke ohne ihre (zufälligen) Kennungen, zum Vergleichen.
    static func ohneKennungen(_ t: TakesErkannt) -> TakesErkannt {
        var u = t
        for i in u.takes.indices { u.takes[i].takeId = u.takes[i].bereichId }
        let null = Kennung(text: "00000000-0000-4000-8000-000000000000")
        for i in u.pruefen.indices { u.pruefen[i].pruefId = null ?? u.pruefen[i].pruefId }
        return u
    }

    static func ms(_ d: Duration) -> Double {
        Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    /// Die Tabelle der laufenden Erkennung, mit Gesamt-Zeile, Ziel und darunter je Probe, was abweicht.
    public static func tabelleLaufend(_ alle: [LaufMessung]) -> String {
        func zahl(_ x: Double) -> String { String(format: "%.2f", x).replacingOccurrences(of: ".", with: ",") }
        func zeile(_ m: LaufMessung) -> String {
            let zahlen: [Int] = [m.aufnahmen, m.woerter, m.rechnungen, m.festeTakes, m.takesEnde, m.abweichungen.count,
                                 m.groessteVerschiebungMs, m.endeAnders]
            let zeiten: [Double] = [m.msJeWort, ms(m.zeitHoechst), ms(m.zeitEnde)]
            var zellen: [String] = [m.name]
            zellen += zahlen.map { String($0) }
            zellen += zeiten.map { zahl($0) }
            return "| " + zellen.joined(separator: " | ") + " |"
        }
        var g = LaufMessung(name: "**Gesamt**")
        for m in alle {
            g.aufnahmen += m.aufnahmen
            g.woerter += m.woerter
            g.rechnungen += m.rechnungen
            g.festeTakes += m.festeTakes
            g.takesEnde += m.takesEnde
            g.abweichungen += m.abweichungen
            g.endeAnders += m.endeAnders
            g.groessteVerschiebungMs = max(g.groessteVerschiebungMs, m.groessteVerschiebungMs)
            g.zeitGesamt += m.zeitGesamt
            g.zeitHoechst = max(g.zeitHoechst, m.zeitHoechst)
            g.zeitEnde = max(g.zeitEnde, m.zeitEnde)
        }
        var zeilen = [
            "Erkennung laufend (fest nach \(LaufendeErkennung.festNachMs / 1000) s, gleich bei ±\(LaufendeErkennung.gleichToleranzMs) ms):",
            "",
            "| Probe | Aufnahmen | Wörter | Rechnungen | feste Takes | Takes im Ende | Abweichungen | größte Verschiebung (ms) | Ende ≠ danach | ms je Wort | längste Eingabe (ms) | End-Durchgang (ms) |",
            "|---|---|---|---|---|---|---|---|---|---|---|---|",
        ]
        zeilen += alle.map(zeile)
        zeilen.append(zeile(g))
        zeilen.append("")
        zeilen.append("Ziel: keine Abweichung: \(g.abweichungen.isEmpty && g.endeAnders == 0 ? "erreicht" : "verfehlt") · "
            + "unter \(zahl(zielMsJeWort)) ms je Wort: \(g.msJeWort < zielMsJeWort ? "erreicht" : "verfehlt") (\(zahl(g.msJeWort)))")
        for m in alle where !m.abweichungen.isEmpty {
            zeilen.append("- \(m.name): " + m.abweichungen.joined(separator: "; "))
        }
        return zeilen.joined(separator: "\n")
    }
}
