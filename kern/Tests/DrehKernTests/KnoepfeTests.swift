import Foundation
import Testing
@testable import DrehKern

/// Auftrag DA18: Knöpfe als sichere Grenzen, Takes ohne Erkennung, ungeteilte Takes, Frei mit „Nochmal“ (Konzept DA 2.4, 3.7, 3.8).
@Suite("Knöpfe und Frei (DA18)")
struct KnoepfeTests {
    /// Ein kleiner Plan: Kapitel A (Szene mit zwei Abschnitten, Handlung), Kapitel B (Sprechen nur mit Stichworten, Sprechen).
    struct KleinerPlan {
        let abschnitte = [TeilAbschnitt(abSatz: 0), TeilAbschnitt(titel: "Zwei", abSatz: 1)]
        let rakete: Teil
        let giessen = Teil(titel: "Gießen", art: .handlung, text: [], festeDauerMs: 4000)
        let frei = Teil(titel: "Frei", art: .sprechen, text: [], stichworte: ["Korken", "Druck"])
        let schluss = Teil(titel: "Schluss", art: .sprechen, text: ["Danke fürs Zuschauen."])
        let kapitelA: Abschnitt
        let kapitelB: Abschnitt
        let plan: Plan

        init() {
            rakete = Teil(titel: "Rakete", art: .sprechen, text: ["Satz eins.", "Satz zwei.", "Satz drei."], abschnitte: abschnitte)
            kapitelA = Abschnitt(titel: "A", farbe: 1, zielDauerMs: 10_000, teile: [rakete, giessen])
            kapitelB = Abschnitt(titel: "B", farbe: 2, zielDauerMs: 10_000, teile: [frei, schluss])
            plan = Plan(videoId: Kennung(), abschnitte: [kapitelA, kapitelB])
        }
    }

    static let dreh = Kennung()
    static let regie = Kennung()

    static func start(_ zeit: Int, bereich: Kennung, erkennung: Bool?, abHier: Bool? = nil) -> Ereignis {
        Ereignis.aufnahmeStart(drehId: dreh, regieId: regie, zeitMs: zeit, bereichId: bereich, erkennung: erkennung, abHier: abHier)
    }

    static func tipp(_ zeit: Int, _ grenze: Grenze) -> Ereignis {
        Ereignis.grenze(drehId: dreh, regieId: regie, zeitMs: zeit, inhalt: grenze)
    }

    static func ende(_ zeit: Int) -> Ereignis {
        Ereignis(drehId: dreh, geraetId: regie, zeitMs: zeit, art: .aufnahmeEnde)
    }

    static func ids(_ t: [TeilText]) -> [Kennung] { t.map { $0.teilId } }

    // MARK: - Proben (beispiele/stimme/da18_*)

    static func da18() throws -> [Probe] {
        try Sprechen.alleProben().filter { $0.name.hasPrefix("da18_") }
    }

    /// Alle Takes einer Probe über alle Aufnahmen: Teil-Nummer (Position in der Auswahl), Anfang, Ende.
    static func takes(_ p: Probe) -> [(teil: Int, vonMs: Int, bisMs: Int)] {
        let teile = p.teilTexte
        var ergebnis: [(teil: Int, vonMs: Int, bisMs: Int)] = []
        var clip = 1
        while let e = Erkennung.eingang(bereiche: teile, woerter: p.woerter, ereignisse: p.ereignisse, clip: clip, sprache: p.sprache) {
            for t in Erkennung.erkennen(e).takes {
                let teil = teile.firstIndex { $0.teilId == t.bereichId } ?? -1
                ergebnis.append((teil, t.vonMs, t.bisMs))
            }
            clip += 1
        }
        return ergebnis.sorted { $0.vonMs < $1.vonMs }
    }

