import Foundation

// Auftrag DA14: was die Seiten Take-Bibliothek, Take-Vorschau, „Bitte prüfen“ und die Bewertung zusätzlich brauchen (Konzept DA 4.4–4.7, 4.11).
// Die Ansichten selbst (`bibliothek`, `vorschau`, `pruefListe`) und die Fabriken der Tipps stehen in `TakeLage` (DA09). Hier kommt dazu:
// - welcher Take für einen Bereich „benutzt“ wird und warum („Take 3 · Empfehlung“, „Take 2 · deine Wahl“), die Empfehlung bleibt sichtbar,
// - Empfehlung (◇, Regel) und deine Bewertung (◆) je Take getrennt, mit der Dreier-Wahl,
// - die Regel-Empfehlung selbst (gut / teils gut / schlecht aus dem, was der Take deckt),
// - Maße für die Griffe (Anteil ↔ Zeit), die Stelle zum Abspielen und das Rückgängig der Tipps (5 s),
// - ein erfundenes Beispiel für die Bilder.
// Die Oberfläche rechnet nichts.

/// Wie ein „benutzter“ Take dazu kam.
public enum TakeMarke: String, Hashable, Sendable, CaseIterable {
    /// Die Regel der App hat ihn gewählt (der letzte ganze Take …).
    case empfehlung
    /// Du hast ihn als Bester Take gewählt.
    case deineWahl = "deine_wahl"

    public var wort: String {
        switch self {
        case .empfehlung: return "Empfehlung"
        case .deineWahl: return "deine Wahl"
        }
    }
}

/// Welcher Take für einen Bereich benutzt wird und welcher empfohlen ist (Konzept DA 4.4: „Take 3 · Empfehlung“).
public struct BereichsWahl: Hashable, Sendable {
    public var bereichId: Kennung
    /// Der Take, der gilt; nil, wenn es keinen gibt oder der Bereich aus mehreren Takes zusammengesetzt wird.
    public var giltTakeId: Kennung?
    public var giltNummer: Int?
    public var grund: GiltGrund
    /// Der Take, den die Regel ohne deine Wahl nähme (bleibt sichtbar, auch wenn du einen anderen gewählt hast).
    public var empfohlenTakeId: Kennung?
    public var empfohlenNummer: Int?

    public var marke: TakeMarke? { giltTakeId == nil ? nil : (grund == .vonHand ? .deineWahl : .empfehlung) }

    /// „Take 2 · deine Wahl“, „Take 3 · Empfehlung“; nil ohne Take.
    public var giltText: String? {
        guard let n = giltNummer, let m = marke else { return nil }
        return "Take " + String(n) + " \u{00B7} " + m.wort
    }

    /// „Empfehlung: Take 3“, wenn du einen anderen gewählt hast; sonst nil (dann sagt `giltText` alles).
    public var empfehlungText: String? {
        guard let n = empfohlenNummer, empfohlenTakeId != giltTakeId else { return nil }
        return "Empfehlung: Take " + String(n)
    }
}

/// Ein Platz der Dreier-Wahl (gut · teils gut · schlecht).
public struct BewertungsPlatz: Hashable, Sendable, Identifiable {
    public var wert: AufnahmeBewertung
    public var text: String
    /// ◇ Das ist der Wert der Empfehlung.
    public var empfohlen: Bool
    /// ◆ Das ist deine Bewertung.
    public var gewaehlt: Bool

    public var id: String { wert.rawValue }
}

