import Foundation
import Testing
@testable import DrehKern

// Auftrag DA05: Gruppen (Konzept DA 2.4), welcher Take gilt (2.5), Stand je Bereich und Soll · Ist · Abweichung (2.10).
// Alles erfunden. Erwartete Zahlen kommen aus den Eingaben, aus dem Kern (PlanGliederung, PlanRechnung) oder als Vergleich,
// nicht aus Kopf-Rechnungen.

enum DA05Bau {
    static let regie = Kennung()

    /// Ein erkannter Take mit Erkennung: alle Sätze mit 100 % (`ganz`).
    static func ganzerTake(_ id: Kennung, _ bereich: Kennung, _ von: Int, _ bis: Int, saetze: Int = 1,
                           abdeckung: Int = 100) -> ErkannterTake {
        let laenge = max(1, (bis - von) / max(1, saetze))
        let liste = (0..<saetze).map { s in
            TakeSatz(satz: s, vonMs: von + s * laenge, bisMs: von + (s + 1) * laenge, abdeckung: abdeckung)
        }
        return ErkannterTake(takeId: id, bereichId: bereich, vonMs: von, bisMs: bis, saetze: liste, abdeckung: abdeckung, ganz: true)
    }

    /// Ein Take ohne Erkennung (Frei, Erkennung aus): ohne Sätze, ohne Abdeckung und „ganz“.
    static func ungeteilterTake(_ id: Kennung, _ bereich: Kennung, _ von: Int, _ bis: Int) -> ErkannterTake {
        ErkannterTake(takeId: id, bereichId: bereich, vonMs: von, bisMs: bis, saetze: [])
    }

    /// Ein dynamischer Dreh mit einer Aufnahme (0 bis `ende`), den erkannten Takes und danach den gegebenen Ereignissen.
    static func dreh(id: Kennung = Kennung(), nummer: Int = 1, startMs: Int = 0, ende: Int, takes: [ErkannterTake],
                     pruefen: [PruefStueck] = [], danach: [Ereignis] = []) -> DrehMitEreignissen {
        let bereich = takes.first?.bereichId ?? Kennung()
        let start = Ereignis.aufnahmeStart(drehId: id, regieId: regie, zeitMs: 0, bereichId: bereich)
        let schluss = Ereignis(drehId: id, geraetId: regie, zeitMs: ende, art: .aufnahmeEnde)
        let erkannt = Ereignis.takesErkannt(drehId: id, regieId: regie, zeitMs: ende,
                                            inhalt: TakesErkannt(clip: 1, takes: takes, pruefen: pruefen))
        let d = Dreh(id: id, videoId: nil, nummer: nummer, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: startMs))
        return DrehMitEreignissen(dreh: d, ereignisse: [start, schluss, erkannt] + danach)
    }

    static func bester(_ d: Kennung, _ zeit: Int, take: Kennung, bereich: Kennung) -> Ereignis {
        Ereignis.besterTake(drehId: d, regieId: regie, zeitMs: zeit, takeId: take, bereichId: bereich)
    }

    static func bewertet(_ d: Kennung, _ zeit: Int, take: Kennung, nutzer: AufnahmeBewertung? = nil,
                         empfehlung: AufnahmeBewertung? = nil) -> Ereignis {
        let e = empfehlung.map { TakeEmpfehlung(wert: $0, quelle: .ki) }
        return Ereignis.takeBewertet(drehId: d, regieId: regie, zeitMs: zeit,
                                     inhalt: TakeBewertet(takeId: take, empfehlung: e, nutzer: nutzer))
    }

    /// Eine Szene zum Sprechen mit `n` Sätzen („s1 w2 w3.“ …), wahlweise mit einem Abschnitt je Satz.
    static func szene(saetze n: Int, abschnitte: Bool = false) -> Teil {
        let text = (1...n).map { i in "s" + String(i) + " " + PlanBau.woerter(5) }
        let liste: [TeilAbschnitt]? = abschnitte ? (0..<n).map { TeilAbschnitt(abSatz: $0) } : nil
        return Teil(titel: "Szene", art: .sprechen, text: text, abschnitte: liste)
    }

    static func plan(_ szenen: [Teil]) -> Plan {
        PlanBau.plan([PlanBau.abschnitt("Kapitel", ziel: 60, szenen)])
    }

    static func takeIds(_ g: TakeGruppe) -> [Kennung?] {
        g.takes.map { t in t.takeId }
    }

    static func gilt(_ u: BereichsUebersicht, _ id: Kennung) -> Kennung? {
        u.bereich(id)?.stuecke.first?.take.takeId
    }
}

