import Foundation
import Testing
@testable import DrehKern

// Auftrag VK7: „In einem durch“ im Kern. Der Bereich (`DrehBereich`), die Zuordnung nach „Fertig“ in der Steuerung,
// „Von vorn“, der Schalter Ablesen/Frei, die Stimme aus/an und das Transkript je Clip.
// Zeit: eine Uhr von Hand, die bei 0 beginnt (die Dreh-Zeit ist dann die Uhr). Erwartete Zahlen stehen fest im Test
// (Sekunden des Skripts) oder kommen aus dem Code selbst (`Zuordnen` allein), nicht aus dem Kopf.

/// Sammelt die Transkripte, die die Steuerung an die Transkript-Senke gibt.
actor TranskriptSammler {
    private var liste: [Transkript] = []

    func dazu(_ transkript: Transkript) { liste.append(transkript) }
    func lesen() -> [Transkript] { liste }
}

/// Eine Steuerung für „In einem durch“ mit Test-Kamera und Test-Zuhörer; Wörter und Knöpfe spielt der Test von Hand ein.
struct DurchBuehne {
    let uhr: HandUhr
    let kamera: TestKamera
    let sammler: Sammler
    let transkripte: TranskriptSammler
    let plan: Plan
    let dreh: Dreh
    let einstellungen: SteuerungsEinstellungen
    let steuerung: DrehSteuerung

    static func neu(plan: Plan, art: DrehArt = .inEinemDurch, zuordnenAusStimme: Bool = true) -> DurchBuehne {
        let uhr = HandUhr(0)
        let dreh = KleinerDreh.dreh(plan, art: art)
        let kamera = TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr)
        let sammler = Sammler()
        let transkripte = TranskriptSammler()
        let einstellungen = SteuerungsEinstellungen(countdownMs: 0, zuordnenAusStimme: zuordnenAusStimme)
        let steuerung = DrehSteuerung.neu(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, kamera: kamera,
            zuhoerer: TestZuhoerer(woerter: []), einstellungen: einstellungen, uhrMs: uhr.uhr,
            senke: { neu in await sammler.dazu(neu) },
            transkriptSenke: { transkript in await transkripte.dazu(transkript) })
        return DurchBuehne(uhr: uhr, kamera: kamera, sammler: sammler, transkripte: transkripte, plan: plan,
                           dreh: dreh, einstellungen: einstellungen, steuerung: steuerung)
    }

    /// Ein Plan mit den Teilen einer Probe (gleiche Kennungen, gleiche Texte).
    static func plan(_ probe: Probe) -> Plan {
        let teile = probe.teile.map { t in
            Teil(id: t.teilId, titel: "Teil " + String(t.nummer), art: t.art, text: t.text, festeDauerMs: t.festeDauerMs)
        }
        return PlanBau.plan([PlanBau.abschnitt("A", ziel: 600, teile)])
    }

    /// Die Dreh-Zeit auf `ms` stellen (nie zurück).
    func zeit(_ ms: Int) {
        let unterschied = ms - uhr.lesen()
        if unterschied > 0 { uhr.weiter(unterschied) }
    }

    func ansicht() async -> SteuerungsAnsicht { await steuerung.ansicht() }

    /// Teil starten (Countdown 0): Die Kamera läuft, Dreh-Zeit 0.
    @discardableResult
    func starten() async throws -> [Ereignis] { try await steuerung.teilStarten() }

    /// Ein gehörtes Wort zu seiner Zeit.
    func hoeren(_ wort: Wort) async {
        zeit(wort.bisMs)
        await steuerung.woertGehoert(wort)
    }

    /// Ein Text, gesprochen ab `ab` (ms ab Start des Clips, jedes Wort 400 ms Abstand).
    func sprechen(_ text: [String], ab: Int) async {
        for wort in Sprechen.woerter(text.joined(separator: " "), ab: ab) {
            await hoeren(wort)
        }
    }

    /// Spielt Wörter und Knöpfe einer Probe ein: Weiter (gut), Nochmal und am Ende Fertig.
    func abspielen(_ probe: Probe) async throws {
        try await starten()
        let woerter = probe.woerter.sorted { $0.vonMs < $1.vonMs }
        let knoepfe = probe.ereignisse.filter { $0.art == .takeEnde }.sorted { $0.zeitMs < $1.zeitMs }
        var naechstes = 0
        for knopf in knoepfe {
            while naechstes < woerter.count, woerter[naechstes].bisMs <= knopf.zeitMs {
                await hoeren(woerter[naechstes])
                naechstes += 1
            }
            zeit(knopf.zeitMs)
            if knopf.urteil == .gut {
                try await steuerung.weiter()
            } else if knopf.urteil == .nochmal {
                try await steuerung.nochmal()
            } else {
                try await steuerung.fertig()
            }
        }
    }

    /// Die App stürzt ab und startet neu; der Stand kommt aus den Ereignissen und den Transkripten.
    func neuGestartet(transkripte liste: [Transkript]) async -> (steuerung: DrehSteuerung, neue: [Ereignis]) {
        let alt = await steuerung.ereignisse()
        let ergebnis = DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, ereignisse: alt,
            kamera: TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr), zuhoerer: TestZuhoerer(woerter: []),
            einstellungen: einstellungen, uhrMs: uhr.uhr, transkripte: liste)
        return (ergebnis.steuerung, ergebnis.neueEreignisse)
    }
}