/// Alles, was die Seiten zu einem Take zeigen: benutzt oder nicht, Empfehlung und deine Bewertung getrennt.
public struct TakeBlick: Hashable, Sendable {
    public var takeId: Kennung
    public var bereichId: Kennung
    public var nummer: Int
    /// „Take 3“.
    public var titel: String
    /// Dieser Take wird benutzt.
    public var gilt: Bool
    /// Nur wenn er gilt: warum.
    public var marke: TakeMarke?
    /// Der Bereich nimmt von selbst diesen Take (Empfehlung), auch wenn du einen anderen gewählt hast.
    public var empfohlen: Bool
    /// ◇ Die Empfehlung (gespeichert von der KI, sonst die Regel); nil nur, wenn der Take nicht zu bewerten ist.
    public var empfehlung: TakeBewertung?
    /// ◆ Deine Bewertung; nil, solange du nichts gesagt hast.
    public var nutzer: TakeBewertung?
    /// Was zählt: deine Bewertung, sonst die Empfehlung.
    public var wirksam: TakeBewertung? { nutzer ?? empfehlung }
    /// „Take 3 · Empfehlung“ / „Take 2 · deine Wahl“, wenn er gilt; sonst nur „Take 3“.
    public var markeText: String {
        guard gilt, let m = marke else { return titel }
        return titel + " \u{00B7} " + m.wort
    }

    /// Die Dreier-Wahl: die Empfehlung ist mit ◇ gezeichnet, deine Wahl mit ◆.
    public var plaetze: [BewertungsPlatz] {
        AufnahmeBewertung.allCases.map { w in
            BewertungsPlatz(wert: w, text: w.wort, empfohlen: empfehlung?.wert == w, gewaehlt: nutzer?.wert == w)
        }
    }
}

/// Wo ein Take zum Abspielen liegt: die Datei der gewählten Kamera und die Stelle darin.
public struct AbspielStelle: Hashable, Sendable {
    public var geraetId: Kennung
    public var clipId: Kennung
    public var dateiname: String
    /// Die Stelle im Clip (ms ab erstem Bild).
    public var vonImClipMs: Int
    public var bisImClipMs: Int

    public var dauerMs: Int { bisImClipMs - vonImClipMs }
}

// MARK: - Maße der Griffe

extension VorschauFenster {
    /// Wo `ms` im Fenster liegt: 0 = links, 1 = rechts (außerhalb auf 0 … 1 begrenzt).
    public func anteil(_ ms: Int) -> Double {
        guard dauerMs > 0 else { return 0 }
        return min(1, max(0, Double(ms - vonMs) / Double(dauerMs)))
    }

    /// Die Zeit zu einer Stelle im Fenster (0 … 1).
    public func ms(anteil: Double) -> Int {
        vonMs + Int((min(1, max(0, anteil)) * Double(dauerMs)).rounded())
    }
}

extension PruefGriffe {
    public var rahmenDauerMs: Int { rahmenBisMs - rahmenVonMs }

    /// Wo `ms` im Rahmen liegt (0 … 1).
    public func anteil(_ ms: Int) -> Double {
        guard rahmenDauerMs > 0 else { return 0 }
        return min(1, max(0, Double(ms - rahmenVonMs) / Double(rahmenDauerMs)))
    }

    /// Die Zeit zu einer Stelle im Rahmen (0 … 1).
    public func ms(anteil: Double) -> Int {
        rahmenVonMs + Int((min(1, max(0, anteil)) * Double(rahmenDauerMs)).rounded())
    }
}

// MARK: - Was gilt, Empfehlung, Bewertung

extension TakeLage {
    /// Dieselben Drehs ohne die Wahl von Hand: so sähe es aus, wenn nur die Regel entschiede (die Empfehlung).
    func ohneHandWahl() -> TakeLage {
        var gefunden = false
        let neu = drehs.map { d -> DrehMitEreignissen in
            let rest = d.ereignisse.filter { $0.art != .besterTake }
            if rest.count != d.ereignisse.count { gefunden = true }
            return DrehMitEreignissen(dreh: d.dreh, ereignisse: rest)
        }
        guard gefunden else { return self }
        return TakeLage(plan: plan, tempo: tempo, drehs: neu, material: material)
    }

    static func einzelnerTake(_ g: BereichGilt?) -> Take? {
        guard let g, g.grund != .zusammengesetzt, g.grund != .keiner, g.stuecke.count == 1 else { return nil }
        return g.stuecke.first?.take
    }