    @Test func jedeProbeTrifftIhreWahrheit() throws {
        let proben = try Self.da18()
        #expect(proben.count >= 10)
        var auslassungen = 0
        for p in proben {
            let m = Messung.messen(p)
            #expect(m.erkennung, "\(p.name)")
            #expect(m.trifft, "\(p.name): \(m.abweichungen.joined(separator: "; "))")
            auslassungen += m.auslassSoll
        }
        let frei = proben.filter { $0.wahrheit?.auslassungen != nil }
        #expect(frei.count >= 3)
        #expect(auslassungen >= 4)
    }

    /// Derselbe Dreh mit Erkennung an und aus: dieselben Takes (Teil gleich, Grenzen höchstens 0,5 s auseinander).
    @Test func mitUndOhneErkennungDieselbenTakes() throws {
        let proben = try Self.da18()
        let an = proben.filter { $0.name.hasSuffix("_an") }
        #expect(an.count >= 3)
        for p in an {
            let name = String(p.name.dropLast(3)) + "_aus"
            let aus = try #require(proben.first { $0.name == name }, "\(name) fehlt")
            #expect(p.woerter == aus.woerter, "\(p.name): Wörter verschieden")
            let mit = Self.takes(p)
            let ohne = Self.takes(aus)
            #expect(mit.count == ohne.count, "\(p.name): \(mit.count) gegen \(ohne.count) Takes")
            #expect(!mit.isEmpty)
            for (x, y) in zip(mit, ohne) {
                let anfang = abs(x.vonMs - y.vonMs)
                let ende = abs(x.bisMs - y.bisMs)
                #expect(x.teil == y.teil, "\(p.name): Teil \(x.teil) gegen \(y.teil)")
                #expect(anfang <= 500, "\(p.name): Anfang \(x.vonMs) gegen \(y.vonMs)")
                #expect(ende <= 500, "\(p.name): Ende \(x.bisMs) gegen \(y.bisMs)")
            }
        }
    }

    // MARK: - Ebene ohne Erkennung

    @Test func ebeneNachDerGewaehltenPille() {
        let k = KleinerPlan()
        let szenen = Erkennung.bereiche(plan: k.plan, auswahl: nil, abHier: false, schalter: nil, art: .ohneErkennung)
        #expect(Self.ids(szenen) == [k.rakete.id, k.giessen.id, k.frei.id, k.schluss.id])
        #expect(szenen[0].saetze == k.rakete.text)
        #expect(szenen[0].hatText)
        #expect(!szenen[1].hatText)
        #expect(szenen[2].hatText)
        let nummern = szenen.map { $0.nummer }
        #expect(nummern == [1, 2, 3, 4])

        let kapitel = Erkennung.bereiche(plan: k.plan, auswahl: k.kapitelA.id, abHier: false, schalter: nil, art: .frei)
        #expect(Self.ids(kapitel) == [k.kapitelA.id])
        #expect(kapitel[0].hatText)
        let kapitelAbHier = Erkennung.bereiche(plan: k.plan, auswahl: k.kapitelA.id, abHier: true, schalter: nil, art: .frei)
        #expect(Self.ids(kapitelAbHier) == [k.kapitelA.id, k.kapitelB.id])

        let szeneAbHier = Erkennung.bereiche(plan: k.plan, auswahl: k.frei.id, abHier: true, schalter: nil, art: .ohneErkennung)
        #expect(Self.ids(szeneAbHier) == [k.frei.id, k.schluss.id])
        let eineSzene = Erkennung.bereiche(plan: k.plan, auswahl: k.rakete.id, abHier: false, schalter: nil, art: .ohneErkennung)
        #expect(Self.ids(eineSzene) == [k.rakete.id])

        let abschnittAbHier = Erkennung.bereiche(plan: k.plan, auswahl: k.abschnitte[1].id, abHier: true, schalter: nil,
                                                 art: .ohneErkennung)
        #expect(Self.ids(abschnittAbHier) == [k.abschnitte[1].id, k.giessen.id, k.frei.id, k.schluss.id])
        #expect(abschnittAbHier[0].saetze == PlanGliederung.saetze(von: k.rakete, abschnitt: 1))

        // Mit Erkennung bleibt es bei den kleinsten Bereichen.
        let mit = Erkennung.bereiche(plan: k.plan, auswahl: k.kapitelA.id, abHier: false, schalter: .ablesen, art: .ablesen)
        let mitAlt = Erkennung.bereiche(plan: k.plan, auswahl: k.kapitelA.id, schalter: .ablesen)
        #expect(mit == mitAlt)
        #expect(Self.ids(mit) == [k.abschnitte[0].id, k.abschnitte[1].id, k.giessen.id])

        let unbekannt = Erkennung.bereiche(plan: k.plan, auswahl: Kennung(), abHier: false, schalter: nil, art: .frei)
        #expect(unbekannt.isEmpty)
    }

