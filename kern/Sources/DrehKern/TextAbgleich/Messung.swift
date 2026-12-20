import Foundation

/// Eine Probe für den Abgleich: Teile, gehörte Wörter, Knöpfe und (bei erfundenen Proben) die Wahrheit.
/// Dateien `beispiele/stimme/*.probe` (JSON). Zeiten in ms ab Start des Drehs.
public struct Probe: Codable, Hashable, Sendable {
    public struct Teil: Codable, Hashable, Sendable {
        public var teilId: Kennung
        public var nummer: Int
        public var art: TeilArt
        /// Ein Eintrag je Satz; leer = ohne Text.
        public var text: [String]
        public var festeDauerMs: Int?

        public init(teilId: Kennung, nummer: Int, art: TeilArt, text: [String], festeDauerMs: Int? = nil) {
            self.teilId = teilId
            self.nummer = nummer
            self.art = art
            self.text = text
            self.festeDauerMs = festeDauerMs
        }

        enum CodingKeys: String, CodingKey {
            case teilId = "teil_id", nummer, art, text
            case festeDauerMs = "feste_dauer_ms"
        }
    }

    /// Wo ein Satz wirklich gesprochen wurde (Teil und Satz ab 0).
    public struct Satz: Codable, Hashable, Sendable {
        public var teil: Int
        public var satz: Int
        public var vonMs: Int
        public var bisMs: Int
        enum CodingKeys: String, CodingKey { case teil, satz, vonMs = "von_ms", bisMs = "bis_ms" }
    }

    /// Ein absichtlicher Neustart (Zeit = erstes Wort des neuen Anlaufs).
    public struct NeustartSoll: Codable, Hashable, Sendable {
        public var teil: Int
        public var satz: Int
        public var zeitMs: Int
        enum CodingKeys: String, CodingKey { case teil, satz, zeitMs = "zeit_ms" }
    }

    public struct Spanne: Codable, Hashable, Sendable {
        public var vonMs: Int
        public var bisMs: Int
        enum CodingKeys: String, CodingKey { case vonMs = "von_ms", bisMs = "bis_ms" }
    }

    public struct TakeSoll: Codable, Hashable, Sendable {
        public var teil: Int
        public var vonMs: Int
        public var bisMs: Int
        /// Erkennung danach: alle Sätze des Bereichs gesagt (nil = nicht geprüft).
        public var ganz: Bool?
        enum CodingKeys: String, CodingKey { case teil, vonMs = "von_ms", bisMs = "bis_ms", ganz }
    }

    /// Erkennung danach: ein Prüf-Stück, wie es sein soll (Vorschlag als Teile ab 0, Reihenfolge egal).
    public struct PruefSoll: Codable, Hashable, Sendable {
        public var vonMs: Int
        public var bisMs: Int
        public var grund: PruefGrund
        public var vorschlag: [Int]
        enum CodingKeys: String, CodingKey { case vonMs = "von_ms", bisMs = "bis_ms", grund, vorschlag }
    }

    public struct Wahrheit: Codable, Hashable, Sendable {
        public var saetze: [Satz]
        public var neustarts: [NeustartSoll]
        /// Freies Reden, lange Pausen: dort zählt „verloren“ als richtig.
        public var frei: [Spanne]
        public var takes: [TakeSoll]
        /// Erkennung danach (Dreh-Art `dynamisch`): die Prüf-Stücke; nil bei den anderen Proben.
        public var pruefen: [PruefSoll]? = nil
        /// Frei (Auftrag DA18): die Stücke, die „Nochmal“ auslässt (gerechnete Auslassung); nil = nicht geprüft.
        public var auslassungen: [Spanne]? = nil
    }

    public var name: String
    /// Was die Probe prüft (ein Satz).
    public var prueft: String
    public var sprache: String
    public var art: DrehArt
    public var teile: [Teil]
    public var woerter: [Wort]
    public var ereignisse: [Ereignis]
    /// nil = keine erfundene Wahrheit (echte Aufnahme); dann misst der Abgleich im Nachhinein.
    public var wahrheit: Wahrheit?

    public var teilTexte: [TeilText] {
        teile.map { t in
            TeilText(teilId: t.teilId, nummer: t.nummer,
                     saetze: PlanRechnung.wirdGesprochen(art: t.art, text: t.text) ? t.text : [],
                     festeDauerMs: t.festeDauerMs)
        }
    }

    public static func lesen(_ daten: Data) throws -> Probe {
        try Kodierung.lesen(Probe.self, aus: daten)
    }
}

