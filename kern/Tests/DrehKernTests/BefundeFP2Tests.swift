import Foundation
import Testing
@testable import DrehKern

// Auftrag FDA: Befunde aus berichte/PRUEFUNG_FP2.md. Alles erfunden.

/// Hilfen für das Wiederherstellen (H2): Schritte abspielen, nach jedem Schritt abbrechen und wiederherstellen.
enum Wieder {
    typealias Schritt = (inout DrehAblauf) throws -> Void

    /// Was die App vom Ablauf sieht.
    struct Bild: Equatable {
        var zustand: DrehZustand
        var teil: Kennung?
        var takeLaeuft: Bool
        var takeNummer: Int?
        var rueckgaengigBis: Int?
        var aufnahmeOffen: Bool
        var nachlaufBis: Int?
        var textModus: DrehTextModus
        var zuordnung: [TakeVorschlag]
        var bestaetigt: Bool

        init(_ a: DrehAblauf) {
            zustand = a.zustand
            teil = a.aktuellerTeil
            takeLaeuft = a.takeLaeuft
            takeNummer = a.aktuelleTakeNummer
            rueckgaengigBis = a.rueckgaengigBisMs
            aufnahmeOffen = a.aufnahmeOffen
            nachlaufBis = a.nachlaufBisMs
            textModus = a.textModus
            zuordnung = a.zuordnung
            bestaetigt = a.zuordnungBestaetigt
        }
    }

    static func knopf(_ eingabe: DrehEingabe, _ ms: Int) -> Schritt {
        { (a: inout DrehAblauf) throws in _ = try a.eingabe(eingabe, zeitMs: ms) }
    }

    static func zeichen(_ z: TeilZeichen, _ teil: Kennung, _ ms: Int) -> Schritt {
        { (a: inout DrehAblauf) throws in _ = try a.zeichenSetzen(z, teilId: teil, zeitMs: ms) }
    }

    /// Ereignisse ohne Kennungen (die sind nach dem Wiederherstellen neu).
    static func kurz(_ ereignisse: [Ereignis]) -> [String] {
        ereignisse.map { "\($0.zeitMs) \($0.art.rawValue) \($0.teilId?.text ?? "-") \($0.urteil?.rawValue ?? "-")" }
    }

    static func wiederherstellen(_ dreh: Dreh, _ plan: Plan, _ ereignisse: [Ereignis],
                                 bisherigeTakes: [Kennung: Int] = [:]) -> DrehAblauf {
        DrehAblauf.wiederherstellen(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, ereignisse: ereignisse,
                                    bisherigeTakes: bisherigeTakes)
    }

    /// Nach jedem Schritt abbrechen, wiederherstellen, weiterspielen = gleiches Ergebnis wie ohne Abbruch.
    static func nachJedemSchritt(_ name: String, plan: Plan, dreh: Dreh, _ schritte: [Schritt]) throws {
        var ganz = DrehAblauf(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet)
        var bilder = [Bild(ganz)]
        for s in schritte {
            try s(&ganz)
            bilder.append(Bild(ganz))
        }
        let soll = kurz(ganz.ereignisse)
        let sollTakes = TakeAbleitung.takes(ganz.mitEreignissen)
        let sollBilanz = Bilanz.berechnen(plan: plan, drehs: [ganz.mitEreignissen])
        for k in 0...schritte.count {
            var a = DrehAblauf(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet)
            for s in schritte[..<k] { try s(&a) }
            var b = wiederherstellen(dreh, plan, a.ereignisse)
            #expect(b.ereignisse == a.ereignisse, "\(name): Ereignisse nach Schritt \(k)")
            #expect(Bild(b) == bilder[k], "\(name): wiederhergestellt nach Schritt \(k)")
            for s in schritte[k...] { try s(&b) }
            #expect(kurz(b.ereignisse) == soll, "\(name): weitergespielt ab Schritt \(k)")
            #expect(TakeAbleitung.takes(b.mitEreignissen) == sollTakes, "\(name): Takes ab Schritt \(k)")
            #expect(Bilanz.berechnen(plan: plan, drehs: [b.mitEreignissen]) == sollBilanz, "\(name): Bilanz ab Schritt \(k)")
            #expect(Bild(b) == Bild(ganz), "\(name): Zustand am Ende ab Schritt \(k)")
        }
    }