    @Test func weiterAmEndeIstFertig() {
        let k = KleinerPlan()
        let liste = Erkennung.bereiche(plan: k.plan, auswahl: k.kapitelA.id, abHier: true, schalter: nil, art: .ohneErkennung)
        #expect(Erkennung.zielNachWeiter(bereiche: liste, zeiger: k.kapitelA.id) == k.kapitelB.id)
        #expect(Erkennung.zielNachWeiter(bereiche: liste, zeiger: k.kapitelB.id) == nil)
        #expect(Erkennung.zielNachWeiter(bereiche: liste, zeiger: nil) == nil)
        #expect(Erkennung.zielNachWeiter(bereiche: liste, zeiger: Kennung()) == nil)
    }

    // MARK: - Ungeteilte Takes

    @Test func kapitelOhneErkennungGibtUngeteilteTakes() throws {
        let k = KleinerPlan()
        let erste = Sprechen.woerter("satz eins satz zwei satz drei", ab: 1000)
        let zweite = Sprechen.woerter("korken und druck danke fürs zuschauen", ab: 6000)
        let weiterZeit = 4000
        let ereignisse = [
            Self.start(500, bereich: k.kapitelA.id, erkennung: false, abHier: true),
            Self.tipp(weiterZeit, Grenze(tipp: .weiter, bereichId: k.kapitelA.id, zielBereichId: k.kapitelB.id)),
            Self.ende(10_000),
        ]
        let e = try #require(Erkennung.eingang(plan: k.plan, woerter: erste + zweite, ereignisse: ereignisse))
        #expect(e.art == .ohneErkennung)
        #expect(Self.ids(e.bereiche) == [k.kapitelA.id, k.kapitelB.id])
        let takes = Erkennung.erkennen(e).takes
        #expect(takes.count == 2)
        let a = try #require(takes.first)
        let b = try #require(takes.last)
        #expect(a.bereichId == k.kapitelA.id)
        #expect(b.bereichId == k.kapitelB.id)
        #expect(a.herkunft == .knopf)
        #expect(a.saetze.isEmpty)
        let aVon = try #require(erste.first).vonMs - Erkennung.randMs
        let aBis = try #require(erste.last).bisMs + Erkennung.randMs
        #expect(a.vonMs == aVon)
        #expect(a.bisMs == aBis)
        let bVon = try #require(zweite.first).vonMs - Erkennung.randMs
        #expect(b.vonMs == bVon)
    }

    @Test func ohneTippIstDieGanzeAufnahmeEinTakeAmGewaehltenBereich() throws {
        let k = KleinerPlan()
        let woerter = Sprechen.woerter("satz eins satz zwei", ab: 1000) + Sprechen.woerter("danke fürs zuschauen", ab: 5000)
        let ereignisse = [Self.start(500, bereich: k.kapitelA.id, erkennung: false), Self.ende(9000)]
        let e = try #require(Erkennung.eingang(plan: k.plan, woerter: woerter, ereignisse: ereignisse))
        let takes = Erkennung.erkennen(e).takes
        #expect(takes.count == 1)
        let take = try #require(takes.first)
        #expect(take.bereichId == k.kapitelA.id)
        #expect(take.vonMs <= woerter[0].vonMs)
        let letztes = try #require(woerter.last).bisMs
        #expect(take.bisMs >= letztes)
    }