    /// Welcher Take für einen kleinsten Bereich benutzt wird, mit dem Grund, und welcher empfohlen ist. nil, wenn der Bereich fehlt.
    public func wahl(_ bereichId: Kennung) -> BereichsWahl? {
        guard let gilt = uebersicht.bereich(bereichId) else { return nil }
        let nimmt = Self.einzelnerTake(gilt)
        let empfohlen = Self.einzelnerTake(ohneHandWahl().uebersicht.bereich(bereichId))
        return BereichsWahl(
            bereichId: bereichId, giltTakeId: nimmt?.takeId, giltNummer: nimmt?.nummer, grund: gilt.grund,
            empfohlenTakeId: empfohlen?.takeId, empfohlenNummer: empfohlen?.nummer)
    }

    /// Die Regel-Empfehlung zu einem Take (Konzept DA 4.11): deckt er den ganzen Text = gut; deckt er einen Teil = teils gut;
    /// nichts = schlecht. Ein Bereich ohne Text: gut. Sie hängt nie von deiner Bewertung ab (das `urteil` des Takes tut es:
    /// „schlecht“ von dir zählt dort wie „Nochmal“), sonst änderte sich die Empfehlung mit deinem Tipp.
    func regelBewertung(_ take: Take) -> AufnahmeBewertung {
        let n = saetzeAnzahl(take)
        if n == 0 { return .gut }
        let gedeckt = gedeckteSaetze(take)
        if gedeckt.count >= n { return .gut }
        return gedeckt.isEmpty ? .schlecht : .teilsGut
    }

    /// Was zu einem Take gespeichert ist: deine Bewertung und die letzte Empfehlung, getrennt (die zwei Felder von `take_bewertet`).
    func gespeicherteBewertung(_ takeId: Kennung, drehId: Kennung) -> (nutzer: AufnahmeBewertung?, empfehlung: TakeEmpfehlung?) {
        guard let d = drehJe[drehId] else { return (nil, nil) }
        var nutzer: AufnahmeBewertung?
        var empfehlung: TakeEmpfehlung?
        for e in TakeAbleitung.gueltig(d.ereignisse) {
            guard case .takeBewertet(let b)? = e.dynamisch, b.takeId == takeId else { continue }
            if let n = b.nutzer { nutzer = n }
            if let em = b.empfehlung { empfehlung = em }
        }
        return (nutzer, empfehlung)
    }

    /// Alles zu einem Take für die Seiten; nil, wenn es den Take (nicht mehr) gibt.
    public func takeBlick(_ takeId: Kennung) -> TakeBlick? {
        guard let t = takeJe[takeId] else { return nil }
        // Der Take gilt für einen Bereich (oder mehrere) und der Grund steht dort.
        let gilt = uebersicht.bereiche.first { b in b.stuecke.contains { $0.take == t } }
        let auto = ohneHandWahl().uebersicht
        let empfohlen = auto.bereiche.contains { b in Self.einzelnerTake(b)?.takeId == takeId }
        let gespeichert = gespeicherteBewertung(takeId, drehId: t.drehId)
        let empfehlung: TakeBewertung
        if let em = gespeichert.empfehlung {
            empfehlung = TakeBewertung(wert: em.wert, vomNutzer: false, quelle: em.quelle)
        } else {
            empfehlung = TakeBewertung(wert: regelBewertung(t), vomNutzer: false, quelle: .regel)
        }
        let nutzer = gespeichert.nutzer.map { TakeBewertung(wert: $0, vomNutzer: true) }
        return TakeBlick(
            takeId: takeId, bereichId: t.teilId, nummer: t.nummer, titel: "Take " + String(t.nummer), gilt: gilt != nil,
            marke: gilt.map { $0.grund == .vonHand ? TakeMarke.deineWahl : TakeMarke.empfehlung }, empfohlen: empfohlen,
            empfehlung: empfehlung, nutzer: nutzer)
    }

    // MARK: - Abspielen