    /// Nach jedem einzelnen Ereignis (auch mitten in einem Knopf) abbrechen: wiederherstellen, offene Aufnahme
    /// beenden; danach läuft nichts mehr, und aus der Pause geht es mit einem neuen Clip weiter.
    static func nachJedemEreignis(_ name: String, plan: Plan, dreh: Dreh, _ schritte: [Schritt]) throws {
        var ganz = DrehAblauf(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet)
        for s in schritte { try s(&ganz) }
        for n in 0...ganz.ereignisse.count {
            let datei = Array(ganz.ereignisse.prefix(n))
            var b = wiederherstellen(dreh, plan, datei)
            #expect(b.ereignisse == datei, "\(name): \(n) Ereignisse")
            _ = b.offeneAufnahmeBeenden()
            #expect(b.aufnahmeOffen == false, "\(name): Aufnahme offen nach \(n) Ereignissen")
            #expect(b.zustand != .laeuft, "\(name): läuft noch nach \(n) Ereignissen")
            let nochmal = wiederherstellen(dreh, plan, b.ereignisse)
            #expect(Bild(nochmal) == Bild(b), "\(name): zweimal wiederhergestellt nach \(n) Ereignissen")
            if b.zustand == .pause {
                let weiter = try b.eingabe(.fortsetzen, zeitMs: (b.ereignisse.map { $0.zeitMs }.max() ?? 0) + 1000)
                #expect(KleinerDreh.arten(weiter) == [.aufnahmeStart, .takeStart], "\(name): fortsetzen nach \(n)")
            }
        }
    }

    /// Teil für Teil mit allem: Text-Modus, Nochmal, Rückgängig, Doppeltipp, Merken, Pause, Nachlauf, Zeichen.
    static func teilFuerTeil(_ t: [Kennung]) -> [Schritt] {
        [
            knopf(.starten, 0), knopf(.textModus(.frei), 4000), knopf(.nochmal, 5000), knopf(.weiter, 9000),
            knopf(.rueckgaengig, 10_000), knopf(.weiter, 12_000), knopf(.merken, 15_000), knopf(.pause, 20_000),
            knopf(.fortsetzen, 30_000), knopf(.weiter, 40_000), knopf(.weiter, 40_300), knopf(.weiter, 45_000),
            knopf(.rueckgaengig, 47_000), knopf(.weiter, 52_000), zeichen(.nachdrehen, t[0], 60_000),
            zeichen(.gut, t[2], 61_000),
        ]
    }

    /// In einem durch bis zur Zuordnung und einem Zeichen danach.
    static func inEinemDurch(_ t: [Kennung]) -> [Schritt] {
        let vorschlaege = [
            TakeVorschlag(teilId: t[0], vonMs: 1000, bisMs: 9000, sicher: true, abdeckung: 90),
            TakeVorschlag(teilId: t[1], vonMs: 16_000, bisMs: 24_000, sicher: false, abdeckung: 60),
        ]
        return [
            knopf(.starten, 0), knopf(.weiter, 10_000), knopf(.rueckgaengig, 12_000), knopf(.weiter, 15_000),
            knopf(.weiter, 25_000), knopf(.merken, 26_000), knopf(.fertig, 30_000),
            // Die Vorschläge stehen in keinem Ereignis; nach dem Wiederherstellen rechnet die App sie neu.
            { (a: inout DrehAblauf) throws in
                try a.vorschlaegeSetzen(vorschlaege)
                _ = try a.zuordnungAendern(nummer: 2, teilId: t[1], vonMs: 15_500, bisMs: 24_500, zeitMs: 35_000)
            },
            { (a: inout DrehAblauf) throws in _ = try a.zuordnungBestaetigen(zeitMs: 40_000) },
            zeichen(.pruefen, t[1], 45_000),
        ]
    }
}

@Suite("FP2 H1: ✕ von Hand bleibt bis zum nächsten guten Take")
struct KreuzBleibtTests {
    /// Dreh 1: ein guter Take, danach ✕ von Hand.
    static func mitKreuz(_ plan: Plan) throws -> DrehAblauf {
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        try a.zeichenSetzen(.nachdrehen, teilId: plan.alleTeile[0].id, zeitMs: 20_000)
        return a
    }