    @Test func pilleAusserhalbDerAuswahl() throws {
        let k = KleinerPlan()
        let erste = Sprechen.woerter("danke fürs zuschauen", ab: 1000)
        let zweite = Sprechen.woerter("satz eins satz zwei satz drei", ab: 4000)
        let ereignisse = [
            Self.start(500, bereich: k.schluss.id, erkennung: false),
            Self.tipp(3000, Grenze(tipp: .pille, bereichId: k.schluss.id, zielBereichId: k.rakete.id)),
            Self.ende(8000),
        ]
        let e = try #require(Erkennung.eingang(plan: k.plan, woerter: erste + zweite, ereignisse: ereignisse))
        #expect(Self.ids(e.bereiche) == [k.schluss.id, k.rakete.id])
        let takes = Erkennung.erkennen(e).takes
        let bereiche = takes.map { $0.bereichId }
        #expect(bereiche == [k.schluss.id, k.rakete.id])

        // Mit Erkennung: die kleinsten Bereiche des Ziels kommen dazu, in Plan-Reihenfolge.
        let mitEreignisse = [ereignisse[0], ereignisse[1], ereignisse[2]].map { ereignis -> Ereignis in
            guard ereignis.art == .aufnahmeStart else { return ereignis }
            return Self.start(500, bereich: k.schluss.id, erkennung: true)
        }
        let mit = try #require(Erkennung.eingang(plan: k.plan, woerter: erste + zweite, ereignisse: mitEreignisse))
        #expect(mit.art == .ablesen)
        #expect(Self.ids(mit.bereiche) == [k.abschnitte[0].id, k.abschnitte[1].id, k.schluss.id])
    }

    // MARK: - Wo geschnitten wird

    static func zweiBereiche() -> [TeilText] {
        [TeilText(teilId: Kennung(), nummer: 1, saetze: ["eins zwei drei."]),
         TeilText(teilId: Kennung(), nummer: 2, saetze: ["vier fünf sechs."])]
    }

    @Test func geschnittenWirdAmWortNichtAmTipp() throws {
        let b = Self.zweiBereiche()
        let davor = Sprechen.woerter("eins zwei drei", ab: 1000)
        let letztes = try #require(davor.last).bisMs
        let tippZeit = letztes + 100
        let weiter = ErkennungsTipp(zeitMs: tippZeit, grenze: Grenze(tipp: .weiter, bereichId: b[0].teilId, zielBereichId: b[1].teilId))

        // Viel Platz nach dem Tipp: der Take endet am letzten Wort + Rand, also nach dem Tipp.
        let weit = Sprechen.woerter("vier fünf sechs", ab: 5000)
        let e1 = ErkennungsEingang(bereiche: b, woerter: davor + weit, aufnahme: BelegungAufnahme(nummer: 1, startMs: 500, endeMs: 8000),
                                   tipps: [weiter], art: .ohneErkennung)
        let t1 = Erkennung.erkennen(e1).takes
        #expect(t1.count == 2)
        let bis1 = letztes + Erkennung.randMs
        #expect(t1.first?.bisMs == bis1)
        #expect(bis1 > tippZeit)
        let von2 = weit[0].vonMs - Erkennung.randMs
        #expect(t1.last?.vonMs == von2)

        // Wörter dicht am Tipp: Grenze in der Mitte der Pause, für beide Takes dieselbe.
        let dicht = Sprechen.woerter("vier fünf sechs", ab: letztes + 300)
        let e2 = ErkennungsEingang(bereiche: b, woerter: davor + dicht, aufnahme: BelegungAufnahme(nummer: 1, startMs: 500, endeMs: 8000),
                                   tipps: [weiter], art: .ohneErkennung)
        let t2 = Erkennung.erkennen(e2).takes
        #expect(t2.count == 2)
        let mitte = (letztes + dicht[0].vonMs) / 2
        #expect(t2.first?.bisMs == mitte)
        #expect(t2.last?.vonMs == mitte)
    }