/// Der Plan der Bereichs-Tests: Abschnitt A (Teile 1–3), Abschnitt B (Teile 4–6, Teil 5 ist B-Roll).
enum BereichBau {
    static let t1 = PlanBau.sprechen("T1", woerter: 20)
    static let t2 = PlanBau.sprechen("T2", woerter: 20)
    static let t3 = PlanBau.sprechen("T3", woerter: 20)
    static let t4 = PlanBau.sprechen("T4", woerter: 20)
    static let t5 = Teil(titel: "T5", art: .bRoll)
    static let t6 = PlanBau.sprechen("T6", woerter: 20)

    static let a = PlanBau.abschnitt("A", ziel: 60, [t1, t2, t3])
    static let b = PlanBau.abschnitt("B", ziel: 60, [t4, t5, t6])

    static func plan() -> Plan { Plan(videoId: Kennung(), abschnitte: [a, b]) }
}

@Suite("In einem durch: der Bereich (VK7)")
struct DrehBereichTests {
    typealias Bau = BereichBau

    @Test("Abschnitt B: In einem durch lässt B-Roll draußen, Teil für Teil nimmt alle drei")
    func abschnittMitBRoll() {
        let plan = Bau.plan()
        let durch = DrehBereich.berechnen(plan: plan, abschnittIds: [Bau.b.id], art: .inEinemDurch)
        #expect(durch.teilIds == [Bau.t4.id, Bau.t6.id])
        #expect(durch.nummern == [4, 6])
        #expect(durch.ausgelassen.map { $0.teilId } == [Bau.t5.id])
        #expect(durch.ausgelassenSatz == "1 Teil (B-Roll) bleibt für später.")
        #expect(durch.inEinemDurchMoeglich)
        #expect(durch.satz == nil)
        let erwartet = PlanRechnung.dauerMs(teil: Bau.t4, tempo: nil) + PlanRechnung.dauerMs(teil: Bau.t6, tempo: nil)
        #expect(durch.dauerMs == erwartet)

        let einzeln = DrehBereich.berechnen(plan: plan, abschnittIds: [Bau.b.id], art: .teilFuerTeil)
        #expect(einzeln.teilIds == [Bau.t4.id, Bau.t5.id, Bau.t6.id])
        #expect(einzeln.nummern == [4, 5, 6])
        #expect(einzeln.ausgelassen.isEmpty)
        #expect(einzeln.ausgelassenSatz == nil)
        #expect(einzeln.bereichText == "Teil 4–6 · 3 Teile")
    }

    @Test("Abschnitt A und dazu Teil 6: vier Teile in Plan-Reihenfolge, Haken alle und einige")
    func abschnittUndEinzelnerTeil() {
        let plan = Bau.plan()
        let bereich = DrehBereich.berechnen(plan: plan, abschnittIds: [Bau.a.id], teilIds: [Bau.t6.id],
                                            art: .inEinemDurch)
        #expect(bereich.teilIds == [Bau.t1.id, Bau.t2.id, Bau.t3.id, Bau.t6.id])
        #expect(bereich.nummern == [1, 2, 3, 6])
        #expect(bereich.haken.map { $0.abschnittId } == [Bau.a.id, Bau.b.id])
        #expect(bereich.haken.map { $0.haken } == [.alle, .einige])
        #expect(bereich.bereichText == "4 Teile")
        #expect(bereich.ausgelassen.isEmpty)
    }