/// Ergebnis einer Messung.
public struct MessErgebnis: Hashable, Sendable {
    public var name: String
    public var dauerMs = 0
    /// Zeitpunkte (alle 100 ms) mit bekannter Wahrheit.
    public var proben = 0
    /// Davon Stelle richtig (±1 Satz; in freien Stellen auch „verloren“).
    public var richtig = 0
    /// Davon „Stelle verloren“.
    public var verloren = 0
    public var neustartsSoll = 0
    public var neustartsErkannt = 0
    public var neustartsFalsch = 0
    public var takesSoll = 0
    public var takesRichtig = 0
    /// Nochmal-Knöpfe und wie viele davon die Stimme als Neustart erkannt hat (−2 s … +10 s).
    public var knopfNochmal = 0
    public var knopfNochmalErkannt = 0
    /// Wahrheit aus dem Abgleich im Nachhinein (echte Aufnahme ohne erfundene Wahrheit).
    public var nachhinein = false
    /// Erkennung danach (Probe mit Dreh-Art `dynamisch`): Takes und Prüf-Stücke statt der Stelle (`takesSoll`/`takesRichtig`
    /// zählen dann die Takes der Erkennung). Zählt nicht in `gesamt`, sondern in `gesamtErkennung`.
    public var erkennung = false
    public var takesIst = 0
    public var pruefSoll = 0
    public var pruefRichtig = 0
    public var pruefIst = 0
    /// Frei (Auftrag DA18): gerechnete Auslassungen nach „Nochmal“.
    public var auslassSoll = 0
    public var auslassRichtig = 0
    public var auslassIst = 0
    /// Was nicht passt (fehlt / zu viel), je eine Zeile.
    public var abweichungen: [String] = []

    public var anteilRichtig: Double { proben == 0 ? 0 : Double(richtig) / Double(proben) }
    public var anteilVerloren: Double { proben == 0 ? 0 : Double(verloren) / Double(proben) }
    public var neustartsVerpasst: Int { neustartsSoll - neustartsErkannt }
    public var falscheJe10Min: Double { dauerMs == 0 ? 0 : Double(neustartsFalsch) / (Double(dauerMs) / 600_000) }
    /// Erkennung danach: jeder Take und jedes Prüf-Stück wie in der Wahrheit, nichts zu viel.
    public var trifft: Bool {
        takesRichtig == takesSoll && takesIst == takesSoll && pruefRichtig == pruefSoll && pruefIst == pruefSoll
            && auslassRichtig == auslassSoll && auslassIst == auslassSoll
    }

    public init(name: String) { self.name = name }

    /// Alle Ergebnisse zusammen (Anteile nach Zeit gewichtet), ohne die Erkennung danach.
    public static func gesamt(_ alle: [MessErgebnis]) -> MessErgebnis {
        var g = MessErgebnis(name: "Gesamt")
        for e in alle where !e.erkennung {
            g.dauerMs += e.dauerMs
            g.proben += e.proben
            g.richtig += e.richtig
            g.verloren += e.verloren
            g.neustartsSoll += e.neustartsSoll
            g.neustartsErkannt += e.neustartsErkannt
            g.neustartsFalsch += e.neustartsFalsch
            g.takesSoll += e.takesSoll
            g.takesRichtig += e.takesRichtig
            g.knopfNochmal += e.knopfNochmal
            g.knopfNochmalErkannt += e.knopfNochmalErkannt
            g.nachhinein = g.nachhinein || e.nachhinein
        }
        return g
    }

    /// Die Ergebnisse der Erkennung danach zusammen.
    public static func gesamtErkennung(_ alle: [MessErgebnis]) -> MessErgebnis {
        var g = MessErgebnis(name: "Gesamt")
        g.erkennung = true
        for e in alle where e.erkennung {
            g.dauerMs += e.dauerMs
            g.takesSoll += e.takesSoll
            g.takesRichtig += e.takesRichtig
            g.takesIst += e.takesIst
            g.pruefSoll += e.pruefSoll
            g.pruefRichtig += e.pruefRichtig
            g.pruefIst += e.pruefIst
            g.auslassSoll += e.auslassSoll
            g.auslassRichtig += e.auslassRichtig
            g.auslassIst += e.auslassIst
        }
        return g
    }
}