    @Test("Nur ein abgebrochener Nachdreh-Take: weiter ✕, auf der Nachdreh-Liste, kein Bester Take")
    func abgebrochen() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        let a = try Self.mitKreuz(plan)
        var b = KleinerDreh.ablauf(plan, nummer: 2, art: .nachdrehen, teile: [t])
        try DrehBeispiele.spielen(&b, [(0, .starten), (5, .fertig)])
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen, b.mitEreignissen])
        #expect(bilanz.teile[0].takes.map { $0.urteil } == [.gut, .abgebrochen])
        #expect(bilanz.teile[0].zeichen == .nachdrehen)
        #expect(bilanz.teile[0].vonHand)
        #expect(bilanz.teile[0].besterTake == nil)
        #expect(Bilanz.nachdrehListe(plan: plan, drehs: [a.mitEreignissen, b.mitEreignissen]) == [t])
    }

    @Test("Nochmal und abgebrochen ändern ✕ nicht; erst ein guter Take macht ✓")
    func nochmalDannGut() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        let a = try Self.mitKreuz(plan)
        var b = KleinerDreh.ablauf(plan, nummer: 2, art: .nachdrehen, teile: [t])
        try DrehBeispiele.spielen(&b, [(0, .starten), (5, .nochmal), (8, .fertig)])
        let danach = TakeAbleitung.teile([a.mitEreignissen, b.mitEreignissen], teilIds: [t])[0]
        #expect(danach.zeichen == .nachdrehen)
        #expect(danach.besterTake == nil)

        var c = KleinerDreh.ablauf(plan, nummer: 3, art: .nachdrehen, teile: [t])
        try DrehBeispiele.spielen(&c, [(0, .starten), (6, .weiter)])
        let gut = TakeAbleitung.teile([a.mitEreignissen, b.mitEreignissen, c.mitEreignissen], teilIds: [t])[0]
        #expect(gut.zeichen == .gut)
        #expect(gut.vonHand == false)
        #expect(gut.besterTake?.drehId == c.dreh.id)
        #expect(gut.besterTake?.nummer == 4)
    }

    @Test("? von Hand bleibt bei einem abgebrochenen Take")
    func fragezeichenBleibt() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        try a.zeichenSetzen(.pruefen, teilId: t, zeitMs: 20_000)
        var b = KleinerDreh.ablauf(plan, nummer: 2, art: .nachdrehen, teile: [t])
        try DrehBeispiele.spielen(&b, [(0, .starten), (5, .fertig)])
        let teil = TakeAbleitung.teile([a.mitEreignissen, b.mitEreignissen], teilIds: [t])[0]
        #expect(teil.zeichen == .pruefen)
        #expect(teil.vonHand)
    }
}

@Suite("FP2 H2: Dreh aus der Ereignis-Datei wiederherstellen")
struct WiederherstellenTests {
    @Test("Teil für Teil: nach jedem Schritt abbrechen, wiederherstellen, weiterspielen = ohne Abbruch")
    func teilFuerTeilJederSchritt() throws {
        let plan = KleinerDreh.plan(3)
        let t = plan.alleTeile.map { $0.id }
        try Wieder.nachJedemSchritt("Teil für Teil", plan: plan, dreh: KleinerDreh.dreh(plan), Wieder.teilFuerTeil(t))
    }