    @Test func bereichOhneTextVonGrenzeZuGrenze() throws {
        let sprechen = TeilText(teilId: Kennung(), nummer: 1, saetze: ["eins zwei drei."])
        let handlung = TeilText(teilId: Kennung(), nummer: 2, saetze: [])
        let woerter = Sprechen.woerter("eins zwei drei", ab: 1000)
        let tippZeit = try #require(woerter.last).bisMs + 100
        let weiter = ErkennungsTipp(zeitMs: tippZeit, grenze: Grenze(tipp: .weiter, bereichId: sprechen.teilId, zielBereichId: handlung.teilId))
        let fertig = ErkennungsTipp(zeitMs: 7000, grenze: Grenze(tipp: .weiter, bereichId: handlung.teilId))
        let e = ErkennungsEingang(bereiche: [sprechen, handlung], woerter: woerter,
                                  aufnahme: BelegungAufnahme(nummer: 1, startMs: 500, endeMs: 9000), tipps: [weiter, fertig], art: .frei)
        let takes = Erkennung.erkennen(e).takes
        #expect(takes.count == 2)
        // Der Take davor endet am Tipp (die Handlung reicht von Grenze zu Grenze), nicht am Wort + Rand.
        #expect(takes.first?.bisMs == tippZeit)
        #expect(takes.last?.bereichId == handlung.teilId)
        #expect(takes.last?.vonMs == tippZeit)
        #expect(takes.last?.bisMs == 7000)
    }

    // MARK: - Frei: „Nochmal“

    static func frei(_ woerter: [Wort], tipps: [(Int, GrenzeTipp)], bereich: TeilText) -> ErkennungsEingang {
        let t = tipps.map { ErkennungsTipp(zeitMs: $0.0, grenze: Grenze(tipp: $0.1, bereichId: bereich.teilId)) }
        return ErkennungsEingang(bereiche: [bereich], woerter: woerter,
                                 aufnahme: BelegungAufnahme(nummer: 1, startMs: 500, endeMs: 12_000), tipps: t, art: .frei)
    }

    @Test func nochmalLaesstDasLetzteStueckAus() throws {
        let bereich = TeilText(teilId: Kennung(), nummer: 1, saetze: ["Heute bauen wir eine Rakete."])
        let gut = Sprechen.woerter("heute bauen wir", ab: 1000)
        let schlecht = Sprechen.woerter("ähm nein falsch", ab: 4000)
        let nochmalZeit = try #require(schlecht.last).bisMs + 200
        let neu = Sprechen.woerter("heute bauen wir eine rakete", ab: nochmalZeit + 400)
        let e = Self.frei(gut + schlecht + neu, tipps: [(nochmalZeit, .nochmal)], bereich: bereich)
        let takes = Erkennung.erkennen(e).takes
        #expect(takes.count == 1)
        let aus = Erkennung.nochmalAuslassungen(e, takes: takes)
        #expect(aus.count == 1)
        let a = try #require(aus.first)
        let von = try #require(gut.last).bisMs + Erkennung.randMs
        let bis = neu[0].vonMs - Erkennung.randMs
        #expect(a.vonMs == von)
        #expect(a.bisMs == bis)
        #expect(a.clip == 1)
        #expect(a.takeId == takes.first?.takeId)

        // Ohne Sprechpause davor fällt alles seit dem Anfang des Takes aus.
        let amStueck = Sprechen.woerter("heute bauen wir ähm nein falsch", ab: 1000)
        let zeit2 = try #require(amStueck.last).bisMs + 200
        let neu2 = Sprechen.woerter("heute bauen wir eine rakete", ab: zeit2 + 400)
        let e2 = Self.frei(amStueck + neu2, tipps: [(zeit2, .nochmal)], bereich: bereich)
        let takes2 = Erkennung.erkennen(e2).takes
        let aus2 = Erkennung.nochmalAuslassungen(e2, takes: takes2)
        #expect(aus2.count == 1)
        #expect(aus2.first?.vonMs == takes2.first?.vonMs)
    }