/// Misst den Abgleich an Proben: Anteil der Zeit mit richtiger Stelle (±1 Satz), erkannte und verpasste
/// Neustarts, falsche Neustarts je 10 Minuten, richtig zugeordnete Takes.
public enum Messung {
    /// Abstand der Zeitpunkte.
    public static let schrittMs = 100
    /// Ein erkannter Neustart zählt, wenn er so nahe am wahren liegt.
    public static let neustartFensterMs = 2000
    /// Ziele (Auftrag 10).
    public static let zielRichtig = 0.95
    public static let zielFalscheJe10Min = 1.0

    /// Erkennung danach: Ein Take trifft bei gleichem Teil, beiden Grenzen so nahe und gleichem „ganz“.
    public static let takeToleranzMs = 500
    /// Erkennung danach: Ein Prüf-Stück trifft bei gleichem Grund, gleichem Vorschlag und beiden Grenzen so nahe.
    public static let pruefToleranzMs = 1000

    public static func messen(_ probe: Probe, regeln: AbgleichRegeln = .standard) -> MessErgebnis {
        if probe.art == .dynamisch { return messenErkennung(probe, regeln: regeln) }
        var e = MessErgebnis(name: probe.name)
        let teile = probe.teilTexte
        let woerter = probe.woerter.sorted { $0.vonMs < $1.vonMs }
        guard let erstes = woerter.first, let letztes = woerter.max(by: { $0.bisMs < $1.bisMs }) else { return e }
        let wahrheit = probe.wahrheit ?? nachhineinWahrheit(probe, regeln: regeln)
        e.nachhinein = probe.wahrheit == nil
        e.dauerMs = letztes.bisMs - erstes.vonMs

        // Mitlesen Wort für Wort; nach jedem Wort die Stelle merken.
        var m = Mitlesen(teile: teile, sprache: probe.sprache, regeln: regeln)
        var verlauf: [(bisMs: Int, stelle: StelleImText?, bezugMs: Int)] = []
        for w in woerter {
            _ = m.gehoert(w)
            let a = m.momentaufnahme()
            verlauf.append((w.bisMs, a.stelle, a.bezugMs))
        }

        // Stelle alle 100 ms mit der Wahrheit vergleichen.
        var versatz: [Int] = []
        var summe = 0
        for t in teile { versatz.append(summe); summe += t.saetze.count }
        let saetze = wahrheit.saetze.sorted { $0.vonMs < $1.vonMs }
        var k = -1
        var t = erstes.vonMs
        while t <= letztes.bisMs {
            while k + 1 < verlauf.count && verlauf[k + 1].bisMs <= t { k += 1 }
            defer { t += schrittMs }
            guard k >= 0, let soll = saetze.last(where: { $0.vonMs <= t }) else { continue }
            let frei = wahrheit.frei.contains { $0.vonMs <= t && t <= $0.bisMs }
            e.proben += 1
            let v = verlauf[k]
            if t - v.bezugMs > regeln.verlorenMs || v.stelle == nil {
                e.verloren += 1
                if frei { e.richtig += 1 }
                continue
            }
            let ist = versatz[v.stelle!.teil] + v.stelle!.satz
            if abs(ist - (versatz[soll.teil] + soll.satz)) <= 1 { e.richtig += 1 }
        }

        // Neustarts: je wahrem Neustart höchstens ein erkannter (gleicher Teil und Satz, ±2 s).
        var offen = m.neustarts
        e.neustartsSoll = wahrheit.neustarts.count
        for soll in wahrheit.neustarts {
            if let i = offen.firstIndex(where: {
                $0.teil == soll.teil && $0.satz == soll.satz && abs($0.zeitMs - soll.zeitMs) <= neustartFensterMs
            }) {
                e.neustartsErkannt += 1
                offen.remove(at: i)
            }
        }
        e.neustartsFalsch = offen.count

        // Nochmal-Knöpfe: Hat die Stimme den Neustart auch erkannt?
        let nochmal = probe.ereignisse.filter { $0.art == .takeEnde && $0.urteil == .nochmal }.map { $0.zeitMs }
        e.knopfNochmal = nochmal.count
        e.knopfNochmalErkannt = nochmal.filter { z in
            m.neustarts.contains { $0.zeitMs >= z - neustartFensterMs && $0.zeitMs <= z + 10_000 }
        }.count

        // Takes (nur „In einem durch“): gleicher Teil und mindestens 70 % gemeinsame Zeit.
        if probe.art == .inEinemDurch {
            let ist = Zuordnen.vorschlaege(teile: teile, woerter: woerter, ereignisse: probe.ereignisse,
                                           sprache: probe.sprache, regeln: regeln).vorschlaege
            e.takesSoll = wahrheit.takes.count
            var frei = ist
            for soll in wahrheit.takes {
                if let i = frei.firstIndex(where: { v in
                    let gemeinsam = min(v.bisMs, soll.bisMs) - max(v.vonMs, soll.vonMs)
                    let ganz = max(v.bisMs, soll.bisMs) - min(v.vonMs, soll.vonMs)
                    return v.teil == soll.teil && ganz > 0 && Double(gemeinsam) >= 0.7 * Double(ganz)
                }) {
                    e.takesRichtig += 1
                    frei.remove(at: i)
                }
            }
        }
        return e
    }