@Suite("DA05: welcher Take gilt, Gruppen, Stand, Soll und Ist")
struct DA05Tests {
    typealias B = DA05Bau

    // MARK: 2.10 Soll · Ist · Abweichung

    @Test("3 + 4 Min. geplant, 4 + 3 Min. gedreht: Kapitel 1 „+1:00“, Kapitel 2 „−1:00“, Video „± 0“")
    func dreiPlusVier() {
        let s1 = PlanBau.handlung("Eins", sekunden: 180)
        let s2 = PlanBau.handlung("Zwei", sekunden: 240)
        let plan = PlanBau.plan([PlanBau.abschnitt("K1", ziel: 180, [s1]), PlanBau.abschnitt("K2", farbe: 2, ziel: 240, [s2])])
        let d = B.dreh(ende: 430_000, takes: [
            B.ungeteilterTake(Kennung(), s1.id, 0, 240_000),
            B.ungeteilterTake(Kennung(), s2.id, 250_000, 430_000),
        ])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        let g = PlanGliederung.bauen(plan: plan, tempo: nil)
        let k1 = u.knoten(plan.abschnitte[0].id)
        let k2 = u.knoten(plan.abschnitte[1].id)
        #expect(k1?.sollMs == g.kapitel[0].kapitel.dauerMs)
        #expect(k2?.sollMs == g.kapitel[1].kapitel.dauerMs)
        #expect(k1?.istMs == 240_000)
        #expect(k2?.istMs == 180_000)
        #expect(k1?.abweichungText == "+1:00")
        #expect(k2?.abweichungText == "\u{2212}1:00")
        #expect(u.abweichungText == "± 0")
        #expect(u.sollMs == g.gesamtMs)
        #expect(u.kopfText == "7:00 gedreht · Ziel 7:00 · wird 7:00")
        // Ein Bereich ohne Text ist mit einem Take fertig.
        #expect(u.bereich(s1.id)?.stand == .fertig)
        #expect(u.stand == .fertig)
    }

    @Test("Ungedrehtes zählt mit dem Soll; Ist = Gedrehtes plus Soll des Rests")
    func ungedrehtZaehltMitSoll() {
        let s1 = PlanBau.handlung("Eins", sekunden: 180)
        let s2 = PlanBau.handlung("Zwei", sekunden: 240)
        let plan = PlanBau.plan([PlanBau.abschnitt("K1", ziel: 180, [s1]), PlanBau.abschnitt("K2", farbe: 2, ziel: 240, [s2])])
        let d = B.dreh(ende: 250_000, takes: [B.ungeteilterTake(Kennung(), s1.id, 0, 250_000)])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        let soll2 = u.knoten(plan.abschnitte[1].id)?.sollMs ?? -1
        #expect(u.knoten(plan.abschnitte[1].id)?.istMs == soll2)
        #expect(u.knoten(plan.abschnitte[1].id)?.abweichungText == "± 0")
        #expect(u.knoten(plan.abschnitte[1].id)?.stand == .offen)
        #expect(u.gedrehtMs == 250_000)
        let erwartet = 250_000 + soll2
        #expect(u.istMs == erwartet)
        #expect(u.stand == .inArbeit)
    }

    @Test("Abweichung als Text: Vorzeichen, echtes Minus, „± 0“ unter einer halben Sekunde")
    func abweichungText() {
        #expect(DauerText.abweichung(ms: 60_000) == "+1:00")
        #expect(DauerText.abweichung(ms: -60_000) == "\u{2212}1:00")
        #expect(DauerText.abweichung(ms: 0) == "± 0")
        #expect(DauerText.abweichung(ms: -499) == "± 0")
        #expect(DauerText.abweichung(ms: 20_000) == "+0:20")
    }

    // MARK: 2.4 Gruppen