    @Test func nochmalOhneWortUndZweimal() throws {
        let bereich = TeilText(teilId: Kennung(), nummer: 1, saetze: ["Heute bauen wir eine Rakete."])
        let schlecht = Sprechen.woerter("ähm nein falsch", ab: 1000)
        let zeit = try #require(schlecht.last).bisMs + 200
        let neu = Sprechen.woerter("heute bauen wir eine rakete", ab: zeit + 2000)
        // Zweimal hintereinander: das zweite „Nochmal“ hat kein Wort seit dem ersten.
        let e = Self.frei(schlecht + neu, tipps: [(zeit, .nochmal), (zeit + 800, .nochmal)], bereich: bereich)
        let takes = Erkennung.erkennen(e).takes
        let aus = Erkennung.nochmalAuslassungen(e, takes: takes)
        #expect(aus.count == 1)
        // Das Stück endet vor dem ersten Wort des neuen Anlaufs, über das zweite „Nochmal“ hinweg.
        let bis = neu[0].vonMs - Erkennung.randMs
        #expect(aus.first?.bisMs == bis)
        #expect(aus.first?.vonMs == takes.first?.vonMs)

        // „Nochmal“ und danach kein Wort mehr bis „Weiter“: das Stück reicht bis zum Ende des Takes.
        let andere = TeilText(teilId: Kennung(), nummer: 2, saetze: ["Noch ein Satz."])
        let gut = Sprechen.woerter("heute bauen wir", ab: 1000)
        let schlecht2 = Sprechen.woerter("ähm nein falsch", ab: 4000)
        let zeit2 = try #require(schlecht2.last).bisMs + 200
        let danach = Sprechen.woerter("noch ein satz", ab: zeit2 + 2000)
        let tipps4 = [ErkennungsTipp(zeitMs: zeit2, grenze: Grenze(tipp: .nochmal, bereichId: bereich.teilId)),
                      ErkennungsTipp(zeitMs: zeit2 + 1000,
                                     grenze: Grenze(tipp: .weiter, bereichId: bereich.teilId, zielBereichId: andere.teilId))]
        let e4 = ErkennungsEingang(bereiche: [bereich, andere], woerter: gut + schlecht2 + danach,
                                   aufnahme: BelegungAufnahme(nummer: 1, startMs: 500, endeMs: 12_000), tipps: tipps4, art: .frei)
        let takes4 = Erkennung.erkennen(e4).takes
        #expect(takes4.count == 2)
        let aus4 = Erkennung.nochmalAuslassungen(e4, takes: takes4)
        #expect(aus4.count == 1)
        #expect(aus4.first?.bisMs == takes4.first?.bisMs)
        let von4 = try #require(gut.last).bisMs + Erkennung.randMs
        #expect(aus4.first?.vonMs == von4)

        // „Nochmal“ ganz am Anfang: nichts.
        let e2 = Self.frei(neu, tipps: [(700, .nochmal)], bereich: bereich)
        #expect(Erkennung.nochmalAuslassungen(e2, takes: Erkennung.erkennen(e2).takes).isEmpty)

        // Nicht Frei: keine gerechnete Auslassung.
        var e3 = e
        e3.art = .ohneErkennung
        #expect(Erkennung.nochmalAuslassungen(e3, takes: Erkennung.erkennen(e3).takes).isEmpty)
    }
}