    /// Erkennung danach (Auftrag DA03): alle Aufnahmen der Probe auswerten und mit den Takes und Prüf-Stücken der Wahrheit vergleichen.
    static func messenErkennung(_ probe: Probe, regeln: AbgleichRegeln) -> MessErgebnis {
        var e = MessErgebnis(name: probe.name)
        e.erkennung = true
        let teile = probe.teilTexte
        let woerter = probe.woerter.sorted { $0.vonMs < $1.vonMs }
        var takes: [ErkannterTake] = []
        var pruefen: [PruefStueck] = []
        var auslassungen: [GerechneteAuslassung] = []
        var clip = 1
        while let eingang = Erkennung.eingang(bereiche: teile, woerter: woerter, ereignisse: probe.ereignisse, clip: clip,
                                              sprache: probe.sprache) {
            let ergebnis = Erkennung.erkennen(eingang, regeln: regeln)
            takes += ergebnis.takes
            pruefen += ergebnis.pruefen
            auslassungen += Erkennung.nochmalAuslassungen(eingang, takes: ergebnis.takes)
            e.dauerMs += eingang.aufnahme.endeMs - eingang.aufnahme.startMs
            clip += 1
        }
        let index = Dictionary(teile.enumerated().map { ($1.teilId, $0) }, uniquingKeysWith: { a, _ in a })
        let wahrheit = probe.wahrheit ?? Probe.Wahrheit(saetze: [], neustarts: [], frei: [], takes: [])
        func zeit(_ von: Int, _ bis: Int) -> String { "\(von)–\(bis)" }

        var offen = takes
        e.takesSoll = wahrheit.takes.count
        e.takesIst = takes.count
        for soll in wahrheit.takes {
            if let i = offen.firstIndex(where: { t in
                index[t.bereichId] == soll.teil && abs(t.vonMs - soll.vonMs) <= takeToleranzMs
                    && abs(t.bisMs - soll.bisMs) <= takeToleranzMs && (soll.ganz == nil || t.ganz == soll.ganz)
            }) {
                e.takesRichtig += 1
                offen.remove(at: i)
            } else {
                e.abweichungen.append("fehlt Take Teil \(soll.teil) \(zeit(soll.vonMs, soll.bisMs))"
                    + (soll.ganz.map { $0 ? " ganz" : " nicht ganz" } ?? ""))
            }
        }
        for t in offen {
            e.abweichungen.append("zu viel Take Teil \(index[t.bereichId] ?? -1) \(zeit(t.vonMs, t.bisMs))"
                + (t.ganz.map { $0 ? " ganz" : " nicht ganz" } ?? ""))
        }

        var offenePruef = pruefen
        let pruefSoll = wahrheit.pruefen ?? []
        e.pruefSoll = pruefSoll.count
        e.pruefIst = pruefen.count
        for soll in pruefSoll {
            if let i = offenePruef.firstIndex(where: { p in
                p.grund == soll.grund && Set(p.vorschlag.compactMap { index[$0] }) == Set(soll.vorschlag)
                    && abs(p.vonMs - soll.vonMs) <= pruefToleranzMs && abs(p.bisMs - soll.bisMs) <= pruefToleranzMs
            }) {
                e.pruefRichtig += 1
                offenePruef.remove(at: i)
            } else {
                e.abweichungen.append("fehlt Prüf-Stück \(soll.grund.rawValue) \(soll.vorschlag) \(zeit(soll.vonMs, soll.bisMs))")
            }
        }
        for p in offenePruef {
            let vorschlag = p.vorschlag.map { index[$0] ?? -1 }
            e.abweichungen.append("zu viel Prüf-Stück \(p.grund.rawValue) \(vorschlag) \(zeit(p.vonMs, p.bisMs))")
        }

        // Gerechnete Auslassungen nur, wenn die Wahrheit sie nennt (sonst nicht geprüft).
        if let auslassSoll = wahrheit.auslassungen {
            var offeneAus = auslassungen
            e.auslassSoll = auslassSoll.count
            e.auslassIst = auslassungen.count
            for soll in auslassSoll {
                if let i = offeneAus.firstIndex(where: { a in
                    abs(a.vonMs - soll.vonMs) <= takeToleranzMs && abs(a.bisMs - soll.bisMs) <= takeToleranzMs
                }) {
                    e.auslassRichtig += 1
                    offeneAus.remove(at: i)
                } else {
                    e.abweichungen.append("fehlt Auslassung \(zeit(soll.vonMs, soll.bisMs))")
                }
            }
            for a in offeneAus { e.abweichungen.append("zu viel Auslassung \(zeit(a.vonMs, a.bisMs))") }
        }
        return e
    }