    /// Wo der Take zum Abspielen liegt: in der Kamera, die für ihn gilt (oder in der gewünschten), zwischen `vonMs` und `bisMs`
    /// (Dreh-Zeit; ohne Angabe die Grenzen des Takes). nil, wenn die Kamera die Stelle nicht hat oder es keine Aufnahme gibt.
    public func abspielStelle(takeId: Kennung, kamera: KameraBuchstabe? = nil, vonMs: Int? = nil, bisMs: Int? = nil) -> AbspielStelle? {
        guard let t = takeJe[takeId], let spanne = spanne(t), let zeit = zeiten[t.drehId] else { return nil }
        let zeile = kameraZeile(t)
        var geraetId: Kennung?
        if let k = kamera ?? zeile.gilt {
            geraetId = zeile.eintrag(k)?.geraetId
        }
        if geraetId == nil, zeile.eintraege.isEmpty { geraetId = zeit.regieId }
        guard let id = geraetId else { return nil }
        let von = vonMs ?? spanne.vonMs
        let bis = bisMs ?? spanne.bisMs
        guard bis > von, let s = zeit.stelle(geraetId: id, vonMs: von, bisMs: bis).stueck, let c = zeit.clip(id: s.clipId) else { return nil }
        return AbspielStelle(geraetId: id, clipId: c.id, dateiname: c.dateiname, vonImClipMs: s.vonImClipMs, bisImClipMs: s.bisImClipMs)
    }

    // MARK: - Rückgängig und Lage nach einem Tipp

    /// Jede Änderung 5 s rückgängig: das Ereignis, das den Tipp aufhebt. nil, wenn die 5 s um sind, der Tipp nichts war, das man
    /// zurücknehmen kann, oder der Dreh fehlt. Das aufgehobene Ereignis zählt danach nicht mehr (`TakeAbleitung.aufgehoben`).
    public func rueckgaengig(_ tipp: Ereignis, jetzt: Zeitpunkt) -> Ereignis? {
        guard TakeAbleitung.zuruecknehmbareArten.contains(tipp.art),
              let k = ereignisKopf(drehId: tipp.drehId, jetzt: jetzt),
              k.zeitMs >= tipp.zeitMs, k.zeitMs - tipp.zeitMs <= TakeAbleitung.rueckgaengigFristMs else { return nil }
        return Ereignis(drehId: tipp.drehId, geraetId: k.regieId, zeitMs: k.zeitMs, art: .rueckgaengig,
                        daten: [DatenSchluessel.ereignisIds: .liste([.text(tipp.id.text)])])
    }

    /// Die Lage, nachdem diese Ereignisse an ihre Drehs kamen (für Bilder und Tests; in der App kommt sie aus dem Speicher).
    public func nach(_ ereignisse: [Ereignis]) -> TakeLage {
        let neu = drehs.map { d -> DrehMitEreignissen in
            let dazu = ereignisse.filter { $0.drehId == d.dreh.id }
            return dazu.isEmpty ? d : DrehMitEreignissen(dreh: d.dreh, ereignisse: d.ereignisse + dazu)
        }
        return TakeLage(plan: plan, tempo: tempo, drehs: neu, material: material)
    }
}

// MARK: - Ein erfundenes Beispiel für die Bilder

/// Ein erfundener Dreh „Der Tisch“ mit allem, was die Seiten zeigen: Szene 1 mit drei Abschnitten (Abschnitt b mit drei Takes,
/// Abschnitt c ohne Take), Szene 2 mit einem ungeteilten Take und einem Prüf-Stück „Grenze fehlt“, drei Prüf-Stücke in Szene 1,
/// zwei Kameras (D = Regie, B). Nur für die Bilder (Katalog); keine echten Daten.
public struct TakeBeispiel: Sendable {
    public let lage: TakeLage
    public let kapitel: Kennung
    public let szene1: Kennung
    public let szene2: Kennung
    /// Die Abschnitte der Szene 1 (a, b, c) und der Szene 2 (a, b).
    public let abschnitte1: [Kennung]
    public let abschnitte2: [Kennung]
    /// Die drei Takes im Abschnitt b der Szene 1.
    public let takes: [Kennung]
    /// Der erste Take im Abschnitt a und der ungeteilte Take der Szene 2.
    public let takeA: Kennung
    public let takeUngeteilt: Kennung
    public let pruefZwei: Kennung
    public let pruefFremd: Kennung
    public let pruefKurz: Kennung
    public let pruefGrenze: Kennung