    @Test("Ein Teil mehrfach gewählt kommt nur einmal; die Reihenfolge ist die des Plans")
    func jederTeilEinmal() {
        let plan = Bau.plan()
        let bereich = DrehBereich.berechnen(plan: plan, abschnittIds: [Bau.a.id],
                                            teilIds: [Bau.t3.id, Bau.t2.id, Bau.t3.id], art: .inEinemDurch)
        #expect(bereich.teilIds == [Bau.t1.id, Bau.t2.id, Bau.t3.id])
        #expect(bereich.haken.map { $0.haken } == [.alle, .keine])
    }

    @Test("Nur Teil 2: In einem durch geht nicht und sagt warum")
    func nurEinTeil() {
        let plan = Bau.plan()
        let durch = DrehBereich.berechnen(plan: plan, teilIds: [Bau.t2.id], art: .inEinemDurch)
        #expect(durch.teilIds == [Bau.t2.id])
        #expect(!durch.inEinemDurchMoeglich)
        #expect(durch.inEinemDurchSatz == "In einem durch braucht mindestens zwei Teile.")
        #expect(durch.satz == "In einem durch braucht mindestens zwei Teile.")

        let einzeln = DrehBereich.berechnen(plan: plan, teilIds: [Bau.t2.id], art: .teilFuerTeil)
        #expect(einzeln.teilIds == [Bau.t2.id])
        #expect(!einzeln.inEinemDurchMoeglich)
        #expect(einzeln.satz == nil)
        #expect(einzeln.bereichText == "Teil 2 · 1 Teil")
    }

    @Test("Nichts gewählt: kein Bereich, „Wähl mindestens einen Teil.“")
    func nichtsGewaehlt() {
        let plan = Bau.plan()
        for art in [DrehArt.inEinemDurch, DrehArt.teilFuerTeil] {
            let bereich = DrehBereich.berechnen(plan: plan, art: art)
            #expect(bereich.teilIds.isEmpty)
            #expect(!bereich.istBereich)
            #expect(bereich.satz == "Wähl mindestens einen Teil.")
            #expect(!bereich.inEinemDurchMoeglich)
            #expect(bereich.bereichText == "")
            #expect(bereich.haken.map { $0.haken } == [.keine, .keine])
        }
    }

    @Test("Nur B-Roll gewählt: bei In einem durch bleibt nichts übrig")
    func nurBRoll() {
        let plan = Bau.plan()
        let bereich = DrehBereich.berechnen(plan: plan, teilIds: [Bau.t5.id], art: .inEinemDurch)
        #expect(bereich.teilIds.isEmpty)
        #expect(bereich.ausgelassen.map { $0.teilId } == [Bau.t5.id])
        #expect(bereich.satz == "Wähl mindestens einen Teil.")
    }

    @Test("Bereichs-Text: lückenlos „Teil 4–6 · 3 Teile“, mit Lücken „3 Teile“")
    func bereichText() {
        #expect(DrehBereich.bereichText(nummern: [4, 5, 6]) == "Teil 4–6 · 3 Teile")
        #expect(DrehBereich.bereichText(nummern: [4, 6, 7]) == "3 Teile")
        #expect(DrehBereich.bereichText(nummern: [4]) == "Teil 4 · 1 Teil")
        #expect(DrehBereich.bereichText(nummern: []) == "")
    }
}

@Suite("In einem durch: Zuordnung, Von vorn, Stimme (VK7)")
struct DurchlaufTests {
    // MARK: Hilfen

    /// Drei Teile: Teil 1 (8 Wörter), Teil 2 (5 Wörter), Teil 3 (5 Wörter).
    static let t1 = SteuerungBau.t1
    static let t2 = SteuerungBau.t2
    static let t3 = SteuerungBau.t3

