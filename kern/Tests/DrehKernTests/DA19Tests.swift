import Foundation
import Testing
@testable import DrehKern

// Auftrag DA19: Bewertung der Takes (Konzept DA 4.11) und ihre Wirkung auf „welcher Take gilt“ (2.5).
// Alles erfunden. Erwartete Werte kommen aus der Regel-Tabelle oder als Vergleich vorher/nachher, nicht aus Kopf-Rechnungen.

enum DA19Bau {
    typealias B = DA05Bau

    static func tipp(_ d: Kennung, _ zeit: Int, _ tipp: GrenzeTipp) -> Ereignis {
        Ereignis.grenze(drehId: d, regieId: B.regie, zeitMs: zeit, inhalt: Grenze(tipp: tipp))
    }

    static func modusFrei(_ d: Kennung) -> Ereignis {
        Ereignis(drehId: d, geraetId: B.regie, zeitMs: 0, art: .textModus, daten: [DatenSchluessel.modus: .text("frei")])
    }

    static func ki(_ d: Kennung, _ zeit: Int, take: Kennung, _ wert: AufnahmeBewertung) -> Ereignis {
        B.bewertet(d, zeit, take: take, empfehlung: wert)
    }

    /// Zwei ganze Takes derselben Szene (0–10 s, 12–22 s), Aufnahme bis 25 s, dazu `danach`.
    static func zweiTakes(_ dId: Kennung, _ szene: Kennung, _ t1: Kennung, _ t2: Kennung,
                          danach: [Ereignis] = []) -> DrehMitEreignissen {
        B.dreh(id: dId, ende: 25_000, takes: [B.ganzerTake(t1, szene, 0, 10_000), B.ganzerTake(t2, szene, 12_000, 22_000)],
               danach: danach)
    }

    static func woerter(_ text: String, ab: Int = 0) -> [Wort] {
        text.split(separator: " ").enumerated().map { i, w in
            Wort(wort: String(w), vonMs: ab + i * 400, bisMs: ab + i * 400 + 300)
        }
    }

    static let satz = "the quick brown fox jumps over the lazy dog"
}

@Suite("DA19: Bewertung der Takes")
struct DA19Tests {
    typealias B = DA05Bau
    typealias C = DA19Bau
    typealias R = TakeBewertungsRegel

    // MARK: Regel der App (4.11), rein

    @Test("4.11: „Weiter“ danach = gut, auch bei wenig erkannt und bei Abbruch (der Tipp geht vor)")
    func weiterGehtVor() {
        let wenig = R.empfehlung(TakeMerkmale(tipp: .weiter, ganz: true, abdeckung: 40))
        let abbruch = R.empfehlung(TakeMerkmale(tipp: .weiter, ganz: false, abdeckung: 40))
        let frei = R.empfehlung(TakeMerkmale(tipp: .weiter))
        #expect(wenig?.wert == .gut)
        #expect(wenig?.grund == .weiter)
        #expect(abbruch?.wert == .gut)
        #expect(frei?.wert == .gut)
    }

    @Test("4.11: „Nochmal“ danach = schlecht, auch bei ganz und 100 %; sperrt")
    func nochmalGehtVor() {
        let e = R.empfehlung(TakeMerkmale(tipp: .nochmal, ganz: true, abdeckung: 100, versprecher: .keine))
        #expect(e?.wert == .schlecht)
        #expect(e?.grund == .nochmal)
        #expect(e?.sperrt == true)
        let frei = R.empfehlung(TakeMerkmale(tipp: .nochmal))
        #expect(frei?.wert == .schlecht)
    }