    @Test("In einem durch: nach jedem Schritt abbrechen, wiederherstellen, weiterspielen = ohne Abbruch")
    func inEinemDurchJederSchritt() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        try Wieder.nachJedemSchritt("In einem durch", plan: plan, dreh: KleinerDreh.dreh(plan, art: .inEinemDurch),
                                    Wieder.inEinemDurch(t))
    }

    @Test("Nach jedem einzelnen Ereignis abbrechen: offene Aufnahme endet, Pause lässt sich fortsetzen")
    func jedesEreignis() throws {
        let plan3 = KleinerDreh.plan(3)
        try Wieder.nachJedemEreignis("Teil für Teil", plan: plan3, dreh: KleinerDreh.dreh(plan3),
                                     Wieder.teilFuerTeil(plan3.alleTeile.map { $0.id }))
        let plan2 = KleinerDreh.plan(2)
        try Wieder.nachJedemEreignis("In einem durch", plan: plan2, dreh: KleinerDreh.dreh(plan2, art: .inEinemDurch),
                                     Wieder.inEinemDurch(plan2.alleTeile.map { $0.id }))
    }

    @Test("Absturz mitten im Take: Take abgebrochen, Pause, Aufnahme-Ende am letzten Ereignis; fortsetzen = neuer Clip")
    func absturzMittenImTake() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        let dreh = KleinerDreh.dreh(plan)
        var a = DrehAblauf(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter), (18, .merken)])
        var b = Wieder.wiederherstellen(dreh, plan, a.ereignisse)
        #expect(b.zustand == .laeuft)
        #expect(b.aktuellerTeil == t[1])
        #expect(b.aktuelleTakeNummer == 1)
        let ende = b.offeneAufnahmeBeenden()
        #expect(KleinerDreh.arten(ende) == [.takeEnde, .pause, .aufnahmeEnde])
        #expect(ende.map { $0.zeitMs } == [18_000, 18_000, 18_000])
        #expect(ende[0].urteil == .abgebrochen)
        #expect(b.zustand == .pause)
        #expect(b.offeneAufnahmeBeenden().isEmpty)
        try DrehBeispiele.spielen(&b, [(60, .fortsetzen), (70, .weiter)])
        let takes = TakeAbleitung.takes(b.mitEreignissen)
        #expect(TakeKurz.liste(takes) == [
            TakeKurz(t[0], 0, 10, .gut, 1),
            TakeKurz(t[1], 10, 18, .abgebrochen, 1),
            TakeKurz(t[1], 60, 70, .gut, 2),
        ])
        #expect(takes.map { $0.clip } == [1, 1, 2])
    }

    @Test("Absturz vor dem ersten Take: Fortsetzen beginnt beim ersten Teil")
    func absturzVorDemErstenTake() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        let dreh = KleinerDreh.dreh(plan)
        let start = Ereignis(drehId: dreh.id, geraetId: KleinerDreh.geraet, zeitMs: 0, art: .aufnahmeStart)
        var b = Wieder.wiederherstellen(dreh, plan, [start])
        #expect(KleinerDreh.arten(b.offeneAufnahmeBeenden()) == [.pause, .aufnahmeEnde])
        let weiter = try b.eingabe(.fortsetzen, zeitMs: 5000)
        #expect(KleinerDreh.arten(weiter) == [.aufnahmeStart, .takeStart])
        #expect(b.aktuellerTeil == t[0])
    }

    @Test("Eine späte Entscheidung verlängert die offene Aufnahme nicht")
    func spaeteEntscheidung() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        let dreh = KleinerDreh.dreh(plan)
        func e(_ ms: Int, _ art: EreignisArt, _ daten: [String: JSONWert] = [:]) -> Ereignis {
            Ereignis(drehId: dreh.id, geraetId: KleinerDreh.geraet, zeitMs: ms, art: art, daten: daten)
        }
        let datei = [
            e(0, .aufnahmeStart), e(0, .takeStart, [DatenSchluessel.teilId: .text(t.text)]), e(30_000, .merken),
            e(86_400_000, .urteilGesetzt, [DatenSchluessel.teilId: .text(t.text),
                                           DatenSchluessel.zeichen: .text(TeilZeichen.nachdrehen.rawValue)]),
        ]
        let mit = DrehMitEreignissen(dreh: dreh, ereignisse: datei)
        #expect(TakeKurz.liste(TakeAbleitung.takes(mit)) == [TakeKurz(t, 0, 30, .abgebrochen, 1)])
        #expect(Bilanz.berechnen(plan: plan, drehs: [mit]).aufgenommenMs == 30_000)
        var b = Wieder.wiederherstellen(dreh, plan, datei)
        let ende = b.offeneAufnahmeBeenden()
        #expect(ende.map { $0.zeitMs } == [30_000, 30_000, 30_000])
        #expect(TakeKurz.liste(TakeAbleitung.takes(b.mitEreignissen)) == [TakeKurz(t, 0, 30, .abgebrochen, 1)])
        #expect(Bilanz.berechnen(plan: plan, drehs: [b.mitEreignissen]).aufgenommenMs == 30_000)
    }

    @Test("Fertig in der Pause: mit Dreh-Ende fertig, ohne in Pause; eine Entscheidung danach macht fertig")
    func fertigInDerPause() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var dreh = KleinerDreh.dreh(plan)
        var a = DrehAblauf(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet)
        try DrehBeispiele.spielen(&a, [(0, .starten), (5, .pause), (9, .fertig)])
        #expect(Wieder.wiederherstellen(dreh, plan, a.ereignisse).zustand == .pause)
        dreh.ende = Zeitpunkt(millisekunden: 9000)
        var b = Wieder.wiederherstellen(dreh, plan, a.ereignisse)
        #expect(b.zustand == .fertig)
        try b.zeichenSetzen(.gut, teilId: t, zeitMs: 12_000)
        var ohneEnde = dreh
        ohneEnde.ende = nil
        #expect(Wieder.wiederherstellen(ohneEnde, plan, b.ereignisse).zustand == .fertig)
    }
}

@Suite("FP2 M1: Doppeltipp auf Weiter, kurze Takes")
struct DoppeltippTests {
    @Test("Zweites Weiter binnen 500 ms wird verschluckt; danach zählt Weiter wieder")
    func doppeltipp() throws {
        let plan = KleinerDreh.plan(3)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let zweites = try a.eingabe(.weiter, zeitMs: 10_300)
        #expect(zweites.isEmpty)
        let grenze = try a.eingabe(.weiter, zeitMs: 10_500)
        #expect(grenze.isEmpty)
        #expect(a.aktuellerTeil == t[1])
        #expect(a.takeLaeuft)
        #expect(a.rueckgaengigBisMs == 15_000)
        let drittes = try a.eingabe(.weiter, zeitMs: 10_600)
        #expect(KleinerDreh.arten(drittes) == [.takeEnde, .takeStart])
        #expect(a.aktuellerTeil == t[2])
        // Der Take von 0,6 s ist gut, wird aber nicht von selbst Bester Take: der Teil bekommt „?“.
        let teil = TakeAbleitung.teile([a.mitEreignissen], teilIds: [t[1]])[0]
        #expect(teil.takes.map { $0.dauerMs } == [600])
        #expect(teil.zeichen == .pruefen)
        #expect(teil.besterTake == nil)
        // ✓ von Hand nimmt ihn trotzdem.
        try DrehBeispiele.spielen(&a, [(20, .weiter)])
        try a.zeichenSetzen(.gut, teilId: t[1], zeitMs: 30_000)
        #expect(TakeAbleitung.teile([a.mitEreignissen], teilIds: [t[1]])[0].besterTake?.dauerMs == 600)
    }