    /// a b c in einem Zug, dann zweimal a (das Beispiel aus 2.4).
    static func beispiel24() -> (plan: Plan, szene: Teil, ids: [Kennung], takes: [Kennung], dreh: Kennung, ereignisse: [ErkannterTake]) {
        let szene = B.szene(saetze: 3, abschnitte: true)
        let plan = B.plan([szene])
        let ids = PlanGliederung.gueltigeAbschnitte(von: szene).map { $0.id }
        let t = (0..<5).map { _ in Kennung() }
        let takes = [
            B.ganzerTake(t[0], ids[0], 0, 10_000),
            B.ganzerTake(t[1], ids[1], 10_000, 20_000),
            B.ganzerTake(t[2], ids[2], 20_000, 30_000),
            B.ganzerTake(t[3], ids[0], 35_000, 45_000),
            B.ganzerTake(t[4], ids[0], 50_000, 60_000),
        ]
        return (plan, szene, ids, t, Kennung(), takes)
    }

    @Test("2.4: a b c in einem Zug, dann zweimal a → Szene: T1 (ganz), T2 nur a, T3 nur a")
    func gruppenBeispiel() {
        let b = Self.beispiel24()
        let d = B.dreh(id: b.dreh, ende: 65_000, takes: b.ereignisse)
        let g = GeltendeTakes.gruppen(plan: b.plan, drehs: [d], bereichId: b.szene.id)
        #expect(g.count == 3)
        #expect(g.map { $0.nummer } == [1, 2, 3])
        #expect(B.takeIds(g[0]) == [b.takes[0], b.takes[1], b.takes[2]])
        #expect(g[0].vollstaendig)
        #expect(g[0].bereiche == b.ids)
        #expect(B.takeIds(g[1]) == [b.takes[3]])
        #expect(g[1].bereiche == [b.ids[0]])
        #expect(!g[1].vollstaendig)
        #expect(B.takeIds(g[2]) == [b.takes[4]])
        // Das Kapitel sieht dieselben Gruppen; ein kleinster Bereich hat je Take eine.
        let kapitel = GeltendeTakes.gruppen(plan: b.plan, drehs: [d], bereichId: b.plan.abschnitte[0].id)
        #expect(kapitel.map { B.takeIds($0) } == g.map { B.takeIds($0) })
        #expect(GeltendeTakes.gruppen(plan: b.plan, drehs: [d], bereichId: b.ids[0]).count == 3)
    }

    @Test("2.4: eine andere Aufnahme (anderer Dreh) beginnt eine neue Gruppe, auch wenn es vorwärts weitergeht")
    func gruppeEndetMitAufnahme() {
        let b = Self.beispiel24()
        let d1 = B.dreh(ende: 12_000, takes: [B.ganzerTake(b.takes[0], b.ids[0], 0, 10_000)])
        let d2 = B.dreh(nummer: 2, startMs: 100_000, ende: 25_000, takes: [
            B.ganzerTake(b.takes[1], b.ids[1], 0, 10_000), B.ganzerTake(b.takes[2], b.ids[2], 10_000, 20_000),
        ])
        let g = GeltendeTakes.gruppen(plan: b.plan, drehs: [d2, d1], bereichId: b.szene.id)
        let gefunden: [[Kennung?]] = g.map { B.takeIds($0) }
        let erwartet: [[Kennung?]] = [[b.takes[0]], [b.takes[1], b.takes[2]]]
        #expect(gefunden == erwartet)
    }

    @Test("2.4: Wer bei der Szene „Take 1“ wählt, wählt für a, b und c jeweils deren Take 1")
    func gruppenWahl() {
        let b = Self.beispiel24()
        let ohne = B.dreh(id: b.dreh, ende: 65_000, takes: b.ereignisse)
        let u0 = GeltendeTakes.uebersicht(plan: b.plan, tempo: nil, drehs: [ohne])
        #expect(B.gilt(u0, b.ids[0]) == b.takes[4])
        #expect(u0.bereich(b.ids[0])?.grund == .ganz)

        let wahl = B.bester(b.dreh, 70_000, take: b.takes[1], bereich: b.szene.id)
        let mit = B.dreh(id: b.dreh, ende: 65_000, takes: b.ereignisse, danach: [wahl])
        let u = GeltendeTakes.uebersicht(plan: b.plan, tempo: nil, drehs: [mit])
        #expect(B.gilt(u, b.ids[0]) == b.takes[0])
        #expect(B.gilt(u, b.ids[1]) == b.takes[1])
        #expect(B.gilt(u, b.ids[2]) == b.takes[2])
        #expect(u.bereich(b.ids[0])?.grund == .vonHand)
        #expect(u.knoten(b.szene.id)?.stand == .fertig)
    }