    /// Wahrheit aus dem Abgleich im Nachhinein (für echte Aufnahmen; kein unabhängiger Beweis).
    static func nachhineinWahrheit(_ probe: Probe, regeln: AbgleichRegeln) -> Probe.Wahrheit {
        let teile = probe.teilTexte
        let folge = TextFolge(teile: teile, sprache: probe.sprache)
        let woerter = probe.woerter.sorted { $0.vonMs < $1.vonMs }
        let weg = Nachhinein.weg(folge: folge, woerter: woerter, regeln: regeln)
        var saetze: [Probe.Satz] = []
        for w in weg {
            guard let i = w.marke else { continue }
            let mk = folge.marken[i]
            if let l = saetze.last, l.teil == mk.teil, l.satz == mk.satz {
                saetze[saetze.count - 1].bisMs = w.gehoert.bisMs
            } else {
                saetze.append(Probe.Satz(teil: mk.teil, satz: mk.satz, vonMs: w.gehoert.vonMs, bisMs: w.gehoert.bisMs))
            }
        }
        let z = Zuordnen.vorschlaege(teile: teile, woerter: woerter, ereignisse: probe.ereignisse,
                                     sprache: probe.sprache, regeln: regeln)
        return Probe.Wahrheit(
            saetze: saetze,
            neustarts: z.neustarts.map { Probe.NeustartSoll(teil: $0.teil, satz: $0.satz, zeitMs: $0.zeitMs) },
            frei: [],
            takes: [])
    }

    /// Ein Durchgang einer echten Aufnahme (T1): Text, Transkript (Clip-Zeit) und Ereignisse.
    /// Jeder Absatz des Texts (Leerzeile) ist ein Teil; Sätze nach . ! ?
    public static func durchgang(name: String, text: String, transkript: Transkript, ereignisse: [Ereignis]) -> Probe {
        let absaetze = Zeilen.absaetze(text)
        let teile = absaetze.enumerated().map { i, a in
            Probe.Teil(teilId: Kennung(), nummer: i + 1, art: .sprechen, text: Normalisieren.saetze(a))
        }
        // Clip-Zeit → Dreh-Zeit: Beginn der ersten Aufnahme.
        let beginn = TakeAbleitung.nachZeit(ereignisse).first { $0.art == .aufnahmeStart }?.zeitMs ?? 0
        let woerter = transkript.woerter.map { Wort(wort: $0.wort, vonMs: $0.vonMs + beginn, bisMs: $0.bisMs + beginn) }
        return Probe(name: name, prueft: "echte Aufnahme", sprache: transkript.sprache, art: .teilFuerTeil,
                     teile: teile, woerter: woerter, ereignisse: ereignisse, wahrheit: nil)
    }

    // MARK: - Tabelle