    @Test("Doppeltipp auf das letzte Weiter: kein Fehler, nichts geschrieben")
    func doppeltippAmEnde() throws {
        var a = KleinerDreh.ablauf(KleinerDreh.plan(1))
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let vorher = a.ereignisse
        let zweites = try a.eingabe(.weiter, zeitMs: 10_200)
        #expect(zweites.isEmpty)
        #expect(a.ereignisse == vorher)
        #expect(a.zustand == .fertig)
    }

    @Test("Ein Take unter 1 s löst den besten Take nicht ab")
    func kurzerTakeLoestNichtAb() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        var b = KleinerDreh.ablauf(plan, nummer: 2, art: .nachdrehen, teile: [t])
        try DrehBeispiele.spielen(&b, [(0, .starten)])
        _ = try b.eingabe(.weiter, zeitMs: 400)
        let teil = TakeAbleitung.teile([a.mitEreignissen, b.mitEreignissen], teilIds: [t])[0]
        #expect(teil.takes.map { $0.urteil } == [.gut, .gut])
        #expect(teil.zeichen == .gut)
        #expect(teil.besterTake?.nummer == 1)
        #expect(teil.besterTake?.drehId == a.dreh.id)
        #expect(TakeAbleitung.kuerzesterBesterMs == 1000)
    }
}

@Suite("FP2 M2: Nachlauf nach dem letzten Weiter")
struct NachlaufTests {
    @Test("Rückgängig im Nachlauf: Dreh läuft wieder, kein Aufnahme-Ende, ein Clip")
    func rueckgaengigImNachlauf() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        #expect(a.zustand == .fertig)
        #expect(a.nachlaufBisMs == 15_000)
        #expect(a.rueckgaengigBisMs == 15_000)
        let r = try a.eingabe(.rueckgaengig, zeitMs: 15_000)
        #expect(KleinerDreh.arten(r) == [.rueckgaengig])
        #expect(a.zustand == .laeuft)
        #expect(a.nachlaufBisMs == nil)
        #expect(a.aufnahmeOffen)
        try DrehBeispiele.spielen(&a, [(20, .weiter)])
        _ = try a.nachlaufBeenden(zeitMs: 25_000)
        #expect(!a.ereignisse.dropLast().contains { $0.art == .aufnahmeEnde })
        #expect(a.ereignisse.filter { $0.art == .aufnahmeEnde }.map { $0.zeitMs } == [25_000])
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(TakeKurz.liste(takes) == [TakeKurz(t, 0, 20, .gut, 1)])
        #expect(takes.map { $0.clip } == [1])
        #expect(Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen]).aufgenommenMs == 25_000)
    }

    @Test("Rückgängig nach dem Nachlauf: zu spät")
    func rueckgaengigZuSpaet() throws {
        var a = KleinerDreh.ablauf(KleinerDreh.plan(1))
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let vorher = a.ereignisse
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.rueckgaengig, zeitMs: 15_001) } == .zuSpaet)
        #expect(a.ereignisse == vorher)
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.merken, zeitMs: 16_000) } == .nichtMoeglich(.fertig))
        #expect(a.ereignisse == vorher)
    }

    @Test("Entscheidung nach dem Nachlauf: zuerst Aufnahme-Ende am Ende des Nachlaufs")
    func entscheidungNachDemNachlauf() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let neu = try a.zeichenSetzen(.nachdrehen, teilId: t, zeitMs: 30_000)
        #expect(KleinerDreh.zeitUndArt(neu) == ["15000 aufnahme_ende", "30000 urteil_gesetzt"])
        #expect(a.aufnahmeOffen == false)
        #expect(Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen]).aufgenommenMs == 15_000)
    }

    @Test("Entscheidung im Nachlauf: kein Aufnahme-Ende, kein Rückgängig mehr; Kamera stoppt danach")
    func entscheidungImNachlauf() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let neu = try a.zeichenSetzen(.pruefen, teilId: t, zeitMs: 12_000)
        #expect(KleinerDreh.arten(neu) == [.urteilGesetzt])
        #expect(a.aufnahmeOffen)
        #expect(a.rueckgaengigBisMs == nil)
        #expect(DrehBeispiele.fehler { _ = try a.eingabe(.rueckgaengig, zeitMs: 13_000) } == .nichtsRueckgaengig)
        let stopp = try a.nachlaufBeenden(zeitMs: 15_000)
        #expect(KleinerDreh.zeitUndArt(stopp) == ["15000 aufnahme_ende"])
    }

    @Test("In einem durch: kein Nachlauf, das letzte Weiter beendet nichts")
    func inEinemDurchOhneNachlauf() throws {
        var a = KleinerDreh.ablauf(KleinerDreh.plan(1), art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        #expect(a.zustand == .laeuft)
        #expect(a.nachlaufBisMs == nil)
        let stopp = try a.nachlaufBeenden(zeitMs: 15_000)
        #expect(stopp.isEmpty)
    }
}