    @Test("2.4: Ein ungeteilter Take der Szene gilt für alle Abschnitte und zählt im Ist der Szene nur einmal")
    func ungeteilterTake() {
        let szene = B.szene(saetze: 2, abschnitte: true)
        let plan = B.plan([szene])
        let ids = PlanGliederung.gueltigeAbschnitte(von: szene).map { $0.id }
        let u1 = Kennung()
        let d = B.dreh(ende: 25_000, takes: [B.ungeteilterTake(u1, szene.id, 0, 20_000)])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        #expect(B.gilt(u, ids[0]) == u1)
        #expect(B.gilt(u, ids[1]) == u1)
        #expect(u.bereich(ids[0])?.grund == .ungeteilt)
        #expect(u.bereich(ids[1])?.stand == .fertig)
        #expect(u.knoten(szene.id)?.gedrehtMs == 20_000)
        #expect(u.knoten(szene.id)?.istMs == 20_000)

        // Ein Abschnitt wird später einzeln nachgedreht: Bis zur Antwort auf „Grenze fehlt“ gilt der ungeteilte Take weiter.
        let neu = Kennung()
        let d2 = B.dreh(nummer: 2, startMs: 100_000, ende: 12_000, takes: [B.ganzerTake(neu, ids[0], 0, 10_000)])
        let danach = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d, d2])
        #expect(B.gilt(danach, ids[0]) == u1)
        #expect(danach.bereich(ids[0])?.takes.count == 1)
        // Von Hand gewählt geht er vor.
        let wahl = B.bester(d2.dreh.id, 20_000, take: neu, bereich: ids[0])
        let d3 = B.dreh(id: d2.dreh.id, nummer: 2, startMs: 100_000, ende: 12_000, takes: [B.ganzerTake(neu, ids[0], 0, 10_000)],
                        danach: [wahl])
        let gewaehlt = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d, d3])
        #expect(B.gilt(gewaehlt, ids[0]) == neu)
        #expect(B.gilt(gewaehlt, ids[1]) == u1)
    }

    // MARK: 2.5 Welcher Take gilt

    @Test("2.5 Punkt 1: Von Hand gewählt gilt, auch gegen einen neueren ganzen Take und auch, wenn er „schlecht“ ist")
    func handGewinnt() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let takes = [B.ganzerTake(t1, szene.id, 0, 10_000), B.ganzerTake(t2, szene.id, 12_000, 22_000)]
        let d = B.dreh(id: dId, ende: 25_000, takes: takes, danach: [
            B.bewertet(dId, 26_000, take: t1, nutzer: .schlecht),
            B.bester(dId, 27_000, take: t1, bereich: szene.id),
        ])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        #expect(B.gilt(u, szene.id) == t1)
        #expect(u.bereich(szene.id)?.grund == .vonHand)
        #expect(u.bereich(szene.id)?.stand == .fertig)
    }

    @Test("2.5 Punkt 2: „schlecht“ vom Nutzer oder als Empfehlung ohne Widerspruch wird nie von selbst gewählt")
    func schlechtNieVonSelbst() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let takes = [B.ganzerTake(t1, szene.id, 0, 10_000), B.ganzerTake(t2, szene.id, 12_000, 22_000)]
        func gilt(_ danach: [Ereignis]) -> Kennung? {
            let d = B.dreh(id: dId, ende: 25_000, takes: takes, danach: danach)
            return B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d]), szene.id)
        }
        let nutzerSchlecht = B.bewertet(dId, 26_000, take: t2, nutzer: .schlecht)
        let empfehlungSchlecht = B.bewertet(dId, 26_000, take: t2, empfehlung: .schlecht)
        let ohne = gilt([])
        let mitNutzer = gilt([nutzerSchlecht])
        let mitEmpfehlung = gilt([empfehlungSchlecht])
        #expect(ohne == t2)
        #expect(mitNutzer == t1)
        #expect(mitEmpfehlung == t1)
        // Widerspruch: Der Nutzer sagt „gut“, das geht vor.
        let widerspruch = gilt([empfehlungSchlecht, B.bewertet(dId, 27_000, take: t2, nutzer: .gut)])
        #expect(widerspruch == t2)
        // Eine spätere Empfehlung hebt die Bewertung des Nutzers nicht auf.
        let spaeter = gilt([nutzerSchlecht, B.bewertet(dId, 27_000, take: t2, empfehlung: .gut)])
        #expect(spaeter == t1)
        // Verworfen: nicht gewählt und nicht mehr unter den Takes.
        let weg = Ereignis.takeVerworfen(drehId: dId, regieId: B.regie, zeitMs: 26_000, takeId: t2, verworfen: true)
        let d = B.dreh(id: dId, ende: 25_000, takes: takes, danach: [weg])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        #expect(B.gilt(u, szene.id) == t1)
        #expect(u.bereich(szene.id)?.takes.count == 1)
    }

    @Test("2.5 Punkt 2: Die Bewertung wirkt auch auf den Stand der Szene (TakeAbleitung)")
    func bewertungInTakeAbleitung() {
        let szene = B.szene(saetze: 1)
        let dId = Kennung()
        let t1 = Kennung()
        let d = B.dreh(id: dId, ende: 12_000, takes: [B.ganzerTake(t1, szene.id, 0, 10_000)],
                       danach: [B.bewertet(dId, 13_000, take: t1, nutzer: .schlecht)])
        let vorher = B.dreh(id: dId, ende: 12_000, takes: [B.ganzerTake(t1, szene.id, 0, 10_000)])
        #expect(TakeAbleitung.teileMitBrauchbaremTake([vorher]).contains(szene.id))
        #expect(!TakeAbleitung.teileMitBrauchbaremTake([d]).contains(szene.id))
        #expect(TakeAbleitung.bewertungen(d)[t1] == .schlecht)
    }

    @Test("2.5 Punkt 3: der letzte ganze Take; im selben Dreh gewinnt die höhere Abdeckung, in einem neuen Dreh der neue")
    func letzterGanzer() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let t1 = Kennung()
        let t2 = Kennung()
        let selber = B.dreh(ende: 25_000, takes: [
            B.ganzerTake(t1, szene.id, 0, 10_000, abdeckung: 95), B.ganzerTake(t2, szene.id, 12_000, 22_000, abdeckung: 80),
        ])
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [selber]), szene.id) == t1)
        let d1 = B.dreh(ende: 12_000, takes: [B.ganzerTake(t1, szene.id, 0, 10_000, abdeckung: 95)])
        let d2 = B.dreh(nummer: 2, startMs: 100_000, ende: 12_000, takes: [B.ganzerTake(t2, szene.id, 0, 10_000, abdeckung: 80)])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d1, d2])
        #expect(B.gilt(u, szene.id) == t2)
        #expect(u.bereich(szene.id)?.grund == .ganz)
        // Ein nicht ganzer Take danach ändert nichts.
        let t3 = Kennung()
        let teil = ErkannterTake(takeId: t3, bereichId: szene.id, vonMs: 30_000, bisMs: 35_000,
                                 saetze: [TakeSatz(satz: 0, vonMs: 30_000, bisMs: 33_000, abdeckung: 40)], abdeckung: 40, ganz: false)
        let d3 = B.dreh(nummer: 3, startMs: 200_000, ende: 40_000, takes: [teil])
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d1, d2, d3]), szene.id) == t2)
    }

    @Test("2.5 Punkt 3: Bei Frei (ohne „ganz“) gilt der letzte Take")
    func freiLetzter() {
        let szene = B.szene(saetze: 2)
        let plan = B.plan([szene])
        let t1 = Kennung()
        let t2 = Kennung()
        let d = B.dreh(ende: 25_000, takes: [B.ungeteilterTake(t1, szene.id, 0, 10_000), B.ungeteilterTake(t2, szene.id, 12_000, 22_000)])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        #expect(B.gilt(u, szene.id) == t2)
        #expect(u.bereich(szene.id)?.fehlendeSaetze == [])
        #expect(u.bereich(szene.id)?.stand == .fertig)
    }

    /// Take 1 hat Satz 1 gut (Satz 2 nur schwach), Take 2 hat Satz 2 und 3 gut (Satz 1 nur schwach). Keiner ist ganz.
    static func zweiHalbe(_ bereich: Kennung) -> (t1: ErkannterTake, t2: ErkannterTake) {
        let t1 = ErkannterTake(takeId: Kennung(), bereichId: bereich, vonMs: 500, bisMs: 4_500, saetze: [
            TakeSatz(satz: 0, vonMs: 1_000, bisMs: 3_000, abdeckung: 90),
            TakeSatz(satz: 1, vonMs: 3_200, bisMs: 4_000, abdeckung: 30),
        ], abdeckung: 40, ganz: false)
        let t2 = ErkannterTake(takeId: Kennung(), bereichId: bereich, vonMs: 4_800, bisMs: 9_500, saetze: [
            TakeSatz(satz: 0, vonMs: 5_000, bisMs: 5_500, abdeckung: 20),
            TakeSatz(satz: 1, vonMs: 6_000, bisMs: 8_000, abdeckung: 90),
            TakeSatz(satz: 2, vonMs: 8_100, bisMs: 9_000, abdeckung: 85),
        ], abdeckung: 65, ganz: false)
        return (t1, t2)
    }

    @Test("2.5 Punkt 4: zusammengesetzt – Satz 1 aus Take 1, Satz 2 und 3 aus Take 2 als ein Stück")
    func zusammengesetzt() {
        let szene = B.szene(saetze: 3)
        let plan = B.plan([szene])
        let h = Self.zweiHalbe(szene.id)
        let d = B.dreh(ende: 10_000, takes: [h.t1, h.t2])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        let b = u.bereich(szene.id)
        let stuecke = b?.stuecke ?? []
        #expect(b?.grund == .zusammengesetzt)
        #expect(stuecke.count == 2)
        guard stuecke.count == 2 else { return }
        #expect(stuecke[0].take.takeId == h.t1.takeId)
        #expect(stuecke[0].saetze == [0])
        #expect(stuecke[1].take.takeId == h.t2.takeId)
        #expect(stuecke[1].saetze == [1, 2])
        // Stück 1 beginnt am Take (Satz 1 ist sein erster) und endet in der Pause vor Satz 2 von Take 1.
        #expect(stuecke[0].vonMs == h.t1.vonMs)
        #expect(stuecke[0].bisMs > h.t1.saetze[0].bisMs)
        #expect(stuecke[0].bisMs < h.t1.saetze[1].vonMs)
        // Stück 2 beginnt in der Pause nach dem schwachen Satz 1 von Take 2 und endet am Take.
        #expect(stuecke[1].vonMs > h.t2.saetze[0].bisMs)
        #expect(stuecke[1].vonMs < h.t2.saetze[1].vonMs)
        #expect(stuecke[1].bisMs == h.t2.bisMs)
        #expect(b?.fehlendeSaetze == [])
        #expect(b?.stand == .fertig)
        let summe = stuecke.reduce(0) { $0 + $1.dauerMs }
        #expect(b?.istMs == summe)
        #expect(b?.gedrehtMs == summe)
    }

    @Test("2.5 Punkt 4: Eine Empfehlung „schlecht“ nimmt den Take auch aus dem Zusammensetzen")
    func zusammensetzenOhneSchlechte() {
        let szene = B.szene(saetze: 3)
        let plan = B.plan([szene])
        let h = Self.zweiHalbe(szene.id)
        let dId = Kennung()
        let d = B.dreh(id: dId, ende: 10_000, takes: [h.t1, h.t2], danach: [B.bewertet(dId, 11_000, take: h.t2.takeId, empfehlung: .schlecht)])
        let b = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d]).bereich(szene.id)
        #expect(b?.grund == .zusammengesetzt)
        #expect(b?.stuecke.map { $0.take.takeId } == [h.t1.takeId])
        #expect(b?.fehlendeSaetze == [1, 2])
        #expect(b?.fehltText == "Sätze 2, 3 fehlen")
        #expect(b?.stand == .inArbeit)
    }

    @Test("2.5: Fehlt ein Satz, heißt es „Satz 2 fehlt“, der Bereich ist in Arbeit, das Ist zählt den Satz mit seinem Soll")
    func satzFehlt() {
        let szene = B.szene(saetze: 2)
        let plan = B.plan([szene])
        let t = ErkannterTake(takeId: Kennung(), bereichId: szene.id, vonMs: 0, bisMs: 4_000,
                              saetze: [TakeSatz(satz: 0, vonMs: 500, bisMs: 3_500, abdeckung: 95)], abdeckung: 50, ganz: false)
        let d = B.dreh(ende: 5_000, takes: [t])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        let b = u.bereich(szene.id)
        #expect(b?.fehlendeSaetze == [1])
        #expect(b?.fehltText == "Satz 2 fehlt")
        #expect(b?.stand == .inArbeit)
        let satzSoll = PlanRechnung.dauerMs(woerter: PlanRechnung.woerter(in: szene.text[1]), tempo: nil)
        let stueck = b?.stuecke.first?.dauerMs ?? -1
        let erwartet = stueck + satzSoll
        #expect(b?.istMs == erwartet)
        #expect(u.knoten(plan.abschnitte[0].id)?.stand == .inArbeit)
    }

    @Test("2.5 Punkt 5: Sind alle Takes „schlecht“, nimmt der Rohschnitt den letzten, markiert; der Bereich ist in Arbeit")
    func alleSchlecht() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let d = B.dreh(id: dId, ende: 25_000, takes: [B.ganzerTake(t1, szene.id, 0, 10_000), B.ganzerTake(t2, szene.id, 12_000, 22_000)],
                       danach: [B.bewertet(dId, 26_000, take: t1, nutzer: .schlecht), B.bewertet(dId, 26_000, take: t2, empfehlung: .schlecht)])
        let b = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d]).bereich(szene.id)
        #expect(b?.grund == .notnahme)
        #expect(b?.markiert == true)
        #expect(b?.stuecke.first?.take.takeId == t2)
        #expect(b?.stand == .inArbeit)
    }

    // MARK: Stand

    @Test("Stand: offen ohne Take, in Arbeit mit wartendem Prüf-Stück, fertig; groß fasst zusammen, B-Roll zählt nicht")
    func staende() {
        let s1 = B.szene(saetze: 1)
        let s2 = B.szene(saetze: 1)
        let broll = Teil(titel: "Bild", art: .bRoll, festeDauerMs: 5_000)
        let plan = B.plan([s1, s2, broll])
        let t1 = B.ganzerTake(Kennung(), s1.id, 0, 10_000)
        let nur1 = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [B.dreh(ende: 12_000, takes: [t1])])
        #expect(nur1.bereich(s1.id)?.stand == .fertig)
        #expect(nur1.bereich(s2.id)?.stand == .offen)
        #expect(nur1.bereich(s2.id)?.grund == .keiner)
        #expect(nur1.knoten(plan.abschnitte[0].id)?.stand == .inArbeit)

        let t2 = B.ganzerTake(Kennung(), s2.id, 12_000, 20_000)
        let beide = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [B.dreh(ende: 22_000, takes: [t1, t2])])
        #expect(beide.bereich(broll.id)?.stand == .offen)
        #expect(beide.knoten(plan.abschnitte[0].id)?.stand == .fertig)
        #expect(beide.stand == .fertig)

        let pruef = PruefStueck(vonMs: 23_000, bisMs: 26_000, grund: .zweiStellen, vorschlag: [s1.id, s2.id])
        let wartet = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [B.dreh(ende: 28_000, takes: [t1, t2], pruefen: [pruef])])
        #expect(wartet.bereich(s1.id)?.pruefungWartet == true)
        #expect(wartet.bereich(s1.id)?.stand == .inArbeit)
        #expect(wartet.stand == .inArbeit)
        // „Sonst gesagt“ wartet nicht auf einen Bereich.
        let sonst = PruefStueck(vonMs: 23_000, bisMs: 26_000, grund: .nichtImText, vorschlag: [s1.id])
        let frei = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [B.dreh(ende: 28_000, takes: [t1, t2], pruefen: [sonst])])
        #expect(frei.bereich(s1.id)?.stand == .fertig)
    }
}