    static func plan(mitteFrei: Bool = false) -> Plan {
        var mitte = t2
        if mitteFrei {
            mitte.stichworte = ["ring"]
            mitte.imDrehZeigen = .stichworte
        }
        return PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [t1, mitte, t3])])
    }

    /// Der ganze Weg: Teil 1 bis Sekunde 10, Teil 2 bis 20, Teil 3 bis 26, dann Fertig. Gesprochen wird kurz vor jedem Weiter.
    static func durchspielen(_ b: DurchBuehne, mitteSprechen: Bool = true) async throws {
        try await b.starten()
        await b.sprechen(t1.text, ab: 6000)
        b.zeit(10_000)
        try await b.steuerung.weiter()
        if mitteSprechen { await b.sprechen(t2.text, ab: 15_000) }
        b.zeit(20_000)
        try await b.steuerung.weiter()
        await b.sprechen(t3.text, ab: 20_300)
        b.zeit(26_000)
        try await b.steuerung.fertig()
    }

    // MARK: Zuordnung nach Fertig

    @Test("Der lange Durchlauf: dieselben Vorschläge wie Zuordnen allein, danach Alles bestätigen")
    func langerDurchlauf() async throws {
        let probe = try Sprechen.probe("langer_durchlauf")
        let b = DurchBuehne.neu(plan: DurchBuehne.plan(probe))
        try await b.abspielen(probe)

        let ansicht = await b.ansicht()
        #expect(ansicht.phase == .alleBestaetigen)
        let stand = await b.steuerung.ablaufStand()
        #expect(!stand.zuordnung.isEmpty)

        // Zuordnen allein, mit den Ereignissen der Steuerung und mit denen der Probe.
        let ereignisse = await b.steuerung.ereignisse()
        let teile = TeilText.ausPlan(b.plan, teilIds: b.dreh.teilIds)
        let allein = Zuordnen.vorschlaege(teile: teile, woerter: probe.woerter, ereignisse: ereignisse, sprache: "en")
        #expect(stand.zuordnung == allein.takeVorschlaege)
        let ausProbe = Sprechen.zuordnen(probe)
        let sicherSteuerung = stand.zuordnung.filter { $0.sicher }.count
        let sicherProbe = ausProbe.takeVorschlaege.filter { $0.sicher }.count
        #expect(sicherSteuerung == sicherProbe)

        // Die Gründe kommen mit.
        let mitGruenden = await b.steuerung.vorschlaegeMitGruenden()
        #expect(mitGruenden == allein.vorschlaege)
    }

    @Test("Zwei Neustarts: mehrere Vorschläge für den Teil, die Take-Nummer steigt")
    func zweiNeustarts() async throws {
        let probe = try Sprechen.probe("zwei_neustarts")
        let b = DurchBuehne.neu(plan: DurchBuehne.plan(probe))
        try await b.abspielen(probe)

        var stand = await b.steuerung.ablaufStand()
        let teilId = probe.teile[0].teilId
        #expect(stand.zuordnung.count >= 2)
        #expect(stand.zuordnung.allSatisfy { $0.teilId == teilId })

        _ = try stand.zuordnungBestaetigen(zeitMs: 80_000)
        let takes = TakeAbleitung.takes(stand.mitEreignissen).filter { $0.teilId == teilId }
        let nummern = takes.sorted { $0.vonMs < $1.vonMs }.map { $0.nummer }
        #expect(nummern.count >= 2)
        #expect(nummern == Array(1...nummern.count))
    }

    @Test("Nach dem Neustart der App: dieselben Vorschläge, neu gerechnet aus Ereignissen und Transkripten")
    func nachNeustart() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        try await Self.durchspielen(b)
        let vorher = await b.steuerung.ablaufStand()
        let gruendeVorher = await b.steuerung.vorschlaegeMitGruenden()
        let transkripte = await b.transkripte.lesen()
        #expect(!vorher.zuordnung.isEmpty)
        #expect(transkripte.count == 1)

        let neu = await b.neuGestartet(transkripte: transkripte)
        #expect(neu.neue.isEmpty)
        let nachher = await neu.steuerung.ablaufStand()
        let gruendeNachher = await neu.steuerung.vorschlaegeMitGruenden()
        let ansicht = await neu.steuerung.ansicht()
        #expect(ansicht.phase == .alleBestaetigen)
        #expect(nachher.zuordnung == vorher.zuordnung)
        #expect(gruendeNachher == gruendeVorher)
        #expect(gruendeNachher.count == nachher.zuordnung.count)
        for (v, n) in zip(gruendeVorher, gruendeNachher) {
            #expect(v.teilId == n.teilId)
            #expect(v.vonMs == n.vonMs)
            #expect(v.bisMs == n.bisMs)
            #expect(v.abdeckung == n.abdeckung)
            #expect(v.gruende == n.gruende)
        }
    }

    @Test("Nach dem Neustart ohne Transkripte: nur die Knöpfe, kein Absturz")
    func nachNeustartOhneTranskripte() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        try await Self.durchspielen(b)
        let neu = await b.neuGestartet(transkripte: [])
        let gruende = await neu.steuerung.vorschlaegeMitGruenden()
        #expect(gruende.count == 3)
        #expect(gruende.allSatisfy { $0.gruende == [.ohneStimme] })
        let stand = await neu.steuerung.ablaufStand()
        #expect(stand.zuordnung.count == 3)
        #expect(stand.zuordnung.allSatisfy { !$0.sicher })
    }

    // MARK: Schalter Ablesen/Frei

    @Test("Teil 2 auf Frei: kein Text, die Grenzen kommen genau von den Weiter-Zeiten")
    func teilAufFrei() async throws {
        let plan = Self.plan(mitteFrei: true)
        let b = DurchBuehne.neu(plan: plan)
        try await Self.durchspielen(b, mitteSprechen: false)

        let gruende = await b.steuerung.vorschlaegeMitGruenden()
        let mitte = try #require(gruende.first { $0.teilId == Self.t2.id })
        #expect(mitte.gruende == [.ohneText])
        #expect(mitte.vonMs == 10_000)
        #expect(mitte.bisMs == 20_000)
        #expect(mitte.abdeckung == nil)
        #expect(gruende.filter { $0.teilId == Self.t2.id }.count == 1)
        let stand = await b.steuerung.ablaufStand()
        #expect(stand.zuordnung.count == gruende.count)
    }

    // MARK: Stimme aus und kein Wort gehört

    @Test("Stimme aus: alle Vorschläge nur aus den Knöpfen, Grund ohne_stimme")
    func stimmeAus() async throws {
        let b = DurchBuehne.neu(plan: Self.plan(), zuordnenAusStimme: false)
        try await Self.durchspielen(b)
        let gruende = await b.steuerung.vorschlaegeMitGruenden()
        #expect(gruende.count == 3)
        #expect(gruende.allSatisfy { $0.gruende == [.ohneStimme] })
        #expect(gruende.map { $0.vonMs } == [0, 10_000, 20_000])
        #expect(gruende.map { $0.bisMs } == [10_000, 20_000, 26_000])
        let stand = await b.steuerung.ablaufStand()
        #expect(stand.zuordnung.count == 3)
        #expect(stand.zuordnung.allSatisfy { !$0.sicher })
    }

    @Test("Kein Wort gehört: nur die Knöpfe, ohne_stimme; das Transkript des Clips ist leer")
    func keinWortGehoert() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        try await b.starten()
        b.zeit(10_000)
        try await b.steuerung.weiter()
        b.zeit(20_000)
        try await b.steuerung.weiter()
        b.zeit(26_000)
        try await b.steuerung.fertig()

        let gruende = await b.steuerung.vorschlaegeMitGruenden()
        #expect(gruende.count == 3)
        #expect(gruende.allSatisfy { $0.gruende == [.ohneStimme] })
        let ansicht = await b.ansicht()
        #expect(ansicht.phase == .alleBestaetigen)
        let transkripte = await b.transkripte.lesen()
        #expect(transkripte.count == 1)
        #expect(transkripte.first?.woerter.isEmpty == true)
    }

    // MARK: Von vorn

    @Test("Von vorn bei Sekunde 40: derselbe Clip, Durchlauf 2, wieder Teil 1")
    func vonVorn() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        try await b.starten()
        b.zeit(10_000)
        try await b.steuerung.weiter()
        b.zeit(20_000)
        try await b.steuerung.weiter()

        let vorher = await b.ansicht()
        #expect(vorher.teilNummer == 3)
        #expect(vorher.durchlauf == 1)
        #expect(vorher.vonVornMoeglich)
        #expect(vorher.bereichText == "Teil 1–3 · 3 Teile")
        #expect(vorher.clipZahl == 1)

        b.zeit(40_000)
        let neu = try await b.steuerung.vonVorn()
        #expect(SteuerungHilfe.arten(neu) == ["take_ende", "take_start", "neustart_erkannt"])

        let nachher = await b.ansicht()
        #expect(nachher.durchlauf == 2)
        #expect(nachher.clipZahl == 1)
        #expect(nachher.teilNummer == 1)
        #expect(nachher.teilId == Self.t1.id)
        #expect(nachher.satz == 0)
        #expect(nachher.phase == .aufnahme)
        #expect(nachher.aufnahmeLaeuft)
        #expect(nachher.vonVornMoeglich)
        let clips = await b.steuerung.abgeschlosseneClips()
        #expect(clips.isEmpty)

        let alle = await b.steuerung.ereignisse()
        let neustarts = alle.filter { $0.art == .neustartErkannt }
        #expect(neustarts.count == 1)
        #expect(neustarts.first?.neustartVomKnopf == true)
        #expect(neustarts.first?.daten[DatenSchluessel.herkunft] == .text("knopf"))
        #expect(alle.filter { $0.art == .aufnahmeStart }.count == 1)
        // Ein zweites Mal: Durchlauf 3.
        b.zeit(50_000)
        try await b.steuerung.vonVorn()
        let drittes = await b.ansicht()
        #expect(drittes.durchlauf == 3)
    }

    @Test("Von vorn in der Pause: Fortsetzen geht bei Teil 1 weiter, ein neuer Clip beginnt")
    func vonVornInDerPause() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        try await b.starten()
        b.zeit(10_000)
        try await b.steuerung.weiter()
        b.zeit(15_000)
        try await b.steuerung.pause()
        let inPause = await b.ansicht()
        #expect(inPause.phase == .pause)
        #expect(inPause.teilNummer == 2)
        #expect(inPause.vonVornMoeglich)

        b.zeit(16_000)
        let neu = try await b.steuerung.vonVorn()
        #expect(SteuerungHilfe.arten(neu) == ["neustart_erkannt"])
        let nachVonVorn = await b.ansicht()
        #expect(nachVonVorn.durchlauf == 2)
        #expect(nachVonVorn.teilNummer == 1)
        #expect(nachVonVorn.phase == .pause)

        b.zeit(17_000)
        try await b.steuerung.teilStarten()
        let weiter = await b.ansicht()
        #expect(weiter.phase == .aufnahme)
        #expect(weiter.teilNummer == 1)
        #expect(weiter.durchlauf == 2)
        #expect(weiter.clipZahl == 2)
    }

    @Test("Von vorn geht nur, solange aufgenommen wird oder in der Pause")
    func vonVornNurImLauf() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        let bereit = await b.ansicht()
        #expect(bereit.phase == .bereit)
        #expect(!bereit.vonVornMoeglich)
        let fehler = await SteuerungHilfe.wurf { try await b.steuerung.vonVorn() }
        #expect((fehler as? DrehFehler) == .nichtMoeglich(.bereit))

        try await b.starten()
        b.zeit(10_000)
        try await b.steuerung.fertig()
        let fertig = await b.ansicht()
        #expect(fertig.phase == .alleBestaetigen)
        #expect(!fertig.vonVornMoeglich)
        let danach = await SteuerungHilfe.wurf { try await b.steuerung.vonVorn() }
        #expect((danach as? DrehFehler) == .nichtMoeglich(.fertig))
    }

    // MARK: Teil für Teil

    @Test("Teil für Teil: wie bisher; Von vorn gibt es nicht, Durchlauf 1, kein Bereichs-Text")
    func teilFuerTeil() async throws {
        let b = DurchBuehne.neu(plan: Self.plan(), art: .teilFuerTeil)
        try await b.starten()
        await b.sprechen(Self.t1.text, ab: 1000)
        b.zeit(10_000)
        try await b.steuerung.weiter()

        let a = await b.ansicht()
        #expect(a.phase == .aufnahme)
        #expect(a.teilNummer == 2)
        #expect(a.durchlauf == 1)
        #expect(a.bereichText == "")
        #expect(!a.vonVornMoeglich)

        let fehler = await SteuerungHilfe.wurf { try await b.steuerung.vonVorn() }
        #expect((fehler as? SteuerungsFehler) == .vonVornNurInEinemDurch)
        #expect((fehler as? SteuerungsFehler)?.satz == "Von vorn gibt es nur bei „In einem durch“.")
        #expect(SteuerungsSaetze.vonVornNurInEinemDurch == "Von vorn gibt es nur bei „In einem durch“.")
        let nachFehler = await b.ansicht()
        #expect(nachFehler.teilNummer == 2)

        b.zeit(20_000)
        try await b.steuerung.weiter()
        b.zeit(30_000)
        try await b.steuerung.weiter()
        let nachlauf = await b.ansicht()
        #expect(nachlauf.phase == .nachlauf)
        b.zeit(36_000)
        _ = await b.steuerung.tick()
        let fertig = await b.ansicht()
        #expect(fertig.phase == .fertig)
        let vorschlaege = await b.steuerung.vorschlaegeMitGruenden()
        #expect(vorschlaege.isEmpty)
        let stand = await b.steuerung.ablaufStand()
        #expect(stand.zuordnung.isEmpty)
    }

    // MARK: Transkript je Clip

    @Test("Die Transkript-Senke bekommt je Clip genau ein Transkript, passend zum Schema")
    func transkriptSenke() async throws {
        let b = DurchBuehne.neu(plan: Self.plan())
        try await b.starten()
        await b.hoeren(Wort(wort: "Hello", vonMs: 1000, bisMs: 1300))
        await b.hoeren(Wort(wort: "there", vonMs: 1400, bisMs: 1700))
        let mittendrin = await b.transkripte.lesen()
        #expect(mittendrin.isEmpty)

        b.zeit(10_000)
        try await b.steuerung.pause()
        let nachPause = await b.transkripte.lesen()
        #expect(nachPause.count == 1)

        b.zeit(12_000)
        try await b.steuerung.teilStarten()
        await b.hoeren(Wort(wort: "Welcome", vonMs: 1000, bisMs: 1300))
        b.zeit(20_000)
        try await b.steuerung.fertig()

        let liste = await b.transkripte.lesen()
        #expect(liste.count == 2)
        #expect(liste.map { $0.woerter.map { $0.wort } } == [["Hello", "there"], ["Welcome"]])
        // Die Zeiten zählen ab Anfang des Clips, nicht ab Anfang des Drehs.
        #expect(liste[1].woerter.map { $0.vonMs } == [1000])
        #expect(liste[0].clipId != liste[1].clipId)
        for transkript in liste {
            #expect(transkript.sprache == "en")
            try Self.passtZumSchema(transkript)
        }
    }

    /// Das Transkript in der Form der Datei (`schema/transkript.schema.json`): Pflichtfelder, Muster der Kennungen,
    /// ganze Zahlen für die Zeiten.
    static func passtZumSchema(_ transkript: Transkript) throws {
        let schemaDatei = Beispiele.ordner.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("schema").appendingPathComponent("transkript.schema.json")
        let schemaDaten = try Data(contentsOf: schemaDatei)
        let schemaWert = try JSONSerialization.jsonObject(with: schemaDaten)
        let schema = try #require(schemaWert as? [String: Any])
        let pflicht = try #require(schema["required"] as? [String])

        let daten = try Kodierung.schreiben(transkript)
        let jsonWert = try JSONSerialization.jsonObject(with: daten)
        let json = try #require(jsonWert as? [String: Any])
        for feld in pflicht {
            let da = json[feld] != nil
            #expect(da, "Pflichtfeld fehlt: \(feld)")
        }
        let kennung = "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
        let id = try #require(json["id"] as? String)
        let clipId = try #require(json["clip_id"] as? String)
        #expect(id.range(of: kennung, options: .regularExpression) != nil)
        #expect(clipId.range(of: kennung, options: .regularExpression) != nil)
        let version = json["schema_version"] as? Int
        #expect(version == Kodierung.schemaVersion)
        let woerter = try #require(json["woerter"] as? [[String: Any]])
        #expect(woerter.count == transkript.woerter.count)
        for wort in woerter {
            let text = wort["wort"] as? String
            let von = wort["von_ms"] as? Int
            let bis = wort["bis_ms"] as? Int
            #expect(text?.isEmpty == false)
            #expect(von != nil)
            #expect(bis != nil)
        }
    }
}