@Suite("FP2 M3: Neustart der Stimme im Dreh")
struct NeustartImDrehTests {
    /// Das Beispiel aus Auftrag 10 als Teil eines Drehs; spielt alle Wörter und gibt Meldungen und Ereignisse.
    static func mitlesen(_ a: inout DrehAblauf, _ text: TeilText) throws -> (meldungen: [String], ereignisse: [Ereignis]) {
        var m = Mitlesen(teile: [text])
        var meldungen: [String] = []
        var ereignisse: [Ereignis] = []
        for w in Sprechen.beispiel {
            guard let n = m.gehoert(w).neustart else { continue }
            let r = try a.neustart(n, zeitMs: w.bisMs)
            ereignisse += r.ereignisse
            if let meldung = r.meldung { meldungen.append(meldung) }
        }
        return (meldungen, ereignisse)
    }

    @Test("Beispiel aus Auftrag 10: Meldung „Take 2“ = Take 2 der Bilanz; der Anlauf davor ist „Nochmal“")
    func beispiel() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        let text = TeilText(teilId: t, nummer: 4, saetze: Sprechen.beispielTeil.saetze)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten)])
        let r = try Self.mitlesen(&a, text)
        let beginn = Sprechen.beispiel[12].vonMs
        #expect(r.meldungen == ["Neustart erkannt: Teil 4, Take 2 beginnt"])
        #expect(KleinerDreh.arten(r.ereignisse) == [.neustartErkannt])
        #expect(r.ereignisse.first?.daten[DatenSchluessel.beginnMs] == .ganzzahl(beginn))
        #expect(a.aktuelleTakeNummer == 2)
        #expect(Wieder.wiederherstellen(a.dreh, plan, a.ereignisse).aktuelleTakeNummer == 2)
        try DrehBeispiele.spielen(&a, [(12, .weiter)])
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen])
        let takes = bilanz.teile[0].takes
        #expect(takes.map { $0.nummer } == [1, 2])
        #expect(takes.map { $0.urteil } == [.nochmal, .gut])
        #expect(takes.map { $0.vonMs } == [0, beginn])
        #expect(takes.map { $0.bisMs } == [beginn, 12_000])
        #expect(bilanz.teile[0].besterTake?.nummer == 2)
        #expect(bilanz.text == "0:12 aufgenommen · 2 Takes in 1 Teil")
    }

    @Test("Nachdrehen: die Meldung zählt frühere Drehs mit (Take 4), wie die Bilanz")
    func nachdrehen() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        let text = TeilText(teilId: t, nummer: 4, saetze: Sprechen.beispielTeil.saetze)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (5, .nochmal), (10, .weiter)])
        var b = DrehAblauf(dreh: KleinerDreh.dreh(plan, nummer: 2, art: .nachdrehen, teile: [t]), plan: plan,
                           geraetId: KleinerDreh.geraet, bisherigeTakes: [t: 2])
        try DrehBeispiele.spielen(&b, [(0, .starten)])
        let r = try Self.mitlesen(&b, text)
        #expect(r.meldungen == ["Neustart erkannt: Teil 4, Take 4 beginnt"])
        try DrehBeispiele.spielen(&b, [(12, .weiter)])
        let teil = Bilanz.berechnen(plan: plan, drehs: [a.mitEreignissen, b.mitEreignissen]).teile[0]
        #expect(teil.takes.map { $0.nummer } == [1, 2, 3, 4])
        #expect(teil.takes.map { $0.urteil } == [.nochmal, .gut, .nochmal, .gut])
        #expect(teil.besterTake?.nummer == 4)
    }

    @Test("Neustart im Satz: nur Meldung; fremder Teil oder vor dem Take: nichts")
    func nichtGanzerTeil() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        // Vergleichswert vor den Neustarts: Take von Teil 1 plus der laufende Take von Teil 2.
        let takesVorher = TakeAbleitung.takes(a.mitEreignissen).count
        let satz = Neustart(zeitMs: 12_000, teil: 1, teilId: t[1], teilNummer: 2, satz: 1, ganzerTeil: false, takeNummer: 1)
        let s = try a.neustart(satz, zeitMs: 13_000)
        #expect(s.ereignisse.isEmpty)
        #expect(s.meldung == "Neustart erkannt: Teil 2, Satz 2")
        let fremd = Neustart(zeitMs: 12_000, teil: 0, teilId: t[0], teilNummer: 1, satz: 0, ganzerTeil: true, takeNummer: 2)
        let f = try a.neustart(fremd, zeitMs: 13_000)
        #expect(f.ereignisse.isEmpty)
        #expect(f.meldung == nil)
        let frueh = Neustart(zeitMs: 9_000, teil: 1, teilId: t[1], teilNummer: 2, satz: 0, ganzerTeil: true, takeNummer: 2)
        let v = try a.neustart(frueh, zeitMs: 13_000)
        #expect(v.ereignisse.isEmpty)
        #expect(v.meldung == nil)
        #expect(a.aktuelleTakeNummer == 1)
        #expect(TakeAbleitung.takes(a.mitEreignissen).count == takesVorher)
    }

    @Test("In einem durch: Neustart nur gemeldet, Takes teilt erst das Zuordnen")
    func inEinemDurch() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten)])
        let n = Neustart(zeitMs: 5_000, teil: 0, teilId: t, teilNummer: 1, satz: 0, ganzerTeil: true, takeNummer: 2)
        let r = try a.neustart(n, zeitMs: 6_000)
        #expect(r.ereignisse.isEmpty)
        #expect(r.meldung == n.meldung)
    }
}

