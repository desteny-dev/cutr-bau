import Foundation
import Testing
@testable import DrehKern

// Auftrag 09: Dreh-Ablauf, Ereignisse, Takes, Nachdrehen. Alles erfunden.

@Suite("Dreh-Ablauf: Teil für Teil")
struct TeilFuerTeilTests {
    @Test("Beispiel des Auftrags: Takes, Bester Take, Bilanz")
    func beispiel() throws {
        let a = try DrehBeispiele.teilFuerTeilLive()
        #expect(a.zustand == .fertig)
        let takes = TakeKurz.liste(TakeAbleitung.takes(a.mitEreignissen))
        #expect(takes == [
            TakeKurz(TeilId.hook, 0, 14, .nochmal, 1),
            TakeKurz(TeilId.hook, 14, 31, .gut, 2),
            TakeKurz(TeilId.stand, 31, 66, .gut, 1),
            TakeKurz(TeilId.dreiFehler, 66, 90, .gut, 1),
        ])
        let plan = try DrehBeispiele.plan()
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen])
        #expect(bilanz.text == "1:30 aufgenommen · 4 Takes in 3 Teilen")
        #expect(bilanz.teile.map { $0.teilId } == [TeilId.hook, TeilId.stand, TeilId.dreiFehler])
        #expect(bilanz.anzahl(.gut) == 3)
        #expect(bilanz.nachdrehen.isEmpty)
        let hook = bilanz.teile[0]
        #expect(hook.besterTake?.nummer == 2)
        #expect(hook.besterTake?.vonMs == 14000)
    }

    @Test("Beispiel live = Beispiel-Datei (gleiche Ereignisse, gleiche Takes)")
    func beispielGleichDatei() throws {
        let a = try DrehBeispiele.teilFuerTeilLive()
        let datei = try DrehBeispiele.mitEreignissen("teil_fuer_teil")
        #expect(KleinerDreh.zeitUndArt(a.ereignisse) == KleinerDreh.zeitUndArt(datei.ereignisse))
        #expect(a.ereignisse.map { $0.teilId } == datei.ereignisse.map { $0.teilId })
        #expect(a.ereignisse.map { $0.urteil } == datei.ereignisse.map { $0.urteil })
        #expect(a.ereignisse.map { $0.drehId } == datei.ereignisse.map { $0.drehId })
        #expect(TakeKurz.liste(TakeAbleitung.takes(a.mitEreignissen)) == TakeKurz.liste(TakeAbleitung.takes(datei)))
    }

    @Test("B-Roll wird übersprungen")
    func bRollUebersprungen() throws {
        var a = try DrehBeispiele.ablauf("teil_fuer_teil")
        #expect(a.teile == [TeilId.hook, TeilId.stand, TeilId.dreiFehler])
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        #expect(a.aktuellerTeil == TeilId.stand)
        try DrehBeispiele.spielen(&a, [(20, .weiter)])
        #expect(a.aktuellerTeil == TeilId.dreiFehler)
    }

    @Test("Starten, Nochmal, Weiter: Ereignisse und Take-Nummer")
    func startenNochmalWeiter() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        #expect(a.zustand == .bereit)
        let start = try a.eingabe(.starten, zeitMs: 0)
        #expect(KleinerDreh.arten(start) == [.aufnahmeStart, .takeStart])
        #expect(a.zustand == .laeuft)
        #expect(a.aktuelleTakeNummer == 1)
        let nochmal = try a.eingabe(.nochmal, zeitMs: 5000)
        #expect(KleinerDreh.arten(nochmal) == [.takeEnde, .takeStart])
        #expect(nochmal[0].urteil == .nochmal)
        #expect(a.aktuelleTakeNummer == 2)
        let weiter = try a.eingabe(.weiter, zeitMs: 9000)
        #expect(KleinerDreh.arten(weiter) == [.takeEnde, .takeStart])
        #expect(weiter[0].urteil == .gut)
        #expect(weiter[1].teilId == t[1])
        #expect(a.aktuelleTakeNummer == 1)
        // Letztes Weiter: Dreh fertig, die Kamera läuft 5 s nach (FP2, M2); erst dann das Aufnahme-Ende.
        let ende = try a.eingabe(.weiter, zeitMs: 15000)
        #expect(KleinerDreh.arten(ende) == [.takeEnde])
        #expect(a.zustand == .fertig)
        #expect(a.takeLaeuft == false)
        #expect(a.aufnahmeOffen)
        #expect(a.nachlaufBisMs == 20000)
        let stopp = try a.nachlaufBeenden(zeitMs: 20000)
        #expect(KleinerDreh.arten(stopp) == [.aufnahmeEnde])
        #expect(a.aufnahmeOffen == false)
        #expect(a.nachlaufBisMs == nil)
        let nochmals = try a.nachlaufBeenden(zeitMs: 21000)
        #expect(nochmals.isEmpty)
    }

    @Test("Ereignisse werden nur angehängt, Zeiten in ms steigen nie")
    func nurAngehaengt() throws {
        var a = try DrehBeispiele.ablauf("teil_fuer_teil")
        let schritte: [(Int, DrehEingabe)] = [
            (0, .starten), (14, .nochmal), (31, .weiter), (52, .weiter), (54, .rueckgaengig),
            (66, .weiter), (70, .merken), (90, .weiter),
        ]
        for (sekunde, eingabe) in schritte {
            let vorher = a.ereignisse
            let neu = try a.eingabe(eingabe, zeitMs: sekunde * 1000)
            #expect(a.ereignisse == vorher + neu)
        }
        let zeiten = a.ereignisse.map { $0.zeitMs }
        #expect(zeiten == zeiten.sorted())
        #expect(Set(a.ereignisse.map { $0.id }).count == a.ereignisse.count)
    }

    @Test("Merken setzt eine Marke am laufenden Teil, ändert keine Takes")
    func merken() throws {
        let plan = KleinerDreh.plan(1)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten)])
        let m = try a.eingabe(.merken, zeitMs: 3000)
        #expect(KleinerDreh.arten(m) == [.merken])
        #expect(m[0].teilId == plan.alleTeile[0].id)
        try DrehBeispiele.spielen(&a, [(8, .weiter)])
        #expect(TakeAbleitung.takes(a.mitEreignissen).count == 1)
    }

    @Test("Text-Modus wechseln (auch vor dem Start), gleicher Modus ergibt nichts")
    func textModus() throws {
        var a = KleinerDreh.ablauf(KleinerDreh.plan(1))
        #expect(a.textModus == .ablesen)
        let neu = try a.eingabe(.textModus(.frei), zeitMs: 0)
        #expect(KleinerDreh.arten(neu) == [.textModus])
        #expect(neu[0].daten[DatenSchluessel.modus] == .text("frei"))
        #expect(a.textModus == .frei)
        let nochmal = try a.eingabe(.textModus(.frei), zeitMs: 0)
        #expect(nochmal.isEmpty)
        #expect(a.zustand == .bereit)
    }

    @Test("Fertig mitten im Take: Take abgebrochen, Teil bekommt ?")
    func fertigMittenImTake() throws {
        let plan = KleinerDreh.plan(1)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten)])
        let ende = try a.eingabe(.fertig, zeitMs: 10000)
        #expect(KleinerDreh.arten(ende) == [.takeEnde, .aufnahmeEnde])
        #expect(ende[0].urteil == .abgebrochen)
        #expect(a.zustand == .fertig)
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen])
        #expect(bilanz.teile.map { $0.zeichen } == [.pruefen])
        #expect(bilanz.text == "0:10 aufgenommen · 1 Take in 1 Teil")
    }

    @Test("Falscher Zustand, Zeit zurück, keine Teile: Fehler, nichts geschrieben")
    func fehler() throws {
        let plan = KleinerDreh.plan(2)
        var a = KleinerDreh.ablauf(plan)
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.nochmal, zeitMs: 0) } == .nichtMoeglich(.bereit))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.weiter, zeitMs: 0) } == .nichtMoeglich(.bereit))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.pause, zeitMs: 0) } == .nichtMoeglich(.bereit))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.fertig, zeitMs: 0) } == .nichtMoeglich(.bereit))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.rueckgaengig, zeitMs: 0) } == .nichtsRueckgaengig)
        #expect(a.ereignisse.isEmpty)
        try DrehBeispiele.spielen(&a, [(10, .starten)])
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.starten, zeitMs: 11000) } == .nichtMoeglich(.laeuft))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.fortsetzen, zeitMs: 11000) } == .nichtMoeglich(.laeuft))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.nochmal, zeitMs: 5000) } == .zeitZurueck)
        try DrehBeispiele.spielen(&a, [(20, .pause)])
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.weiter, zeitMs: 21000) } == .nichtMoeglich(.pause))
        try DrehBeispiele.spielen(&a, [(25, .fertig)])
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.merken, zeitMs: 26000) } == .nichtMoeglich(.fertig))
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.fertig, zeitMs: 26000) } == .nichtMoeglich(.fertig))

        var leer = KleinerDreh.ablauf(plan, teile: [])
        #expect(DrehBeispiele.fehler { _ = try leer.eingabe(.starten, zeitMs: 0) } == .keineTeile)
    }
}