    /// Die Ergebnisse als Markdown-Tabelle, mit Gesamt-Zeile und Zielen.
    public static func tabelle(_ alle: [MessErgebnis]) -> String {
        func prozent(_ x: Double) -> String { String(format: "%.1f %%", x * 100) }
        func zeile(_ e: MessErgebnis) -> String {
            let takes = e.takesSoll > 0 ? "\(e.takesRichtig)/\(e.takesSoll)" : "–"
            let knopf = e.knopfNochmal > 0 ? "\(e.knopfNochmalErkannt)/\(e.knopfNochmal)" : "–"
            return "| \(e.name) | \(DauerText.uhr(ms: e.dauerMs)) | \(prozent(e.anteilRichtig)) | \(prozent(e.anteilVerloren)) | "
                + "\(e.neustartsErkannt)/\(e.neustartsSoll) | \(e.neustartsVerpasst) | \(e.neustartsFalsch) | "
                + String(format: "%.2f", e.falscheJe10Min) + " | \(takes) | \(knopf) |"
        }
        let erkennung = alle.filter { $0.erkennung }
        let stelle = alle.filter { !$0.erkennung }
        guard !stelle.isEmpty else { return tabelleErkennung(erkennung) }
        let g = MessErgebnis.gesamt(stelle)
        var zeilen = [
            "| Probe | Dauer | Stelle richtig (±1 Satz) | verloren | Neustarts erkannt | verpasst | falsche | falsche je 10 min | Takes richtig | Nochmal-Knopf erkannt |",
            "|---|---|---|---|---|---|---|---|---|---|",
        ]
        zeilen += stelle.map(zeile)
        zeilen.append(zeile(g).replacingOccurrences(of: "| Gesamt |", with: "| **Gesamt** |"))
        if g.nachhinein {
            zeilen.append("")
            zeilen.append("Wahrheit: Nachhinein-Abgleich (kein unabhängiger Beweis).")
        }
        zeilen.append("")
        let neustartQuote = g.neustartsSoll == 0 ? 1 : Double(g.neustartsErkannt) / Double(g.neustartsSoll)
        zeilen.append("Ziele: Stelle richtig ≥ 95 %: \(g.anteilRichtig >= zielRichtig ? "erreicht" : "verfehlt") (\(prozent(g.anteilRichtig))) · "
            + "Neustarts erkannt: \(prozent(neustartQuote)) · "
            + "falsche Neustarts ≤ 1 je 10 min: \(g.falscheJe10Min <= zielFalscheJe10Min ? "erreicht" : "verfehlt") ("
            + String(format: "%.2f", g.falscheJe10Min) + ")")
        if !erkennung.isEmpty {
            zeilen.append("")
            zeilen.append(tabelleErkennung(erkennung))
        }
        return zeilen.joined(separator: "\n")
    }

    /// Die Tabelle der Erkennung danach (Auftrag DA03), darunter je Probe, was nicht passt.
    static func tabelleErkennung(_ alle: [MessErgebnis]) -> String {
        func zeile(_ e: MessErgebnis, trifft: String) -> String {
            "| \(e.name) | \(DauerText.uhr(ms: e.dauerMs)) | \(e.takesRichtig)/\(e.takesSoll) | \(e.takesIst - e.takesRichtig) | "
                + "\(e.pruefRichtig)/\(e.pruefSoll) | \(e.pruefIst - e.pruefRichtig) | \(trifft) |"
        }
        var zeilen = [
            "Erkennung danach (Takes ±\(takeToleranzMs) ms, Prüf-Stücke ±\(pruefToleranzMs) ms):",
            "",
            "| Probe | Dauer | Takes richtig | Takes zu viel | Prüf-Stücke richtig | Prüf-Stücke zu viel | trifft |",
            "|---|---|---|---|---|---|---|",
        ]
        zeilen += alle.map { zeile($0, trifft: $0.trifft ? "ja" : "nein") }
        let g = MessErgebnis.gesamtErkennung(alle)
        let treffer = alle.filter { $0.trifft }.count
        zeilen.append(zeile(g, trifft: "\(treffer)/\(alle.count)").replacingOccurrences(of: "| Gesamt |", with: "| **Gesamt** |"))
        if g.auslassSoll > 0 || g.auslassIst > 0 {
            zeilen.append("")
            zeilen.append("Gerechnete Auslassungen nach „Nochmal“ (Frei, ±\(takeToleranzMs) ms): \(g.auslassRichtig)/\(g.auslassSoll) richtig, "
                + "\(g.auslassIst - g.auslassRichtig) zu viel")
        }
        let falsch = alle.filter { !$0.abweichungen.isEmpty }
        if !falsch.isEmpty {
            zeilen.append("")
            for e in falsch { zeilen.append("- \(e.name): " + e.abweichungen.joined(separator: "; ")) }
        }
        return zeilen.joined(separator: "\n")
    }
}

extension Mitlesen {
    /// Stelle (ohne „verloren“) und Zeit des letzten passenden Worts, für die Messung.
    func momentaufnahme() -> (stelle: StelleImText?, bezugMs: Int) {
        let s = abgleicher.bester
        let spur = abgleicher.spuren[s]
        return (stelleImText(zustand: s, treffer: spur.treffer), spur.letzterTrefferMs ?? beginnMs ?? 0)
    }
}