@Suite("FP2 M4: In einem durch – höhere Abdeckung gewinnt")
struct AbdeckungGewinntTests {
    /// Zwei Takes desselben Teils aus der Zuordnung; Beginn des besten Takes.
    static func bester(_ erste: Int?, _ zweite: Int?) throws -> Int? {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (30, .fertig)])
        try a.vorschlaegeSetzen([
            TakeVorschlag(teilId: t, vonMs: 1000, bisMs: 10_000, sicher: true, abdeckung: erste),
            TakeVorschlag(teilId: t, vonMs: 12_000, bisMs: 20_000, sicher: true, abdeckung: zweite),
        ])
        try a.zuordnungBestaetigen(zeitMs: 35_000)
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(takes.map { $0.abdeckung } == [erste, zweite])
        return TakeAbleitung.teile([a.mitEreignissen], teilIds: [t])[0].besterTake?.vonMs
    }

    @Test("Höhere Abdeckung gewinnt; gleich oder ohne: der spätere")
    func abdeckung() throws {
        let frueherHoeher = try Self.bester(100, 75)
        #expect(frueherHoeher == 1000)
        let spaeterHoeher = try Self.bester(75, 100)
        #expect(spaeterHoeher == 12_000)
        let gleich = try Self.bester(90, 90)
        #expect(gleich == 12_000)
        let ohne = try Self.bester(nil, nil)
        #expect(ohne == 12_000)
    }

    @Test("Die Abdeckung kommt vom Zuordnen in den Take-Vorschlag")
    func vomZuordnen() {
        let v = ZuordnungVorschlag(teil: 0, teilId: Kennung(), vonMs: 0, bisMs: 5000, abdeckung: 80, gruende: [])
        #expect(v.takeVorschlag.abdeckung == 80)
        #expect(TakeVorschlag(json: v.takeVorschlag.json) == v.takeVorschlag)
    }
}