@Suite("Dreh-Ablauf: Rückgängig und Pause")
struct RueckgaengigPauseTests {
    @Test("Rückgängig genau 5 s nach Weiter wirkt: Teil zurück, Take läuft weiter")
    func rueckgaengigNach5s() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        #expect(a.rueckgaengigBisMs == 15000)
        let r = try a.eingabe(.rueckgaengig, zeitMs: 15000)
        #expect(KleinerDreh.arten(r) == [.rueckgaengig])
        #expect(a.aktuellerTeil == t[0])
        #expect(a.takeLaeuft)
        #expect(a.aktuelleTakeNummer == 1)
        #expect(a.rueckgaengigBisMs == nil)
        try DrehBeispiele.spielen(&a, [(20, .weiter)])
        #expect(a.aktuelleTakeNummer == 1)
        try DrehBeispiele.spielen(&a, [(30, .weiter)])
        #expect(TakeKurz.liste(TakeAbleitung.takes(a.mitEreignissen)) == [
            TakeKurz(t[0], 0, 20, .gut, 1),
            TakeKurz(t[1], 20, 30, .gut, 1),
        ])
    }

    @Test("Rückgängig 6 s nach Weiter hat keine Wirkung")
    func rueckgaengigNach6s() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let vorher = a.ereignisse
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.rueckgaengig, zeitMs: 16000) } == .zuSpaet)
        #expect(a.ereignisse == vorher)
        #expect(a.aktuellerTeil == t[1])
        try DrehBeispiele.spielen(&a, [(30, .weiter)])
        #expect(TakeKurz.liste(TakeAbleitung.takes(a.mitEreignissen)) == [
            TakeKurz(t[0], 0, 10, .gut, 1),
            TakeKurz(t[1], 10, 30, .gut, 1),
        ])
    }

    @Test("Ein zu spätes Rückgängig in einer Datei wird beim Ableiten übergangen")
    func spaetesRueckgaengigInDatei() throws {
        let plan = KleinerDreh.plan(2)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten)])
        let weiter = try a.eingabe(.weiter, zeitMs: 10000)
        try DrehBeispiele.spielen(&a, [(30, .weiter)])
        let ohne = TakeAbleitung.takes(a.mitEreignissen)
        let spaet = Ereignis(drehId: a.dreh.id, geraetId: KleinerDreh.geraet, zeitMs: 16000, art: .rueckgaengig,
                             daten: [DatenSchluessel.ereignisIds: .liste(weiter.map { .text($0.id.text) })])
        let mit = DrehMitEreignissen(dreh: a.dreh, ereignisse: a.ereignisse + [spaet])
        #expect(TakeAbleitung.takes(mit) == ohne)
    }

    @Test("Kein Rückgängig nach Nochmal, nicht zweimal")
    func rueckgaengigNurNachWeiter() throws {
        var a = KleinerDreh.ablauf(KleinerDreh.plan(2))
        try DrehBeispiele.spielen(&a, [(0, .starten), (5, .nochmal)])
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.rueckgaengig, zeitMs: 6000) } == .nichtsRueckgaengig)
        try DrehBeispiele.spielen(&a, [(10, .weiter), (11, .rueckgaengig)])
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.rueckgaengig, zeitMs: 12000) } == .nichtsRueckgaengig)
    }

    @Test("Rückgängig nach dem letzten Weiter: Dreh läuft wieder")
    func rueckgaengigNachLetztemWeiter() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        #expect(a.zustand == .fertig)
        try DrehBeispiele.spielen(&a, [(12, .rueckgaengig)])
        #expect(a.zustand == .laeuft)
        #expect(a.takeLaeuft)
        try DrehBeispiele.spielen(&a, [(20, .weiter)])
        #expect(a.zustand == .fertig)
        #expect(TakeKurz.liste(TakeAbleitung.takes(a.mitEreignissen)) == [TakeKurz(t[0], 0, 20, .gut, 1)])
        #expect(Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen]).aufgenommenMs == 20000)
    }

    @Test("Pause mitten im Take: Take abgebrochen, neuer Clip, Pause zählt nicht")
    func pauseMittenImTake() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let pause = try a.eingabe(.pause, zeitMs: 20000)
        #expect(KleinerDreh.arten(pause) == [.takeEnde, .pause, .aufnahmeEnde])
        #expect(pause[0].urteil == .abgebrochen)
        #expect(a.zustand == .pause)
        #expect(a.aktuellerTeil == t[1])
        let weiter = try a.eingabe(.fortsetzen, zeitMs: 50000)
        #expect(KleinerDreh.arten(weiter) == [.aufnahmeStart, .takeStart])
        #expect(a.aktuelleTakeNummer == 2)
        try DrehBeispiele.spielen(&a, [(60, .weiter)])
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(TakeKurz.liste(takes) == [
            TakeKurz(t[0], 0, 10, .gut, 1),
            TakeKurz(t[1], 10, 20, .abgebrochen, 1),
            TakeKurz(t[1], 50, 60, .gut, 2),
        ])
        #expect(takes.map { $0.clip } == [1, 1, 2])
        #expect(takes[2].clipStartMs == 50000)
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen])
        #expect(bilanz.text == "0:30 aufgenommen · 3 Takes in 2 Teilen")
        #expect(bilanz.teile[1].besterTake?.nummer == 2)
    }

    @Test("Fertig in der Pause schreibt nichts mehr")
    func fertigInPause() throws {
        var a = KleinerDreh.ablauf(KleinerDreh.plan(1))
        try DrehBeispiele.spielen(&a, [(0, .starten), (5, .pause)])
        let ende = try a.eingabe(.fertig, zeitMs: 9000)
        #expect(ende.isEmpty)
        #expect(a.zustand == .fertig)
    }
}

