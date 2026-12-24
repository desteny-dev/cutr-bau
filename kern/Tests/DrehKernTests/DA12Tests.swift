import Foundation
import Testing
@testable import DrehKern

// Auftrag DA12: die Erkennung im Dreh. Der Start eines dynamischen Drehs, die Szene unter dem Zeiger und dass das, was die Erkennung
// im Lauf sieht, zum Ergebnis am Ende passt. (Seit Auftrag FP zeigt die Film-Seite den Dreh; die Timeline-Regeln der alten Seite sind weg.)
// Erwartete Zahlen kommen aus dem Code selbst (Stand der Steuerung, End-Durchgang), nicht aus dem Kopf.

@Suite("Erkennung in der Dreh-Seite (DA12)")
struct DA12Tests {
    let t1 = SteuerungBau.t1
    let t2 = SteuerungBau.t2
    let t3 = SteuerungBau.t3

    @Test("Mit gekoppelten Kameras gibt es die Erkennung nicht")
    func kameras() {
        #expect(DrehSeite.erkennungMoeglich(mitKameras: false))
        #expect(!DrehSeite.erkennungMoeglich(mitKameras: true))
    }

    // MARK: Start und Dreh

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
        let faelle: [(start: (bereichId: Kennung?, abHier: Bool), erwartet: AufnahmeAuswahl)] = [
            ((t2.id, false), .teil(t2.id)),
            ((t2.id, true), .abHier(t2.id)),
            ((nil, false), .alles),
        ]
        for (start, erwartet) in faelle {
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

    @Test("Was die Erkennung im Lauf sieht, passt zum Ergebnis am Ende (dieselben Bereiche in derselben Reihenfolge)")
    func laufUndErgebnis() async throws {
        let lauf = try await gelesen(erkennung: true)
        let live = try #require(await lauf.steuerung.laufenderStand())
        await lauf.zeit(await lauf.pauseMachen())
        let imLauf = try #require(await lauf.steuerung.laufenderStand())
        let ablauf = await lauf.steuerung.ablaufStand()
        #expect(ablauf.aufnahmeOffen)
        try await lauf.steuerung.pause()
        let ergebnisse = DA10Hilfe.ergebnisse(await lauf.alle())
        #expect(ergebnisse.count == 1)
        let ende = ergebnisse[0].takes.map { $0.bereichId }
        #expect(imLauf.takes.map { $0.take.bereichId } == ende)
        // Die Takes vor dem Zuhören am Ende sind eine Anfangsfolge des Ergebnisses
        let vorher = live.takes.map { $0.take.bereichId }
        #expect(Array(ende.prefix(vorher.count)) == vorher)
        // Vor der Pause stand im Ablauf kein Ergebnis
        #expect(DA10Hilfe.ergebnisse(ablauf.ereignisse).isEmpty)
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
}