    @Test("4.11: Eine Pille danach sagt nichts über den Take")
    func pilleOhneWirkung() {
        let mit = R.empfehlung(TakeMerkmale(tipp: .pille, ganz: true, abdeckung: 100))
        let ohne = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: 100))
        #expect(mit == ohne)
        #expect(R.empfehlung(TakeMerkmale(tipp: .pille)) == nil)
    }

    @Test("4.11: ganz, ab 90 % erkannt, ohne Versprecher = gut")
    func ganzSauber() {
        let e = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: R.gutAb, versprecher: .keine))
        let voll = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: 100))
        #expect(e?.wert == .gut)
        #expect(e?.grund == .sauber)
        #expect(voll?.wert == .gut)
        #expect(e?.sperrt == false)
    }

    @Test("4.11: ganz, aber nur 70–90 % erkannt = teils gut")
    func wenigErkannt() {
        let knapp = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: R.gutAb - 1))
        let unten = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: Zuordnen.sicherAb))
        #expect(knapp?.wert == .teilsGut)
        #expect(knapp?.grund == .wenigErkannt)
        #expect(unten?.wert == .teilsGut)
        #expect(knapp?.satz.contains(String(R.gutAb - 1)) == true)
    }

    @Test("4.11: ganz, aber Versprecher (doppeltes Wort, fremde Wörter) = teils gut")
    func versprecherTeilsGut() {
        let doppelt = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: 100, versprecher: TakeVersprecher(doppelt: 1)))
        let fremd = R.empfehlung(TakeMerkmale(ganz: true, abdeckung: 100, versprecher: TakeVersprecher(fremd: 1)))
        #expect(doppelt?.wert == .teilsGut)
        #expect(doppelt?.grund == .doppelt)
        #expect(fremd?.wert == .teilsGut)
        #expect(fremd?.grund == .fremdeWoerter)
    }

    @Test("4.11: bricht ab = schlecht; sperrt nicht (seine ganzen Sätze dienen dem Zusammensetzen, 2.5 Punkt 4)")
    func abbruch() {
        let e = R.empfehlung(TakeMerkmale(ganz: false, abdeckung: 100))
        #expect(e?.wert == .schlecht)
        #expect(e?.grund == .abgebrochen)
        #expect(e?.sperrt == false)
    }

    @Test("4.11: frei oder ohne Erkennung und ohne Tipp = keine Empfehlung")
    func keine() {
        #expect(R.empfehlung(TakeMerkmale()) == nil)
        #expect(R.empfehlung(TakeMerkmale(abdeckung: 100)) == nil)
    }

    @Test("Jeder Grund hat einen eigenen kurzen Satz")
    func saetze() {
        let alle = EmpfehlungGrund.allCases.map { R.satz($0, abdeckung: 80) }
        #expect(Set(alle).count == EmpfehlungGrund.allCases.count)
        #expect(alle.allSatisfy { s in !s.isEmpty && s.count <= 60 })
    }

    // MARK: Versprecher aus den Wörtern

    @Test("Versprecher: sauber gesprochen = keine")
    func versprecherSauber() {
        let v = R.versprecher(saetze: [C.satz], woerter: C.woerter(C.satz))
        #expect(v == .keine)
    }

    @Test("Versprecher: ein Wort doppelt = doppelt")
    func versprecherDoppelt() {
        let v = R.versprecher(saetze: [C.satz], woerter: C.woerter("the quick quick brown fox jumps over the lazy dog"))
        #expect(v.doppelt >= 1)
        #expect(v.fremd == 0)
    }

    @Test("Versprecher: fremde Wörter mittendrin = fremd")
    func versprecherFremd() {
        let v = R.versprecher(saetze: [C.satz], woerter: C.woerter("the quick brown fox banana jumps over the lazy dog"))
        #expect(v.fremd >= 1)
        #expect(v.doppelt == 0)
    }

    @Test("Versprecher: Wörter davor und danach und Zögerlaute zählen nicht")
    func versprecherRand() {
        let woerter = C.woerter("okay so the quick brown um fox jumps over the lazy dog thanks")
        let v = R.versprecher(saetze: [C.satz], woerter: woerter)
        #expect(v == .keine)
    }

    // MARK: Ableitung aus dem Dreh

    @Test("„Nochmal“ nach dem Take: Empfehlung der App „schlecht“, nie von selbst; der Take davor gilt")
    func nochmalImDreh() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let ohne = C.zweiTakes(dId, szene.id, t1, t2)
        let mit = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 22_100, .nochmal)])
        let lage = TakeBewertungen.lagen(mit)[t2]
        #expect(lage?.regel?.grund == .nochmal)
        #expect(lage?.wirksam == .schlecht)
        #expect(lage?.empfehlung?.quelle == .regel)
        #expect(lage?.herkunftText == "Empfehlung der App")
        #expect(lage?.begruendung == R.satz(.nochmal))
        #expect(lage?.vonNutzer == false)
        #expect(lage?.sperrt == true)
        #expect(TakeBewertungen.lagen(mit)[t1]?.regel?.grund == .sauber)
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [ohne]), szene.id) == t2)
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [mit]), szene.id) == t1)
        #expect(TakeAbleitung.bewertungen(mit)[t2] == .schlecht)
        let urteil = TakeAbleitung.takes(mit).first { $0.takeId == t2 }?.urteil
        #expect(urteil == .nochmal)
    }

    @Test("„Weiter“ nach dem Take: Empfehlung „gut“ mit Grund „Weiter“")
    func weiterImDreh() {
        let szene = B.szene(saetze: 1)
        let dId = Kennung()
        let t1 = Kennung()
        let d = B.dreh(id: dId, ende: 25_000, takes: [B.ganzerTake(t1, szene.id, 0, 10_000, abdeckung: 75)],
                       danach: [C.tipp(dId, 10_050, .weiter)])
        let lage = TakeBewertungen.lagen(d)[t1]
        #expect(lage?.regel?.grund == .weiter)
        #expect(lage?.wirksam == .gut)
    }

    @Test("Ein Tipp mitten im Take oder vor ihm gehört nicht zu ihm; je Take zählt der erste Tipp danach")
    func tippZuordnung() {
        let szene = B.szene(saetze: 1)
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let mitten = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 5_000, .nochmal)])
        #expect(TakeBewertungen.lagen(mitten)[t1]?.regel?.grund == .sauber)
        #expect(TakeBewertungen.lagen(mitten)[t2]?.regel?.grund == .sauber)
        // Nach dem Ende von Take 1 (in der Lücke): gehört zu Take 1, nicht zu Take 2.
        let luecke = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 11_000, .nochmal)])
        #expect(TakeBewertungen.lagen(luecke)[t1]?.regel?.grund == .nochmal)
        #expect(TakeBewertungen.lagen(luecke)[t2]?.regel?.grund == .sauber)
        // Zwei Tipps nach Take 1: der erste zählt.
        let zwei = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 10_100, .weiter), C.tipp(dId, 11_000, .nochmal)])
        #expect(TakeBewertungen.lagen(zwei)[t1]?.regel?.grund == .weiter)
    }

    @Test("Frei: „Nochmal“ schneidet nur das letzte Stück heraus und macht den Take nicht schlecht; „Weiter“ macht ihn gut")
    func freiNochmal() {
        let szene = B.szene(saetze: 1)
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let takes = [B.ungeteilterTake(t1, szene.id, 0, 10_000), B.ungeteilterTake(t2, szene.id, 12_000, 22_000)]
        let d = B.dreh(id: dId, ende: 25_000, takes: takes,
                       danach: [C.modusFrei(dId), C.tipp(dId, 10_100, .weiter), C.tipp(dId, 22_100, .nochmal)])
        let lagen = TakeBewertungen.lagen(d)
        #expect(lagen[t1]?.wirksam == .gut)
        #expect(lagen[t2]?.regel == nil)
        #expect(lagen[t2]?.sperrt == false)
        // Ohne `text_modus` im Dreh: Frei kommt aus dem Video.
        let ohneSchalter = B.dreh(id: dId, ende: 25_000, takes: takes, danach: [C.tipp(dId, 22_100, .nochmal)])
        #expect(TakeBewertungen.lagen(ohneSchalter, modus: .frei)[t2]?.regel == nil)
        #expect(TakeBewertungen.lagen(ohneSchalter, modus: .ablesen)[t2]?.regel?.grund == .nochmal)
    }

    @Test("Frei ohne Tipp: keine Empfehlung, keine Bewertung")
    func freiOhneTipp() {
        let szene = B.szene(saetze: 1)
        let t1 = Kennung()
        let d = B.dreh(ende: 12_000, takes: [B.ungeteilterTake(t1, szene.id, 0, 10_000)])
        let lage = TakeBewertungen.lagen(d)[t1]
        #expect(lage?.empfehlung == nil)
        #expect(lage?.wirksam == nil)
        #expect(lage?.herkunftText == nil)
        #expect(TakeAbleitung.bewertungen(d)[t1] == nil)
    }

    @Test("Abbruch: Empfehlung „schlecht“, aber der Take bleibt zum Zusammensetzen (Urteil abgebrochen, nicht Nochmal)")
    func abbruchImDreh() {
        let szene = B.szene(saetze: 2)
        let t1 = Kennung()
        let teil = ErkannterTake(takeId: t1, bereichId: szene.id, vonMs: 0, bisMs: 8_000,
                                 saetze: [TakeSatz(satz: 0, vonMs: 0, bisMs: 6_000, abdeckung: 100)], abdeckung: 50, ganz: false)
        let d = B.dreh(ende: 12_000, takes: [teil])
        let lage = TakeBewertungen.lagen(d)[t1]
        #expect(lage?.wirksam == .schlecht)
        #expect(lage?.regel?.grund == .abgebrochen)
        #expect(lage?.sperrt == false)
        let urteil = TakeAbleitung.takes(d).first { $0.takeId == t1 }?.urteil
        #expect(urteil == .abgebrochen)
    }

    @Test("Versprecher im Dreh: mit Plan und Wörtern ist ein ganzer Take mit doppeltem Wort „teils gut“")
    func versprecherImDreh() {
        let szene = Teil(titel: "Szene", art: .sprechen, text: [C.satz], abschnitte: nil)
        let plan = B.plan([szene])
        let t1 = Kennung()
        let d = B.dreh(ende: 12_000, takes: [B.ganzerTake(t1, szene.id, 0, 10_000)])
        let sauber = TakeBewertungen.lagen(d, woerter: C.woerter(C.satz, ab: 100), plan: plan)[t1]
        let doppelt = TakeBewertungen.lagen(d, woerter: C.woerter("the quick quick brown fox jumps over the lazy dog", ab: 100),
                                            plan: plan)[t1]
        let ohneWoerter = TakeBewertungen.lagen(d)[t1]
        #expect(sauber?.regel?.grund == .sauber)
        #expect(doppelt?.regel?.grund == .doppelt)
        #expect(doppelt?.wirksam == .teilsGut)
        #expect(ohneWoerter?.regel?.grund == .sauber)
    }

    // MARK: Vorrang

    @Test("Vorrang: deine Bewertung „gut“ geht vor „Nochmal“ und hebt die Sperre auf")
    func nutzerVorRegel() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let d = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 22_100, .nochmal),
                                                             B.bewertet(dId, 26_000, take: t2, nutzer: .gut)])
        let lage = TakeBewertungen.lagen(d)[t2]
        #expect(lage?.wirksam == .gut)
        #expect(lage?.vonNutzer == true)
        #expect(lage?.herkunftText == "Deine Bewertung")
        #expect(lage?.empfehlung?.wert == .schlecht)
        #expect(lage?.sperrt == false)
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d]), szene.id) == t2)
    }

    @Test("Vorrang: Empfehlung von Claude geht vor der Regel der App, ohne Begründungs-Satz der Regel")
    func kiVorRegel() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let d = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 22_100, .nochmal), C.ki(dId, 26_000, take: t2, .gut)])
        let lage = TakeBewertungen.lagen(d)[t2]
        #expect(lage?.empfehlung?.quelle == .ki)
        #expect(lage?.wirksam == .gut)
        #expect(lage?.herkunftText == "Empfehlung von Claude")
        #expect(lage?.begruendung == nil)
        #expect(lage?.regel?.grund == .nochmal)
        #expect(lage?.sperrt == false)
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d]), szene.id) == t2)
        // Claude sagt „schlecht“ zu einem sauberen Take: gesperrt.
        let kiSchlecht = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.ki(dId, 26_000, take: t2, .schlecht)])
        #expect(TakeBewertungen.lagen(kiSchlecht)[t2]?.sperrt == true)
        #expect(B.gilt(GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [kiSchlecht]), szene.id) == t1)
    }

    @Test("Vorrang: Eine spätere Empfehlung überschreibt deine Bewertung nie")
    func nutzerBleibt() {
        let szene = B.szene(saetze: 1)
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let d = C.zweiTakes(dId, szene.id, t1, t2, danach: [B.bewertet(dId, 26_000, take: t2, nutzer: .schlecht),
                                                             C.ki(dId, 27_000, take: t2, .gut)])
        let lage = TakeBewertungen.lagen(d)[t2]
        #expect(lage?.wirksam == .schlecht)
        #expect(lage?.nutzer == .schlecht)
        #expect(lage?.empfehlung?.wert == .gut)
        #expect(lage?.sperrt == true)
        // Deine Bewertung „teils gut“ widerspricht einer Empfehlung „schlecht“.
        let teils = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.ki(dId, 26_000, take: t2, .schlecht),
                                                                 B.bewertet(dId, 27_000, take: t2, nutzer: .teilsGut)])
        #expect(TakeBewertungen.lagen(teils)[t2]?.sperrt == false)
        #expect(TakeBewertungen.lagen(teils)[t2]?.wirksam == .teilsGut)
    }

    @Test("Vorrang: von Hand gewählt gilt trotz Empfehlung „schlecht“")
    func handVorEmpfehlung() {
        let szene = B.szene(saetze: 1)
        let plan = B.plan([szene])
        let dId = Kennung()
        let t1 = Kennung()
        let t2 = Kennung()
        let d = C.zweiTakes(dId, szene.id, t1, t2, danach: [C.tipp(dId, 22_100, .nochmal),
                                                             B.bester(dId, 26_000, take: t2, bereich: szene.id)])
        let u = GeltendeTakes.uebersicht(plan: plan, tempo: nil, drehs: [d])
        #expect(B.gilt(u, szene.id) == t2)
        #expect(u.bereich(szene.id)?.grund == .vonHand)
    }
}