@Suite("Dreh-Ablauf: In einem durch")
struct InEinemDurchTests {
    @Test("Letztes Weiter beendet nicht; Knöpfe ergeben ohne Bestätigung keine Takes")
    func knoepfeOhneTakes() throws {
        let plan = KleinerDreh.plan(2)
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let letztes = try a.eingabe(.weiter, zeitMs: 20000)
        #expect(KleinerDreh.arten(letztes) == [.takeEnde])
        #expect(a.zustand == .laeuft)
        #expect(a.takeLaeuft == false)
        let m = try a.eingabe(.merken, zeitMs: 22000)
        #expect(m[0].teilId == nil)
        let ende = try a.eingabe(.fertig, zeitMs: 30000)
        #expect(KleinerDreh.arten(ende) == [.aufnahmeEnde])
        #expect(TakeAbleitung.takes(a.mitEreignissen).isEmpty)
        #expect(Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen]).text == "0:30 aufgenommen · 0 Takes in 0 Teilen")
    }

    @Test("Ohne „Alles bestätigen“ wird keine Zuordnung übernommen")
    func ohneBestaetigung() throws {
        var a = try DrehBeispiele.ablauf("in_einem_durch")
        try DrehBeispiele.spielen(&a, [(0, .starten), (372, .fertig)])
        try a.vorschlaegeSetzen(DrehBeispiele.vorschlaege())
        #expect(a.zuordnung.count == 7)
        #expect(a.zuordnungBestaetigt == false)
        #expect(TakeAbleitung.takes(a.mitEreignissen).isEmpty)
    }

