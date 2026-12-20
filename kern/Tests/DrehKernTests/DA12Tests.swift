import Foundation
import Testing
@testable import DrehKern

// Auftrag DA12: die Erkennung auf der Dreh-Seite. Der Schalter, der Start eines dynamischen Drehs aus der Auswahl, die Seite während des
// Drehs (Zeiger, Takes an den Pillen, vorläufig/fest) und dass das, was die Seite im Lauf zeigt, zum Ergebnis am Ende passt.
// Erwartete Zahlen kommen aus dem Code selbst (Stand der Steuerung, End-Durchgang), nicht aus dem Kopf.

@Suite("Erkennung in der Dreh-Seite (DA12)")
struct DA12Tests {
    let t1 = SteuerungBau.t1
    let t2 = SteuerungBau.t2
    let t3 = SteuerungBau.t3

    // MARK: Schalter

    @Test("Der Schalter beginnt an beim Ablesen und aus beim freien Sprechen und folgt dem Text-Modus, bis der Nutzer ihn tippt")
    func schalter() {
        #expect(DrehSeite.erkennungStandard(textModus: .ablesen))
        #expect(!DrehSeite.erkennungStandard(textModus: .frei))
        var s = ErkennungsSchalter(textModus: .ablesen)
        #expect(s.an)
        s.textModusGewechselt(.frei)
        #expect(!s.an)
        s.textModusGewechselt(.ablesen)
        #expect(s.an)
        s.setzen(false)
        #expect(!s.an)
        #expect(s.vomNutzer)
        // Nach dem Tipp bleibt es, wie der Nutzer es wollte
        s.textModusGewechselt(.ablesen)
        #expect(!s.an)
        var f = ErkennungsSchalter(textModus: .frei)
        #expect(!f.an)
        f.setzen(true)
        f.textModusGewechselt(.frei)
        #expect(f.an)
    }

    @Test("Mit gekoppelten Kameras gibt es die Erkennung nicht")
    func kameras() {
        #expect(DrehSeite.erkennungMoeglich(mitKameras: false))
        #expect(!DrehSeite.erkennungMoeglich(mitKameras: true))
    }

    // MARK: Start und Dreh

    @Test("Die Auswahl an der Pille wird zum Start der ersten Aufnahme")
    func startAusAuswahl() {
        let plan = SteuerungBau.plan()
        #expect(DrehSeite.start(auswahl: .alles, plan: plan) == DrehStart(bereichId: nil, abHier: false))
        #expect(DrehSeite.start(auswahl: .nochmal([t2.id]), plan: plan) == DrehStart(bereichId: nil, abHier: false))
        #expect(DrehSeite.start(auswahl: .teil(t2.id), plan: plan) == DrehStart(bereichId: t2.id, abHier: false))
        #expect(DrehSeite.start(auswahl: .abHier(t2.id), plan: plan) == DrehStart(bereichId: t2.id, abHier: true))
        #expect(DrehSeite.start(auswahl: .vonBis(von: t2.id, bis: t3.id), plan: plan) == DrehStart(bereichId: t2.id, abHier: true))
        // Ein Teil, den es nicht gibt, ist keine Auswahl
        #expect(DrehSeite.start(auswahl: .teil(Kennung()), plan: plan) == DrehStart(bereichId: nil, abHier: false))
        #expect(DrehSeite.start(auswahl: .abHier(Kennung()), plan: plan) == DrehStart(bereichId: nil, abHier: false))
    }