    /// Eine Uhrzeit weit nach dem Ende der Aufnahme (der Dreh beginnt bei 0).
    public static var jetzt: Zeitpunkt { Zeitpunkt(millisekunden: 300_000) }

    public static func bauen() -> TakeBeispiel {
        let a = Teil(titel: "Begrüßung", art: .sprechen,
                     text: ["Heute bauen wir den Tisch.", "Dafür brauchst du nur Holz.", "Los geht's."],
                     kameraWunsch: .b,
                     abschnitte: [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1), TeilAbschnitt(abSatz: 2)])
        let b = Teil(titel: "Leim", art: .sprechen, text: ["Erst der Leim.", "Dann das Brett."],
                     abschnitte: [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1)])
        let plan = Plan(videoId: Kennung(), abschnitte: [Abschnitt(titel: "Der Tisch", farbe: 1, zielDauerMs: 60_000, teile: [a, b])])
        let abA = PlanGliederung.gueltigeAbschnitte(von: a).map { $0.id }
        let abB = PlanGliederung.gueltigeAbschnitte(von: b).map { $0.id }
        let t = (0..<3).map { _ in Kennung() }
        let ta = Kennung()
        let ungeteilt = Kennung()
        let pZwei = Kennung()
        let pFremd = Kennung()
        let pKurz = Kennung()
        let pGrenze = Kennung()

        func satz(_ n: Int, _ von: Int, _ bis: Int) -> TakeSatz { TakeSatz(satz: n, vonMs: von, bisMs: bis, abdeckung: 95) }
        func ganz(_ id: Kennung, _ bereich: Kennung, _ von: Int, _ bis: Int) -> ErkannterTake {
            ErkannterTake(takeId: id, bereichId: bereich, vonMs: von, bisMs: bis, saetze: [satz(0, von + 500, bis - 500)],
                          abdeckung: 95, ganz: true)
        }
        let erkannt: [ErkannterTake] = [
            ganz(ta, abA[0], 1_000, 6_000),
            ErkannterTake(takeId: t[0], bereichId: abA[1], vonMs: 8_000, bisMs: 11_000, saetze: [], abdeckung: 20, ganz: false),
            ganz(t[1], abA[1], 16_000, 22_000),
            ganz(t[2], abA[1], 26_000, 32_000),
            ErkannterTake(takeId: ungeteilt, bereichId: b.id, vonMs: 60_000, bisMs: 80_000, saetze: []),
        ]
        let pruefen = [
            PruefStueck(pruefId: pZwei, vonMs: 34_000, bisMs: 37_000, grund: .zweiStellen, vorschlag: [abA[1], abA[2]]),
            PruefStueck(pruefId: pFremd, vonMs: 40_000, bisMs: 42_000, grund: .nichtImText),
            PruefStueck(pruefId: pKurz, vonMs: 44_000, bisMs: 45_000, grund: .sehrKurz),
            PruefStueck(pruefId: pGrenze, vonMs: 82_000, bisMs: 86_000, grund: .grenzeFehlt, vorschlag: [abB[1]]),
        ]

        let regie = Kennung()
        let drehId = Kennung()
        let ende = 90_000
        let start = Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 0, bereichId: abA[0])
        let schluss = Ereignis(drehId: drehId, geraetId: regie, zeitMs: ende, art: .aufnahmeEnde)
        let gefunden = Ereignis.takesErkannt(drehId: drehId, regieId: regie, zeitMs: ende,
                                             inhalt: TakesErkannt(clip: 1, takes: erkannt, pruefen: pruefen))
        let dreh = Dreh(id: drehId, videoId: nil, nummer: 1, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))
        let mitEreignissen = DrehMitEreignissen(dreh: dreh, ereignisse: [start, schluss, gefunden])

        let regieGeraet = Geraet(id: regie, name: "Regie", rolle: .regie, buchstabe: .d)
        let kameraB = Geraet(name: "Kamera B", rolle: .kamera, buchstabe: .b)
        let regieClip = Clip(drehId: drehId, geraetId: regie, dateiname: "D13_L01_D_001.mov", start: Zeitpunkt(millisekunden: 0),
                             dauerMs: ende, startDrehMs: 0)
        // Kamera B lief nur bis 0:30: Take 3 hat sie nicht ganz, die Prüf-Stücke danach gar nicht.
        let clipB = Clip(drehId: drehId, geraetId: kameraB.id, dateiname: "D13_L01_B_001.mov", start: Zeitpunkt(millisekunden: 0),
                         dauerMs: 30_000, startDrehMs: 0)
        func wort(_ text: String, _ von: Int, _ bis: Int) -> Wort { Wort(wort: text, vonMs: von, bisMs: bis) }
        let woerter = [
            wort("Heute", 1_600, 2_000), wort("bauen", 2_200, 2_600), wort("wir", 2_800, 3_000), wort("den", 3_200, 3_400),
            wort("Tisch", 3_600, 4_000),
            wort("Dafür", 16_600, 17_000), wort("brauchst", 17_300, 17_800), wort("du", 18_000, 18_200), wort("nur", 18_400, 18_700),
            wort("Holz", 19_000, 19_500), wort("also", 21_100, 21_400), wort("Moment", 21_700, 22_000),
            wort("Dafür", 27_000, 27_400), wort("brauchst", 27_700, 28_200), wort("du", 28_400, 28_600), wort("nur", 28_800, 29_100),
            wort("Holz", 29_400, 29_900),
            wort("dafür", 34_300, 34_700), wort("brauchst", 35_000, 35_500), wort("du", 35_700, 35_900), wort("nur", 36_100, 36_400),
            wort("Moment", 40_200, 40_700), wort("noch", 40_900, 41_200), wort("mal", 41_400, 41_700),
        ]
        let transkript = Transkript(clipId: regieClip.id, sprache: "de", woerter: woerter)
        let material = TakeMaterial(geraete: [regieGeraet, kameraB], clips: [regieClip, clipB], hauptKamera: .d, tonGeraet: .d,
                                    transkripte: [transkript])
        let lage = TakeLage(plan: plan, tempo: nil, drehs: [mitEreignissen], material: material)
        return TakeBeispiel(
            lage: lage, kapitel: plan.abschnitte[0].id, szene1: a.id, szene2: b.id, abschnitte1: abA, abschnitte2: abB, takes: t,
            takeA: ta, takeUngeteilt: ungeteilt, pruefZwei: pZwei, pruefFremd: pFremd, pruefKurz: pKurz, pruefGrenze: pGrenze)
    }

    /// Das Beispiel des Auftrags: Take 2 angehört, sein Ende 0,4 s nach vorn gezogen und als Bester Take gewählt, mit der Bewertung „gut“.
    /// Danach steht „Take 2 · deine Wahl“, und die Empfehlung „Take 3“ bleibt sichtbar.
    public func gezogenUndGewaehlt() -> TakeLage {
        guard let v = lage.vorschau(takes[1]) else { return lage }
        let zeiten = [
            lage.ziehen(takeId: takes[1], vonMs: v.vonMs, bisMs: v.bisMs - 400, jetzt: Self.jetzt),
            lage.besterTakeWaehlen(takeId: takes[1], bereichId: abschnitte1[1], jetzt: Self.jetzt),
            lage.bewerten(takeId: takes[1], wert: .gut, jetzt: Self.jetzt),
        ]
        return lage.nach(zeiten.compactMap { $0 })
    }
}