    @Test("7 Vorschläge in 5 Teilen, einer unsicher, ein Teil ohne Take")
    func szenario() throws {
        let a = try DrehBeispiele.inEinemDurchLive()
        let plan = try DrehBeispiele.plan()
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen])
        #expect(bilanz.text == "6:12 aufgenommen · 7 Takes in 5 Teilen")
        #expect(bilanz.anzahl(.gut) == 4)
        #expect(bilanz.anzahl(.pruefen) == 1)
        #expect(bilanz.anzahl(.nachdrehen) == 1)
        #expect(bilanz.nachdrehen == [TeilId.formOfen, TeilId.warten])
        let dreiFehler = bilanz.teile[0]
        #expect(dreiFehler.takes.map { $0.nummer } == [1, 2])
        #expect(dreiFehler.besterTake?.vonMs == 21000)
        let form = bilanz.teile[3]
        #expect(form.teilId == TeilId.formOfen)
        #expect(form.takes.map { $0.sicher } == [false])
        #expect(form.takes.map { $0.urteil } == [nil])
        #expect(form.besterTake == nil)
    }

    @Test("Szenario live = Beispiel-Datei; „Form und Ofen“ von Hand ✓")
    func szenarioGleichDatei() throws {
        var a = try DrehBeispiele.inEinemDurchLive()
        try a.zeichenSetzen(.gut, teilId: TeilId.formOfen, zeitMs: 385_000)
        let datei = try DrehBeispiele.mitEreignissen("in_einem_durch")
        #expect(KleinerDreh.zeitUndArt(a.ereignisse) == KleinerDreh.zeitUndArt(datei.ereignisse))
        #expect(TakeKurz.liste(TakeAbleitung.takes(a.mitEreignissen)) == TakeKurz.liste(TakeAbleitung.takes(datei)))
        let plan = try DrehBeispiele.plan()
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [datei])
        #expect(bilanz.nachdrehen == [TeilId.warten])
        let form = bilanz.teile[3]
        #expect(form.zeichen == .gut)
        #expect(form.vonHand)
        #expect(form.besterTake?.vonMs == 242_000)
    }

    @Test("Zuordnung ändern vor dem Bestätigen: Take wandert in einen anderen Teil")
    func zuordnungGeaendertVorher() throws {
        var a = try DrehBeispiele.ablauf("in_einem_durch")
        try DrehBeispiele.spielen(&a, [(0, .starten), (372, .fertig)])
        try a.vorschlaegeSetzen(DrehBeispiele.vorschlaege())
        let g = try a.zuordnungAendern(nummer: 6, teilId: TeilId.warten, vonMs: 242_000, bisMs: 300_000, zeitMs: 376_000)
        #expect(KleinerDreh.arten(g) == [.zuordnungGeaendert])
        #expect(g[0].daten[DatenSchluessel.nummer] == .ganzzahl(6))
        #expect(TakeAbleitung.takes(a.mitEreignissen).isEmpty)
        try a.zuordnungBestaetigen(zeitMs: 380_000)
        let bilanz = Bilanz.berechnen(plan: try DrehBeispiele.plan(), drehs: [a.mitEreignissen])
        #expect(bilanz.nachdrehen == [TeilId.formOfen])
        #expect(bilanz.teile[5].besterTake?.vonMs == 242_000)
    }

    @Test("Zuordnung ändern nach dem Bestätigen gilt sofort")
    func zuordnungGeaendertNachher() throws {
        var a = try DrehBeispiele.inEinemDurchLive()
        try a.zuordnungAendern(nummer: 6, teilId: TeilId.formOfen, vonMs: 243_000, bisMs: 299_000, zeitMs: 390_000)
        let plan = try DrehBeispiele.plan()
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen])
        #expect(bilanz.nachdrehen == [TeilId.warten])
        #expect(bilanz.teile[3].besterTake?.vonMs == 243_000)
        #expect(bilanz.takeZahl == 7)
    }

    @Test("Zuordnung: Fehler bei falscher Nummer, fremdem Teil, falscher Art")
    func zuordnungFehler() throws {
        var a = try DrehBeispiele.ablauf("in_einem_durch")
        try DrehBeispiele.spielen(&a, [(0, .starten)])
        #expect(DrehBeispiele.fehler { try a.vorschlaegeSetzen([]) } == .nichtMoeglich(.laeuft))
        try DrehBeispiele.spielen(&a, [(10, .fertig)])
        try a.vorschlaegeSetzen(DrehBeispiele.vorschlaege())
        #expect(DrehBeispiele.fehler {
            _ = try a.zuordnungAendern(nummer: 8, teilId: TeilId.riss, vonMs: 0, bisMs: 1, zeitMs: 20000)
        } == .unbekannteNummer)
        #expect(DrehBeispiele.fehler {
            _ = try a.zuordnungAendern(nummer: 1, teilId: TeilId.hook, vonMs: 0, bisMs: 1, zeitMs: 20000)
        } == .unbekannterTeil)
        var t = try DrehBeispiele.teilFuerTeilLive()
        #expect(DrehBeispiele.fehler { try t.vorschlaegeSetzen(DrehBeispiele.vorschlaege()) } == .nurInEinemDurch)
        #expect(DrehBeispiele.fehler { _ = try t.zuordnungBestaetigen(zeitMs: 100_000) } == .nurInEinemDurch)
    }
}