    @Test("Ein dynamischer Dreh hat keine Teile; Nochmal bleibt Nachdrehen; ohne Sprech-Teil gibt es keinen")
    func drehAnlegen() throws {
        let plan = SteuerungBau.plan()
        let jetzt = Zeitpunkt(millisekunden: 0)
        let dyn = try #require(DrehSeite.drehAnlegen(
            videoId: plan.videoId, plan: plan, auswahl: .teil(t2.id), bisherige: [], start: jetzt, dynamisch: true))
        #expect(dyn.art == .dynamisch)
        #expect(dyn.teilIds.isEmpty)
        let nochmal = try #require(DrehSeite.drehAnlegen(
            videoId: plan.videoId, plan: plan, auswahl: .nochmal([t2.id]), bisherige: [], start: jetzt, dynamisch: true))
        #expect(nochmal.art == .nachdrehen)
        let alt = try #require(DrehSeite.drehAnlegen(
            videoId: plan.videoId, plan: plan, auswahl: .alles, bisherige: [], start: jetzt))
        #expect(alt.art == .teilFuerTeil)
        let nurBild = Teil(titel: "Bild", art: .bRoll, festeDauerMs: 4000)
        let bildPlan = Plan(videoId: plan.videoId, abschnitte: [Abschnitt(titel: "Bilder", farbe: 1, zielDauerMs: 4000, teile: [nurBild])])
        #expect(DrehSeite.drehAnlegen(videoId: plan.videoId, plan: bildPlan, auswahl: .teil(nurBild.id), bisherige: [], start: jetzt, dynamisch: true) == nil)
    }

    @Test("Der Start aus der Pille steht im Ereignis und die Seite findet danach dieselbe Auswahl und denselben offenen Dreh")
    func startImEreignis() async throws {
        for (start, erwartet) in [
            (DrehStart(bereichId: t2.id, abHier: false), AufnahmeAuswahl.teil(t2.id)),
            (DrehStart(bereichId: t2.id, abHier: true), AufnahmeAuswahl.abHier(t2.id)),
            (DrehStart(bereichId: nil, abHier: false), AufnahmeAuswahl.alles),
        ] {
            let lauf = DA10Lauf(erkennung: true)
            await lauf.steuerung.startSetzen(bereichId: start.bereichId, abHier: start.abHier)
            try await lauf.aufnahmeBeginnen()
            await lauf.sagen("Today we cast a ring.")
            await lauf.zeit(await lauf.pauseMachen())
            let ereignisse = await lauf.alle()
            let erster = try #require(ereignisse.first { $0.art == .aufnahmeStart })
            #expect(erster.aufnahmeBereichId == start.bereichId)
            #expect(erster.aufnahmeAbHier == start.abHier)
            #expect(DrehSeite.auswahl(dreh: lauf.dreh, plan: lauf.plan, ereignisse: ereignisse) == erwartet)
            let offen = DrehSeite.offenerDreh(
                videoId: lauf.plan.videoId, drehs: [DrehMitEreignissen(dreh: lauf.dreh, ereignisse: ereignisse)],
                plan: lauf.plan, geraetId: KleinerDreh.geraet)
            #expect(offen?.id == lauf.dreh.id)
        }
    }

    // MARK: Die Seite während des Drehs

    /// Aufnahme mit Erkennung; liest erst Teil 1 vor, dann Teil 2, dann nur den Anfang von Teil 3.
    private func gelesen(erkennung: Bool) async throws -> DA10Lauf {
        let lauf = DA10Lauf(erkennung: erkennung)
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hello there my friend. Welcome to the shop.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        await lauf.sagen("Today we cast a ring.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        await lauf.sagen("That is")
        return lauf
    }

    private func stand(_ lauf: DA10Lauf, aufnahmeLaeuft: Bool = true) async -> DrehTimelineStand {
        let ablauf = await lauf.steuerung.ablaufStand()
        let live = await lauf.steuerung.laufenderStand()
        let zeiger = await lauf.steuerung.bereichZeiger()
        return DrehSeite.timelineStand(
            plan: lauf.plan, tempo: nil, drehs: [], laufend: ablauf, stand: live, zeigerBereich: zeiger,
            jetztMs: await lauf.jetzt(), aufnahmeLaeuft: aufnahmeLaeuft)
    }

    @Test("Mit Erkennung zählen die Takes schon während der Aufnahme an den Pillen, der letzte ist vorläufig")
    func takesImLauf() async throws {
        let lauf = try await gelesen(erkennung: true)
        let live = try #require(await lauf.steuerung.laufenderStand())
        #expect(live.takes.count >= 2)
        let s = await stand(lauf)
        // Die Chips sind genau die Takes der Erkennung, in derselben Reihenfolge
        #expect(s.anzeige.chips.map { $0.takeId } == live.takes.map { $0.take.takeId })
        #expect(s.anzeige.chips.map { $0.fest } == live.takes.map { $0.fest })
        #expect(s.anzeige.zahl == live.takes.count)
        for chip in s.anzeige.chips { #expect(chip.wort == (chip.fest ? DrehSeite.festWort : DrehSeite.vorlaeufigWort)) }
        // Jede Pille zeigt, wie viele Takes in ihr liegen
        for take in live.takes {
            let pille = try #require(s.timeline.pille(take.take.bereichId))
            #expect(pille.takes >= 1)
        }
        // Der letzte Take läuft noch und ist vorläufig: seine Pille hat den gestrichelten Rand
        if let letzter = live.takes.last, !letzter.fest {
            #expect(s.anzeige.vorlaeufigePillen.contains(letzter.take.bereichId))
        }
        // Ein Zeiger steht auf der Timeline
        let zeiger = try #require(s.zeigerMs)
        #expect(zeiger > 0)
    }

    @Test("Was die Seite im Lauf zeigt, passt zum Ergebnis am Ende (dieselben Bereiche in derselben Reihenfolge)")
    func laufUndErgebnis() async throws {
        let lauf = try await gelesen(erkennung: true)
        let live = try #require(await lauf.steuerung.laufenderStand())
        await lauf.zeit(await lauf.pauseMachen())
        let imLauf = try #require(await lauf.steuerung.laufenderStand())
        // Der laufende Dreh der Seite, solange die Aufnahme läuft: die Aufnahme geschlossen, die Takes der Erkennung dabei
        let ablauf = await lauf.steuerung.ablaufStand()
        #expect(ablauf.aufnahmeOffen)
        let kopie = DrehSeite.laufenderDreh(ablauf: ablauf, stand: imLauf, jetztMs: await lauf.jetzt())
        let ausKopie = DA10Hilfe.ergebnisse(kopie.ereignisse)
        #expect(ausKopie.count == 1)
        #expect(DA10Hilfe.arten(kopie.ereignisse).filter { $0 == .aufnahmeEnde }.count == 1)
        try await lauf.steuerung.pause()
        let ergebnisse = DA10Hilfe.ergebnisse(await lauf.alle())
        #expect(ergebnisse.count == 1)
        let ende = ergebnisse[0].takes.map { $0.bereichId }
        #expect(imLauf.takes.map { $0.take.bereichId } == ende)
        #expect(ausKopie[0].takes.map { $0.bereichId } == ende)
        #expect(ausKopie[0].clip == ergebnisse[0].clip)
        // Die Takes vor dem Zuhören am Ende sind eine Anfangsfolge des Ergebnisses
        let vorher = live.takes.map { $0.take.bereichId }
        #expect(Array(ende.prefix(vorher.count)) == vorher)
        // Die Seite hat den Dreh nicht verändert: im Ablauf vor der Pause stand kein Ergebnis
        #expect(DA10Hilfe.ergebnisse(ablauf.ereignisse).isEmpty)
    }

    @Test("Ohne Erkennung gibt es keine Chips, aber den Zeiger; ohne Aufnahme keinen Zeiger")
    func ohneErkennung() async throws {
        let lauf = try await gelesen(erkennung: false)
        let s = await stand(lauf)
        #expect(s.anzeige.chips.isEmpty)
        #expect(s.anzeige.vorlaeufigePillen.isEmpty)
        #expect(s.zeigerMs != nil)
        let still = await stand(lauf, aufnahmeLaeuft: false)
        #expect(still.zeigerMs == nil)
        #expect(still.anzeige == ErkennungsAnzeige.leer)
    }

    @Test("Die laufende Aufnahme verändert den Ablauf der Steuerung nicht")
    func keineNebenwirkung() async throws {
        let lauf = try await gelesen(erkennung: true)
        let vorher = await lauf.steuerung.ablaufStand().ereignisse
        _ = await stand(lauf)
        _ = await stand(lauf)
        let nachher = await lauf.steuerung.ablaufStand().ereignisse
        #expect(vorher == nachher)
        #expect(DA10Hilfe.arten(nachher).filter { $0 == .takesErkannt }.isEmpty)
    }

    @Test("Der Zeiger wächst mit der Aufnahme")
    func zeigerWaechst() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hello there")
        let a = try #require(await stand(lauf).zeigerMs)
        await lauf.sagen("my friend.")
        let b = try #require(await stand(lauf).zeigerMs)
        #expect(b > a)
    }

    @Test("Die Seite zeigt im dynamischen Dreh die Szene unter dem Zeiger")
    func seitenStand() async throws {
        let lauf = DA10Lauf(erkennung: false)
        await lauf.steuerung.startSetzen(bereichId: t2.id, abHier: true)
        let vor = DrehSeite.dynamischerStand(await lauf.steuerung.ansicht(), zeigerBereich: await lauf.steuerung.bereichZeiger(), plan: lauf.plan)
        #expect(vor.phase == .bereit)
        #expect(vor.teilId == nil)
        try await lauf.aufnahmeBeginnen()
        for erwartet in [t2.id, t3.id] {
            let zeiger = await lauf.steuerung.bereichZeiger()
            #expect(zeiger == erwartet)
            let s = DrehSeite.dynamischerStand(await lauf.steuerung.ansicht(), zeigerBereich: zeiger, plan: lauf.plan)
            #expect(s.phase == .aufnahme)
            #expect(s.teilId == erwartet)
            let nr = try #require(lauf.plan.alleTeile.firstIndex { $0.id == erwartet })
            #expect(s.teilNummer == nr + 1)
            await lauf.zeit(await lauf.pauseMachen())
            if erwartet == t2.id { try await lauf.steuerung.weiter() }
        }
    }

    // MARK: Pillen

    @Test("Hinter jeder Pille steht eine Szene des Plans")
    func szeneHinterPille() async throws {
        let lauf = DA10Lauf(erkennung: true)
        let timeline = GrosseTimeline.bauen(plan: lauf.plan, tempo: nil, drehs: [])
        #expect(!timeline.pillen.isEmpty)
        let szenen = Set(lauf.plan.alleTeile.map { $0.id })
        for pille in timeline.pillen {
            let id = try #require(DrehSeite.szeneId(pille: pille, plan: lauf.plan))
            #expect(szenen.contains(id))
            if pille.ebene == .szene { #expect(id == pille.id) }
        }
    }

    // MARK: Beispiel für die Bilder

    @Test("Die Beispiel-Timeline der Bilder geht den Weg der App: Chips fest und vorläufig, Pille gestrichelt, Zeiger da; ohne Erkennung keine Chips")
    func beispielTimeline() throws {
        let plan = SteuerungBau.plan()
        let mit = DrehSeite.beispielTimeline(plan: plan, tempo: nil, fest: [t1.id], vorlaeufig: t2.id)
        #expect(mit.anzeige.chips.count == 2)
        #expect(mit.anzeige.chips.first?.fest == true)
        #expect(mit.anzeige.chips.last?.fest == false)
        let vorlaeufig = try #require(mit.anzeige.chips.last)
        #expect(mit.anzeige.vorlaeufigePillen.contains(vorlaeufig.bereichId))
        let zeiger = try #require(mit.zeigerMs)
        #expect(zeiger > 0)
        #expect(zeiger <= mit.timeline.gesamtMs)
        let pille = try #require(mit.timeline.pille(t1.id))
        #expect(pille.takes > 0)
        let ohne = DrehSeite.beispielTimeline(plan: plan, tempo: nil, fest: [], vorlaeufig: nil, erkennung: false, zeigerBereich: t1.id)
        #expect(ohne.anzeige.chips.isEmpty)
        #expect(ohne.anzeige.vorlaeufigePillen.isEmpty)
        #expect(ohne.zeigerMs != nil)
        let vor = DrehSeite.beispielTimeline(plan: plan, tempo: nil, fest: [t1.id], vorlaeufig: nil, laeuft: false)
        #expect(vor.zeigerMs == nil)
        #expect(vor.anzeige.chips.isEmpty)
        let gedreht = try #require(vor.timeline.pille(t1.id))
        #expect(gedreht.takes > 0)
    }
}