@Suite("FP2 M5: Zuordnen kennt Pausen und Clip-Grenzen")
struct ClipGrenzenTests {
    /// In einem durch mit Pause: Clip 1 = 0–20 s, Clip 2 = 40–60 s.
    static func mitPause(_ plan: Plan) throws -> DrehAblauf {
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (20, .pause), (40, .fortsetzen), (60, .fertig)])
        return a
    }

    static func ohnePause(_ plan: Plan) throws -> DrehAblauf {
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (60, .fertig)])
        return a
    }

    static func imClip(_ v: ZuordnungVorschlag) -> Bool {
        (v.vonMs >= 0 && v.bisMs <= 20_000) || (v.vonMs >= 40_000 && v.bisMs <= 60_000)
    }

    @Test("Ein bestätigter Take über die Pause endet an der Clip-Grenze (Clip mit dem größten Teil)")
    func takeImClip() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = try Self.mitPause(plan)
        try a.vorschlaegeSetzen([
            TakeVorschlag(teilId: t, vonMs: 10_000, bisMs: 45_000, sicher: true),
            TakeVorschlag(teilId: t, vonMs: 18_000, bisMs: 55_000, sicher: true),
        ])
        try a.zuordnungBestaetigen(zeitMs: 65_000)
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(TakeKurz.liste(takes) == [TakeKurz(t, 10, 20, .gut, 1), TakeKurz(t, 40, 55, .gut, 2)])
        #expect(takes.map { $0.clip } == [1, 2])
        #expect(takes.map { $0.clipStartMs } == [0, 40_000])
    }

    @Test("Stimme über eine Pause wird an der Clip-Grenze geteilt; jeder Vorschlag liegt in seinem Clip")
    func stimmeUeberPause() throws {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        let text = TeilText(teilId: t, nummer: 1, saetze: [Sprechen.vierSaetze.saetze[0], Sprechen.vierSaetze.saetze[1]])
        let woerter = Sprechen.woerter("the sand was far too wet that morning", ab: 1000)
            + Sprechen.woerter("so the metal boiled when it hit the mould", ab: 41_000)
        let mitPause = try Self.mitPause(plan)
        let ohnePause = try Self.ohnePause(plan)
        let mit = Zuordnen.vorschlaege(teile: [text], woerter: woerter, ereignisse: mitPause.ereignisse)
        let teil = mit.vorschlaege.filter { $0.teil == 0 }
        #expect(teil.count == 2)
        #expect(teil.allSatisfy { Self.imClip($0) })
        // Gegenprobe ohne Pause: ein Vorschlag über beide Sätze.
        let ohne = Zuordnen.vorschlaege(teile: [text], woerter: woerter, ereignisse: ohnePause.ereignisse)
        #expect(ohne.vorschlaege.count == 1)
    }

    @Test("Eine Lücke über eine Pause bekommt keinen Teil ohne Text")
    func lueckeUeberPause() throws {
        let plan = KleinerDreh.plan(3)
        let t = plan.alleTeile.map { $0.id }
        let teile = [
            TeilText(teilId: t[0], nummer: 1, saetze: [Sprechen.vierSaetze.saetze[0]]),
            TeilText(teilId: t[1], nummer: 2, saetze: []),
            TeilText(teilId: t[2], nummer: 3, saetze: [Sprechen.vierSaetze.saetze[3]]),
        ]
        let woerter = Sprechen.woerter("the sand was far too wet that morning", ab: 1000)
            + Sprechen.woerter("then the crucible goes back into the furnace", ab: 41_000)
        let mitPause = try Self.mitPause(plan)
        let ohnePause = try Self.ohnePause(plan)
        let mit = Zuordnen.vorschlaege(teile: teile, woerter: woerter, ereignisse: mitPause.ereignisse)
        #expect(!mit.vorschlaege.contains { $0.teil == 1 })
        #expect(mit.vorschlaege.allSatisfy { Self.imClip($0) })
        // Gegenprobe ohne Pause: die Lücke wird der Teil ohne Text.
        let ohne = Zuordnen.vorschlaege(teile: teile, woerter: woerter, ereignisse: ohnePause.ereignisse)
        #expect(ohne.vorschlaege.contains { $0.teil == 1 })
    }
}

@Suite("FP2 G1: Entscheidungen gelten nach echter Zeit")
struct EchteZeitTests {
    /// Dreh 1 (Beginn 0): guter Take, ✕ nach 2 Stunden. Dreh 2 (Nummer 2) beginnt zur angegebenen Zeit.
    static func zwei(dreh2Start: Int) throws -> (TeilErgebnis, DrehAblauf) {
        let plan = KleinerDreh.plan(1)
        let t = plan.alleTeile[0].id
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        try a.zeichenSetzen(.nachdrehen, teilId: t, zeitMs: 7_200_000)
        let dreh2 = Dreh(videoId: plan.videoId, nummer: 2, art: .nachdrehen, teilIds: [t],
                         start: Zeitpunkt(millisekunden: dreh2Start))
        var b = DrehAblauf(dreh: dreh2, plan: plan, geraetId: KleinerDreh.geraet, bisherigeTakes: [t: 1])
        try DrehBeispiele.spielen(&b, [(0, .starten), (10, .weiter)])
        return (TakeAbleitung.teile([a.mitEreignissen, b.mitEreignissen], teilIds: [t])[0], b)
    }

    @Test("✕ in Dreh 1, später gesetzt als der Take aus Dreh 2: ✕ bleibt")
    func kreuzSpaeter() throws {
        let (teil, _) = try Self.zwei(dreh2Start: 1_800_000)
        #expect(teil.takes.map { $0.nummer } == [1, 2])
        #expect(teil.zeichen == .nachdrehen)
        #expect(teil.vonHand)
        #expect(teil.besterTake == nil)
    }

    @Test("Gegenprobe: Take aus Dreh 2 nach dem ✕ macht ✓")
    func takeSpaeter() throws {
        let (teil, b) = try Self.zwei(dreh2Start: 10_800_000)
        #expect(teil.zeichen == .gut)
        #expect(teil.besterTake?.drehId == b.dreh.id)
        #expect(teil.besterTake?.nummer == 2)
    }
}