@Suite("Dreh-Ablauf: Zeichen, Bester Take, Nachdrehen")
struct NachdrehenTests {
    @Test("Zeichen ✓ ? ✕")
    func zeichen() {
        #expect(TeilZeichen.gut.symbol == "✓")
        #expect(TeilZeichen.pruefen.symbol == "?")
        #expect(TeilZeichen.nachdrehen.symbol == "✕")
    }

    @Test("Nur Nochmal ergibt ?; ✓ von Hand nimmt den letzten Take")
    func nurNochmal() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .nochmal), (20, .fertig)])
        let vorher = TakeAbleitung.teile([a.mitEreignissen], teilIds: [t])[0]
        #expect(vorher.zeichen == .pruefen)
        #expect(vorher.besterTake == nil)
        try a.zeichenSetzen(.gut, teilId: t, zeitMs: 25000)
        let nachher = TakeAbleitung.teile([a.mitEreignissen], teilIds: [t])[0]
        #expect(nachher.zeichen == .gut)
        #expect(nachher.vonHand)
        #expect(nachher.besterTake?.nummer == 2)
    }

    @Test("✓ von Hand an einem Teil ohne Take gilt nicht")
    func hakenOhneTake() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .fertig)])
        try a.zeichenSetzen(.gut, teilId: t[1], zeitMs: 11000)
        #expect(TakeAbleitung.teile([a.mitEreignissen], teilIds: t).map { $0.zeichen } == [.pruefen, .nachdrehen])
    }

    @Test("Bester Take von Hand geht vor; ein späterer guter Take löst ihn ab")
    func besterTakeVonHand() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan, nummer: 1)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter), (12, .rueckgaengig), (20, .nochmal), (30, .weiter)])
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(TakeKurz.liste(takes) == [TakeKurz(t, 0, 20, .nochmal, 1), TakeKurz(t, 20, 30, .gut, 2)])
        #expect(TakeAbleitung.teile([a.mitEreignissen], teilIds: [t])[0].besterTake?.nummer == 2)
        try a.besterTake(takes[0], zeitMs: 40000)
        let hand = TakeAbleitung.teile([a.mitEreignissen], teilIds: [t])[0]
        #expect(hand.besterTake?.nummer == 1)
        #expect(hand.zeichen == .gut)

        var b = DrehAblauf(dreh: KleinerDreh.dreh(plan, nummer: 2, art: .nachdrehen, teile: [t]), plan: plan,
                           geraetId: KleinerDreh.geraet, bisherigeTakes: [t: 2])
        try DrehBeispiele.spielen(&b, [(0, .starten)])
        #expect(b.aktuelleTakeNummer == 3)
        try DrehBeispiele.spielen(&b, [(8, .weiter)])
        let neu = TakeAbleitung.teile([a.mitEreignissen, b.mitEreignissen], teilIds: [t])[0]
        #expect(neu.besterTake?.nummer == 3)
        #expect(neu.besterTake?.drehId == b.dreh.id)
    }

    @Test("✕ von Hand: Teil kommt auf die Nachdreh-Liste, ein neuer guter Take macht ihn ✓")
    func kreuzVonHand() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter), (20, .weiter)])
        try a.zeichenSetzen(.nachdrehen, teilId: t[0], zeitMs: 30000)
        let liste = Bilanz.nachdrehListe(plan: plan, drehs: [a.mitEreignissen])
        #expect(liste == [t[0]])
        #expect(Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen]).teile[0].besterTake == nil)

        var b = KleinerDreh.ablauf(plan, nummer: 2, art: .nachdrehen, teile: liste)
        #expect(b.teile == [t[0]])
        try DrehBeispiele.spielen(&b, [(0, .starten), (7, .weiter)])
        #expect(b.zustand == .fertig)
        let danach = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen, b.mitEreignissen])
        #expect(danach.nachdrehen.isEmpty)
        #expect(danach.teile[0].besterTake?.nummer == 2)
        // Dreh 1: 0–25 s (der Nachlauf nach dem letzten Weiter zählt, die Kamera lief); Dreh 2: 0–7 s (Clip noch offen).
        #expect(danach.text == "0:32 aufgenommen · 3 Takes in 2 Teilen")
    }

    @Test("Nachdrehen des Teils ohne Take: live = Beispiel-Datei, danach alles ✓")
    func nachdrehenSzenario() throws {
        let plan = try DrehBeispiele.plan()
        let durch = try DrehBeispiele.mitEreignissen("in_einem_durch")
        let liste = Bilanz.nachdrehListe(plan: plan, drehs: [durch])
        #expect(liste == [TeilId.warten])
        let dreh = try DrehBeispiele.dreh("nachdrehen")
        #expect(dreh.art == .nachdrehen)
        #expect(dreh.teilIds == liste)

        var bisher: [Kennung: Int] = [:]
        for take in TakeAbleitung.takes([durch]) { bisher[take.teilId, default: 0] += 1 }
        var a = DrehAblauf(dreh: dreh, plan: plan, geraetId: DrehBeispiele.geraet, bisherigeTakes: bisher)
        try DrehBeispiele.spielen(&a, [(0, .starten), (18, .nochmal), (41, .weiter)])
        #expect(a.zustand == .fertig)
        _ = try a.nachlaufBeenden(zeitMs: 41000)
        let datei = try DrehBeispiele.mitEreignissen("nachdrehen")
        #expect(KleinerDreh.zeitUndArt(a.ereignisse) == KleinerDreh.zeitUndArt(datei.ereignisse))

        let bilanz = Bilanz.berechnen(plan: plan, drehs: [durch, datei])
        #expect(bilanz.text == "6:53 aufgenommen · 9 Takes in 6 Teilen")
        #expect(bilanz.anzahl(.gut) == 6)
        #expect(bilanz.nachdrehen.isEmpty)
        let warten = bilanz.teile[5]
        #expect(warten.teilId == TeilId.warten)
        #expect(TakeKurz.liste(warten.takes) == [
            TakeKurz(TeilId.warten, 0, 18, .nochmal, 1),
            TakeKurz(TeilId.warten, 18, 41, .gut, 2),
        ])
        #expect(warten.besterTake?.nummer == 2)
    }

    @Test("Take-Nummern zählen je Teil über alle Drehs (nach Dreh-Nummer)")
    func nummernUeberDrehs() throws {
        let tft = try DrehBeispiele.mitEreignissen("teil_fuer_teil")
        let durch = try DrehBeispiele.mitEreignissen("in_einem_durch")
        let ergebnis = TakeAbleitung.teile([durch, tft], teilIds: [TeilId.dreiFehler])[0]
        #expect(ergebnis.takes.map { $0.nummer } == [1, 2, 3])
        #expect(ergebnis.takes.map { $0.drehId } == [tft.dreh.id, durch.dreh.id, durch.dreh.id])
        #expect(ergebnis.besterTake?.nummer == 3)
    }

    @Test("Stand: Teile mit ✓ gehen in Stand.von; einige Teile ✓ ergibt „teils gedreht“, alle ✓ ergibt „gedreht“")
    func standGedreht() throws {
        let plan = try DrehBeispiele.plan()
        let video = try Beispiele.lesen(Video.self, "video", "day13")
        let drehs = [
            try DrehBeispiele.mitEreignissen("teil_fuer_teil"),
            try DrehBeispiele.mitEreignissen("in_einem_durch"),
            try DrehBeispiele.mitEreignissen("nachdrehen"),
        ]
        let gut = TakeAbleitung.teileMitBrauchbaremTake(drehs)
        #expect(gut == Set([TeilId.hook, TeilId.stand, TeilId.dreiFehler, TeilId.riss, TeilId.eigentlich,
                            TeilId.formOfen, TeilId.giessen, TeilId.warten]))
        #expect(Stand.von(video: video, plan: plan, teileMitBrauchbaremTake: gut) == .teilsGedreht)
        var kurz = plan
        for i in kurz.abschnitte.indices {
            kurz.abschnitte[i].teile.removeAll { $0.art != .bRoll && !gut.contains($0.id) }
        }
        #expect(Stand.von(video: video, plan: kurz, teileMitBrauchbaremTake: gut) == .gedreht)
    }
}

@Suite("Dreh-Ablauf: Ereignis-Datei und Ableiten")
struct EreignisDateiTests {
    @Test("Abgeschnittene letzte Zeile wird übersprungen, Takes bleiben gleich")
    func abgeschnitten() throws {
        let daten = try DrehBeispiele.datei("teil_fuer_teil")
        let ganz = try EreignisDatei.lesen(daten)
        #expect(ganz.abgeschnitten == false)
        #expect(ganz.ereignisse.count == 14)
        let kurz = try EreignisDatei.lesen(Data(daten.prefix(daten.count - 20)))
        #expect(kurz.abgeschnitten)
        #expect(kurz.ereignisse.count == 13)
        #expect(kurz.ereignisse == Array(ganz.ereignisse.prefix(13)))
        let dreh = try DrehBeispiele.dreh("teil_fuer_teil")
        let plan = try DrehBeispiele.plan()
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [DrehMitEreignissen(dreh: dreh, ereignisse: kurz.ereignisse)])
        #expect(bilanz.text == "1:30 aufgenommen · 4 Takes in 3 Teilen")
    }

    @Test("Absturz mitten im Take: Take und Clip laufen bis zum letzten Ereignis")
    func absturz() throws {
        let plan = KleinerDreh.plan(1)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (30, .merken)])
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(TakeKurz.liste(takes) == [TakeKurz(plan.alleTeile[0].id, 0, 30, .abgebrochen, 1)])
        #expect(Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen]).aufgenommenMs == 30000)
    }

    @Test("Kaputte Zeile mitten in der Datei wird übersprungen und gezählt, die anderen bleiben (FKA, M6)")
    func kaputteZeile() throws {
        let daten = try DrehBeispiele.datei("nachdrehen")
        let ganz = try EreignisDatei.lesen(daten)
        // Beispiel-Datei mit LF oder CRLF (Git am PC): `Zeilen` teilt beides (D8F).
        var zeilen = Zeilen.teilen(String(decoding: daten, as: UTF8.self))
        zeilen[2] = "{kaputt"
        let gelesen = try EreignisDatei.lesen(Data((zeilen.joined(separator: "\n") + "\n").utf8))
        #expect(gelesen.kaputteZeilen == 1)
        #expect(gelesen.abgeschnitten == false)
        #expect(gelesen.uebersprungen == 1)
        var ohneDritte = ganz.ereignisse
        ohneDritte.remove(at: 2)
        #expect(gelesen.ereignisse == ohneDritte)
    }

    @Test("Schreiben und Lesen ergibt dieselben Ereignisse; CRLF und Leerzeilen stören nicht")
    func rundlauf() throws {
        let a = try DrehBeispiele.teilFuerTeilLive()
        let daten = try EreignisDatei.schreiben(a.ereignisse)
        let gelesen = try EreignisDatei.lesen(daten)
        #expect(gelesen.ereignisse == a.ereignisse)
        #expect(gelesen.abgeschnitten == false)
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.hasSuffix("\n"))
        #expect(text.components(separatedBy: "\n").count == a.ereignisse.count + 1)
        let crlf = Data(("\n" + text.replacingOccurrences(of: "\n", with: "\r\n")).utf8)
        let ausCrlf = try EreignisDatei.lesen(crlf)
        #expect(ausCrlf.ereignisse == a.ereignisse)
        let leer = try EreignisDatei.lesen(Data())
        #expect(leer.ereignisse.isEmpty)
        #expect(leer.abgeschnitten == false)
    }

    @Test("Zweimal ableiten ergibt dasselbe (alle drei Beispiel-Drehs)")
    func zweimalAbleiten() throws {
        let plan = try DrehBeispiele.plan()
        for name in ["teil_fuer_teil", "in_einem_durch", "nachdrehen"] {
            let erst = try DrehBeispiele.mitEreignissen(name)
            let dann = try DrehBeispiele.mitEreignissen(name)
            #expect(TakeAbleitung.takes(erst) == TakeAbleitung.takes(dann))
            #expect(Bilanz.berechnen(plan: plan, drehs: [erst]) == Bilanz.berechnen(plan: plan, drehs: [dann]))
        }
        let drei = try ["teil_fuer_teil", "in_einem_durch", "nachdrehen"].map { try DrehBeispiele.mitEreignissen($0) }
        let vorwaerts = Bilanz.berechnen(plan: plan, drehs: drei)
        let rueckwaerts = Bilanz.berechnen(plan: plan, drehs: Array(drei.reversed()))
        #expect(vorwaerts == rueckwaerts)
        #expect(vorwaerts.text == "8:23 aufgenommen · 13 Takes in 8 Teilen")
    }

    @Test("Bilanz-Zeit kommt aus DauerText: m:ss bzw. h:mm:ss, gerundet")
    func zeitText() {
        #expect(DauerText.uhr(ms: 0) == "0:00")
        #expect(DauerText.uhr(ms: 59_999) == "1:00")
        #expect(DauerText.uhr(ms: 90_000) == "1:30")
        #expect(DauerText.uhr(ms: 3_723_000) == "1:02:03")
    }
}
