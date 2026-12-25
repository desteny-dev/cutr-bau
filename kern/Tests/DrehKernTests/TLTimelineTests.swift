import Foundation
import Testing
@testable import DrehKern

@Suite("TL: Timeline – Lage, Treffer, Einrasten, Vergrößern um einen Punkt")
struct TLTimelineTests {
    static let kapitelId = Kennung()

    /// Ein Plan mit 4 Kapiteln, 10 Szenen und 40 Abschnitten je 5 s: 200 s.
    static func vierzig() -> FilmReihe {
        var kapitel: [FilmReiheStueck] = []
        var szenen: [FilmReiheStueck] = []
        var abschnitte: [FilmReiheStueck] = []
        func s(_ e: PlanEbene, _ name: String, _ kurz: String, _ von: Int, _ bis: Int) -> FilmReiheStueck {
            FilmReiheStueck(id: Kennung(), ebene: e, name: name, kurz: kurz, vonMs: von, bisMs: bis, farbe: 1, gedreht: von < 20_000,
                            gewaehlt: false, angefangen: von == 20_000)
        }
        for i in 0..<40 { abschnitte.append(s(.abschnitt, "Abschnitt", "b", i * 5_000, (i + 1) * 5_000)) }
        for i in 0..<10 { szenen.append(s(.szene, "Wo stehen wir", "2.1", i * 20_000, (i + 1) * 20_000)) }
        for i in 0..<4 { kapitel.append(s(.kapitel, "Der Stand", "2", i * 50_000, (i + 1) * 50_000)) }
        return FilmReihe(zeilen: [kapitel, szenen, abschnitte], gesamtMs: 200_000, spanneVonMs: 20_000, spanneBisMs: 25_000,
                         zeigerMs: 20_000)
    }

    private func lage(_ hoehe: Double, breite: Double = 400, reihen: Int = 3, mitPlan: Bool = true) -> TimelineLage {
        TimelineLage(breite: breite, hoehe: hoehe, reihen: reihen, mitPlan: mitPlan)
    }

    // MARK: Lage

    @Test("Bereit (146 hoch): die Höhen aus soll_1, höchstens 2 Punkte daneben")
    func masseBereit() {
        let l = lage(146)
        #expect(l.art == .bereit)
        #expect(l.lineal == TimelineBand(y: 8, hoehe: 18))
        #expect(l.kapsel == TimelineBand(y: 6, hoehe: 20))
        // Soll-Bild: 32–56, 61–89, 94–122; die Griffe ragen dort 2 Punkte über die Timeline hinaus, hier geben die Reihen nach.
        for (band, soll) in zip(l.reihen, [(32.0, 56.0), (61, 89), (94, 122)]) {
            #expect(abs(band.y - soll.0) <= 2)
            #expect(abs(band.ende - soll.1) <= 2.001)
        }
        #expect(l.griffe == TimelineBand(y: 124, hoehe: 22))
        #expect(l.zeiger.y == 26)
        #expect(abs(l.zeiger.ende - 126) < 0.001)
        #expect(l.striche.y == 27)
        #expect(abs(l.striche.ende - 126) < 0.001)
    }

    @Test("Flach (73 hoch) und ohne Plan (116 hoch): die Höhen aus soll_2 und soll_3")
    func masseFlachUndLos() {
        let f = lage(73)
        #expect(f.art == .flach)
        #expect(f.lineal == nil)
        #expect(f.griffe == nil)
        #expect(f.reihen == [TimelineBand(y: 30, hoehe: 9), TimelineBand(y: 43, hoehe: 9), TimelineBand(y: 56, hoehe: 9)])
        #expect(f.kapsel == TimelineBand(y: 4, hoehe: 20))
        #expect(f.striche == TimelineBand(y: 25, hoehe: 46))
        #expect(f.zeiger == TimelineBand(y: 24, hoehe: 47))
        let o = lage(116, reihen: 1, mitPlan: false)
        #expect(o.art == .ohnePlan)
        #expect(o.reihen == [TimelineBand(y: 38, hoehe: 62)])
        #expect(o.kapsel == TimelineBand(y: 4, hoehe: 20))
        #expect(o.zeiger.ende == 108)
        #expect(o.griffe == nil)
    }

    @Test("Bei jeder Höhe: Reihen untereinander mit Lücke, alles innerhalb der Timeline, Griffe unter den Reihen")
    func nichtsUeberlappt() {
        for hoehe in stride(from: 60.0, through: 300, by: 1) {
            for reihen in 1...3 {
                for plan in [true, false] {
                    let l = lage(hoehe, reihen: reihen, mitPlan: plan)
                    for (a, b) in zip(l.reihen, l.reihen.dropFirst()) { #expect(a.ende < b.y) }
                    #expect((l.reihen.first?.y ?? 0) >= l.kapsel.ende)
                    if let lineal = l.lineal { #expect(lineal.ende <= (l.reihen.first?.y ?? 0)) }
                    let unten = l.reihen.last?.ende ?? 0
                    #expect(l.reihen.allSatisfy { $0.hoehe > 0 })
                    if let g = l.griffe {
                        #expect(g.y >= unten)
                        #expect(g.ende <= hoehe + 0.001)
                    }
                    #expect(l.zeiger.ende <= hoehe + 0.001)
                    // Luft nach oben: Die Zeit am Zeiger klebt nie an der Kante, und der rote Balken liegt unter ihr.
                    #expect(l.kapsel.y >= 4)
                    #expect(l.striche.y >= l.kapsel.ende)
                }
            }
        }
    }

    @Test("Stücke einer Reihe überdecken sich nie, bei keinem Zoom; ganz draußen liegt der ganze Film zwischen den weichen Rändern")
    func stueckeNebeneinander() {
        let reihe = Self.vierzig()
        let l = lage(146)
        var a = l.ganz(gesamtMs: reihe.gesamtMs)
        #expect(abs(a.x(ms: 0) - 20) < 0.001)
        #expect(abs(a.x(ms: 200_000) - 380) < 0.001)
        for _ in 0..<12 {
            let stuecke = l.stuecke(reihe.zeilen, a)
            #expect(!stuecke.isEmpty)
            for z in 0...2 {
                let zeile = stuecke.filter { $0.zeile == z }
                for (x, y) in zip(zeile, zeile.dropFirst()) {
                    #expect(x.flaeche.x + x.flaeche.breite < y.flaeche.x)
                }
            }
            a = a.gezoomt(faktor: 1.7, fokusPt: 200)
        }
        // So nah, dass ein Satz den Bildschirm füllt.
        #expect(a.punkteJeSekunde == SchnittMassstab.groesst)
    }

    @Test("Schrift: ganz, sonst kurz, sonst nichts; sie bleibt am linken Rand stehen und lässt Platz für das Zeichen")
    func schrift() throws {
        let reihe = Self.vierzig()
        let l = lage(146)
        let misst: (String) -> Double = { Double($0.count) * 7 }
        let szene = reihe.zeilen[1][0]
        #expect(TimelineLage.schrift(szene, platz: 200, breite: misst) == "2.1 Wo stehen wir")
        #expect(TimelineLage.schrift(szene, platz: 60, breite: misst) == "2.1")
        #expect(TimelineLage.schrift(szene, platz: 10, breite: misst) == nil)
        #expect(TimelineLage.schrift(reihe.zeilen[2][0], platz: 200, breite: misst) == "b")
        // 20 Punkte je Sekunde, um 200 Punkte geschoben: Die erste Szene (0…400) ragt links hinaus, ihr Name steht bei 8.
        let a = l.ganz(gesamtMs: 200_000).haltend(ms: 10_000, beiX: 0, punkte: 20)
        let erste = try #require(l.stuecke(reihe.zeilen, a).first { $0.stueck.id == szene.id })
        #expect(erste.schriftX == 8)
        #expect(erste.zeichen == .haken)
        #expect(abs(erste.schriftPlatz - (199 - 30)) < 0.001)
        let zweite = try #require(l.stuecke(reihe.zeilen, a).first { $0.stueck.id == reihe.zeilen[1][1].id })
        // Ihr Ende liegt nicht im Bild: kein Zeichen.
        #expect(zweite.zeichen == nil)
        let offen = try #require(l.stuecke(reihe.zeilen, a).first { $0.stueck.id == reihe.zeilen[2][4].id })
        #expect(offen.zeichen == .punkt)
        // Flach steht nichts auf den Stücken.
        #expect(lage(73).stuecke(reihe.zeilen, a).allSatisfy { $0.zeichen == nil && $0.schriftPlatz == 0 })
    }

    @Test("Größte Schrift: Namen, Zeit und Lineal wachsen nur, solange sie in ihre Reihe passen; auch die kleinste Timeline zeigt Namen")
    func schriftWaechstNurInDieReihe() {
        for hoehe in stride(from: 110.0, through: 300, by: 5) {
            var vorher = [0.0, 0, 0, 0, 0]
            for stufe in 0...DrehAufteilung.groessteSchriftStufe {
                let l = TimelineLage(breite: 400, hoehe: hoehe, reihen: 3, mitPlan: true, schrift: DrehAufteilung.schriftFaktor(stufe: stufe))
                let jetzt = (0..<3).map { l.nameGroesse(zeile: $0) } + [l.kapselGroesse, l.linealGroesse]
                // Eine Zeile Schrift ist rund 1,2-mal so hoch wie ihre Größe.
                for (band, groesse) in zip(l.reihen, jetzt) {
                    #expect(groesse * 1.2 < band.hoehe)
                    #expect(groesse >= 10)
                    #expect(band.hoehe >= TimelineLage.schriftAbHoehe)
                }
                #expect(l.kapselGroesse * 1.2 < l.kapsel.hoehe)
                #expect(l.linealGroesse * 1.2 < TimelineLage.linealHoehe)
                for (a, b) in zip(vorher, jetzt) { #expect(a <= b) }
                vorher = jetzt
            }
        }
        // Normale Einstellung: die Größen der Soll-Bilder.
        let l = lage(146)
        #expect((0..<3).allSatisfy { l.nameGroesse(zeile: $0) == 13 })
        #expect(l.kapselGroesse == 12)
        #expect(l.linealGroesse == 11)
        #expect(lage(116, reihen: 1, mitPlan: false).nummerGroesse == 20)
    }

    // MARK: Lineal

    @Test("Lineal: alle 10 s bei einer Minute (soll_1), alle 5 s ohne Plan (soll_3), minütlich bei langen Filmen; nie enger als 44")
    func lineal() {
        #expect(TimelineLage.linealSchrittMs(punkteJeSekunde: 400.0 / 60) == 10_000)
        #expect(TimelineLage.linealSchrittMs(punkteJeSekunde: 16.4) == 5_000)
        #expect(TimelineLage.linealSchrittMs(punkteJeSekunde: 1) == 60_000)
        #expect(TimelineLage.linealSchrittMs(punkteJeSekunde: 600) == 1_000)
        let l = lage(146)
        let a = l.ganz(gesamtMs: 200_000).haltend(ms: 24_000, beiX: 0, punkte: 400.0 / 60)
        let striche = l.linealStriche(a)
        // 20 s liegt noch angeschnitten am linken Rand.
        #expect(striche.map { $0.ms } == [20_000, 30_000, 40_000, 50_000, 60_000, 70_000, 80_000])
        #expect(lage(73).linealStriche(a).isEmpty)
        let ende = l.linealStriche(a.gescrollt(um: 100_000))
        #expect(ende.last?.ms == 200_000)
    }

    @Test("Eine Zeit des Lineals weicht der Kapsel des Zeigers; die Kapsel bleibt am Rand ganz im Bild")
    func kapsel() throws {
        let l = lage(146)
        let mitte = try #require(l.kapsel(zeigerX: 200, schriftBreite: 26))
        #expect(mitte == BildRechteck(x: 180, y: 6, breite: 40, hoehe: 20))
        #expect(TimelineLage.linealSchriftFrei(x: 100, breite: 26, kapsel: mitte))
        #expect(!TimelineLage.linealSchriftFrei(x: 170, breite: 26, kapsel: mitte))
        #expect(TimelineLage.linealSchriftFrei(x: 222, breite: 26, kapsel: mitte))
        #expect(l.kapsel(zeigerX: 0, schriftBreite: 26)?.x == 0)
        #expect(l.kapsel(zeigerX: 400, schriftBreite: 26)?.x == 360)
        #expect(l.kapsel(zeigerX: -30, schriftBreite: 26) == nil)
    }

    // MARK: Vergrößern um einen Punkt

    @Test("Vergrößern: Die Stelle unter den Fingern bleibt unter den Fingern, auch wenn sie dabei wandern")
    func umEinenPunkt() {
        let start = lage(146).ganz(gesamtMs: 200_000).haltend(ms: 80_000, beiX: 200, punkte: 10)
        let unterFinger = start.ms(beiX: 130)
        for faktor in [1.1, 1.8, 3, 7, 0.8, 0.6] {
            let neu = start.gezoomt(faktor: faktor, fokusPt: 130)
            #expect(abs(neu.ms(beiX: 130) - unterFinger) < 0.01)
            let gewandert = start.haltend(ms: unterFinger, beiX: 170, punkte: 10 * faktor)
            #expect(abs(gewandert.ms(beiX: 170) - unterFinger) < 0.01)
            #expect(abs(gewandert.punkteJeSekunde - 10 * faktor) < 0.0001)
        }
    }

    @Test("Vergrößern und Schieben bleiben in den Grenzen: ganzer Film bis ein Satz, nie weiter als die weichen Ränder")
    func grenzen() {
        let ganz = lage(146).ganz(gesamtMs: 200_000)
        #expect(ganz.gezoomt(faktor: 0.01, fokusPt: 50) == ganz)
        let nah = ganz.gezoomt(faktor: 100_000, fokusPt: 200)
        #expect(nah.punkteJeSekunde == 600)
        #expect(abs(nah.gescrollt(um: -1e9).x(ms: 0) - 20) < 0.001)
        #expect(abs(nah.gescrollt(um: 1e9).x(ms: 200_000) - 380) < 0.001)
        // Ohne Plan bleibt ein kurzer Film klein, dahinter hat das nächste Stück Platz.
        let los = lage(116, reihen: 1, mitPlan: false)
        let kurz = los.ganz(gesamtMs: 10_000)
        #expect(kurz.punkteJeSekunde == TimelineLage.losPunkteJeSekunde)
        #expect(abs(kurz.x(ms: 0) - 20) < 0.001)
        let lang = los.ganz(gesamtMs: 60_000)
        #expect(abs((los.neu(lang)?.x ?? 0) + TimelineLage.neuBreite - 380) < 0.001)
    }

    @Test("Aufgehen: eine Minute, die Spanne links im Bild (soll_1); ein kurzer Film ganz; ein gemerkter weiter Blick bleibt")
    func anfang() {
        let l = lage(146)
        let a = l.anfang(gesamtMs: 300_000, gemerkt: SchnittMassstab(), vonMs: 37_000, bisMs: 46_000)
        #expect(abs(a.sichtbarVonMs - 24_000) < 1)
        #expect(abs(a.sichtbarBisMs - 84_000) < 1)
        let kurz = l.anfang(gesamtMs: 30_000, gemerkt: SchnittMassstab(), vonMs: 0, bisMs: 5_000)
        #expect(kurz == l.ganz(gesamtMs: 30_000))
        let weit = l.anfang(gesamtMs: 300_000, gemerkt: SchnittMassstab(punkteJeSekunde: 2), vonMs: 37_000, bisMs: 46_000)
        #expect(weit.punkteJeSekunde == 2)
        // Eine lange Spanne beginnt links im Bild.
        let lang = l.anfang(gesamtMs: 300_000, gemerkt: SchnittMassstab(), vonMs: 37_000, bisMs: 200_000)
        #expect(abs(lang.x(ms: 37_000) - 44) < 0.001)
    }

    @Test("Ohne Plan: Beim Öffnen sind alle Stücke und das nächste zu sehen, solange sie nebeneinander passen; bei vielen steht das Ende da")
    func anfangOhnePlan() {
        let l = lage(116, reihen: 1, mitPlan: false)
        for (stuecke, ms) in [(1, 2_000), (3, 17_000), (6, 60_000), (8, 400_000)] {
            for gemerkt in [SchnittMassstab(), SchnittMassstab(punkteJeSekunde: 300)] {
                let a = l.anfang(gesamtMs: ms, gemerkt: gemerkt, vonMs: ms, bisMs: ms, stuecke: stuecke)
                #expect(abs(a.x(ms: 0) - 20) < 0.001)
                let neu = l.neu(a)
                #expect((neu?.x ?? 1_000) + TimelineLage.neuBreite <= 380.001)
            }
        }
        let viele = l.anfang(gesamtMs: 200_000, gemerkt: SchnittMassstab(), vonMs: 200_000, bisMs: 200_000, stuecke: 30)
        #expect(viele.x(ms: 0) < 0)
        #expect(abs((l.neu(viele)?.x ?? 0) + TimelineLage.neuBreite - 380) < 0.001)
    }

    @Test("Nachrücken: Was zu sehen ist, bleibt stehen; sonst rückt es gerade so weit ins Bild; der Weg dorthin springt nicht")
    func nachruecken() {
        let l = lage(146)
        let a = l.ganz(gesamtMs: 200_000).haltend(ms: 50_000, beiX: 0, punkte: 10)
        #expect(a.gerueckt(zuVonMs: 60_000, bisMs: 70_000, luftPt: 44) == a)
        let rechts = a.gerueckt(zuVonMs: 100_000, bisMs: 110_000, luftPt: 44)
        #expect(abs(rechts.x(ms: 110_000) - 356) < 0.001)
        let links = a.gerueckt(zuVonMs: 20_000, bisMs: 30_000, luftPt: 44)
        #expect(abs(links.x(ms: 20_000) - 44) < 0.001)
        #expect(a.unterwegs(zu: rechts, anteil: 1) == rechts)
        let halb = a.unterwegs(zu: rechts, anteil: 0.5)
        #expect(abs(halb.sichtbarVonMs - (a.sichtbarVonMs + rechts.sichtbarVonMs) / 2) < 0.01)
        #expect(abs(halb.punkteJeSekunde - 10) < 0.0001)
        let anfang = a.unterwegs(zu: rechts.gezoomt(faktor: 4, fokusPt: 200), anteil: 0)
        #expect(abs(anfang.versatzPt - a.versatzPt) < 0.001)
    }

    @Test("Mitlaufen: links frei, ab der Mitte läuft der Film unter dem Zeiger; am Ende wandert er wieder")
    func mitlaufen() {
        let a = lage(146).ganz(gesamtMs: 200_000).haltend(ms: 50_000, beiX: 0, punkte: 10)
        #expect(a.mitlaufend(zeigerMs: 60_000) == a)
        #expect(abs(a.mitlaufend(zeigerMs: 75_000).x(ms: 75_000) - 200) < 0.001)
        #expect(abs(a.mitlaufend(zeigerMs: 30_000).x(ms: 30_000) - 200) < 0.001)
        #expect(a.mitlaufend(zeigerMs: 199_000).x(ms: 199_000) > 300)
        var g = ZeigerGleiten(ms: 1_000)
        g.zu(1_250, uhr: 5_000, gleitet: true)
        #expect(g.stelle(uhr: 5_000) == 1_000)
        #expect(g.stelle(uhr: 5_140) == 1_125)
        #expect(!g.fertig(uhr: 5_140))
        #expect(g.stelle(uhr: 5_300) == 1_250)
        #expect(g.fertig(uhr: 5_300))
        // Zurück oder weit weg: sofort.
        g.zu(0, uhr: 6_000, gleitet: true)
        #expect(g.stelle(uhr: 6_000) == 0)
        g.zu(60_000, uhr: 7_000, gleitet: true)
        #expect(g.stelle(uhr: 7_000) == 60_000)
    }

    @Test("Bei der Aufnahme läuft der Zeiger im Satz mit der Uhr, wartet an seinem Ende und geht ohne Sprung in den nächsten")
    func zeigerLaeuftMit() {
        var g = ZeigerGleiten(ms: 37_000)
        #expect(g.fertig(uhr: 0))
        g.zu(37_000, uhr: 1_000, gleitet: true, laeuftBis: 42_000)
        #expect(!g.fertig(uhr: 1_000))
        #expect(g.stelle(uhr: 1_000) == 37_000)
        #expect(g.stelle(uhr: 5_000) == 41_000)
        #expect(!g.fertig(uhr: 5_000))
        // Dieselbe Meldung noch einmal ändert nichts.
        g.zu(37_000, uhr: 5_000, gleitet: true, laeuftBis: 42_000)
        #expect(g.stelle(uhr: 5_000) == 41_000)
        // „Nochmal“ im selben Satz: wieder von vorn.
        var neu = g
        neu.zu(37_000, uhr: 5_000, gleitet: true, laeuftBis: 42_000, anlauf: 1)
        #expect(neu.stelle(uhr: 5_000) == 37_000)
        #expect(neu.stelle(uhr: 7_000) == 39_000)
        // Die Stimme braucht länger als geplant: Er wartet am Ende des Satzes, dann geht es genau dort weiter.
        #expect(g.stelle(uhr: 9_000) == 42_000)
        #expect(g.fertig(uhr: 9_000))
        g.zu(42_000, uhr: 9_000, gleitet: true, laeuftBis: 46_000)
        #expect(g.stelle(uhr: 9_000) == 42_000)
        #expect(g.stelle(uhr: 11_000) == 44_000)
        // Die Stimme ist schneller: Den Rest des Satzes holt er weich auf.
        g.zu(46_000, uhr: 11_000, gleitet: true, laeuftBis: 50_000)
        #expect(g.stelle(uhr: 11_000) == 44_000)
        #expect(g.stelle(uhr: 11_280) == 46_280)
        // Stopp: Er steht, wo die Seite ihn haben will.
        g.zu(46_000, uhr: 12_000, gleitet: false)
        #expect(g.stelle(uhr: 12_000) == 46_000)
        #expect(g.fertig(uhr: 12_000))
    }

    /// Auftrag DN, Nachtrag 2: Im Rundgang stand der Zeiger nach acht Sekunden Aufnahme bei 0:02.
    @Test("Ohne erkannte Wörter läuft der Zeiger mit der Zeit; kommen welche, richtet er sich weich nach ihnen und geht nie zurück")
    func zeigerOhneUndMitStimme() throws {
        var e = DrehSollBeispiel.bereit()
        // Eine Spanne über mehrere Sätze: die ganze Szene „Der Stand“.
        let raster = try #require(e.sitzung.spanne?.raster)
        let szene = try #require(raster.einheit(bereich: DrehSollBeispiel.b, satz: nil)?.szeneId)
        e.sitzung.antippen(szene)
        let spanne = try #require(e.sitzung.spanne)
        let saetze = spanne.einheiten
        #expect(saetze.count == 3)
        e.phase = .aufnahme
        e.live = FilmLive(bereichId: saetze[0].bereichId, satz: nil, gelaufenMs: 0)
        let still = FilmSeite.bauen(e).reihe
        #expect(still.zeigerMs == spanne.vonMs)
        #expect(still.laeuftBisMs == spanne.bisMs)
        #expect(still.zeiger(nachMs: 8_000) == spanne.vonMs + 8_000)
        // Im Nachlauf nimmt die Kamera noch auf: Er läuft weiter.
        e.phase = .nachlauf
        #expect(FilmSeite.bauen(e).reihe.laeuftBisMs == spanne.bisMs)
        e.phase = .aufnahme

        // Der Reihe nach: ohne Wörter, dann hört die App den ersten, den zweiten und den dritten Satz, dann wieder nichts.
        for stufig in [false, true] {
            var g = ZeigerGleiten(ms: spanne.vonMs)
            var uhr = 0.0
            var zuletzt = Double(spanne.vonMs)
            let lage: [(satz: Int?, dauer: Double)] = [(nil, 6_000), (0, 1_000), (1, 3_000), (2, 20_000), (nil, 2_000)]
            for (satz, dauer) in lage {
                let bereich = satz.map { saetze[$0].bereichId } ?? saetze[0].bereichId
                e.live = FilmLive(bereichId: bereich, satz: satz.flatMap { saetze[$0].satz }, gelaufenMs: 0)
                let reihe = FilmSeite.bauen(e).reihe
                g.zu(reihe.zeigerMs, uhr: uhr, gleitet: !stufig, laeuftBis: reihe.laeuftBisMs, anlauf: reihe.anlauf, stufig: stufig)
                #expect(g.stelle(uhr: uhr) >= zuletzt)
                let ende = uhr + dauer
                while uhr < ende {
                    uhr += 50
                    let jetzt = g.stelle(uhr: uhr)
                    #expect(jetzt >= zuletzt)
                    // Weich: In 50 ms rückt er nie um einen ganzen Satz.
                    if !stufig { #expect(jetzt - zuletzt < 2_000) }
                    zuletzt = jetzt
                }
                if satz == 2 { #expect(zuletzt == Double(saetze[2].bisMs)) }
            }
        }
    }

    @Test("Bewegung reduzieren: Der Zeiger rückt bei der Aufnahme jede Sekunde weiter, ohne zu gleiten")
    func zeigerInStufen() {
        var g = ZeigerGleiten(ms: 5_000)
        g.zu(5_000, uhr: 0, gleitet: false, laeuftBis: 16_000, stufig: true)
        #expect(g.stelle(uhr: 990) == 5_000)
        #expect(g.stelle(uhr: 1_010) == 6_000)
        #expect(g.stelle(uhr: 8_400) == 13_000)
        #expect(g.stelle(uhr: 60_000) == 16_000)
        #expect(g.fertig(uhr: 60_000))
    }

    @Test("Die Stelle der Stimme: nichts vor den Wörtern, dann Bereich und Satz; nach „Nochmal“ wieder nichts, bis Neues passt")
    func stelleDerStimme() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.aufnahmeBeginnen()
        #expect(await lauf.steuerung.stimme() == nil)
        await lauf.sagen("Hello")
        #expect(await lauf.steuerung.stimme() == nil)
        await lauf.sagen("there my friend.")
        #expect(await lauf.steuerung.stimme() == StimmenStelle(bereichId: SteuerungBau.t1.id, satz: 0))
        await lauf.sagen("Welcome to the shop.")
        #expect(await lauf.steuerung.stimme() == StimmenStelle(bereichId: SteuerungBau.t1.id, satz: 1))
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.nochmal()
        #expect(await lauf.steuerung.stimme() == nil)
        await lauf.sagen("Um")
        #expect(await lauf.steuerung.stimme() == nil)
        await lauf.sagen("Hello there my friend.")
        #expect(await lauf.steuerung.stimme() == StimmenStelle(bereichId: SteuerungBau.t1.id, satz: 0))
        await lauf.sagen("Welcome to the shop. Today we cast a ring.")
        #expect(await lauf.steuerung.stimme() == StimmenStelle(bereichId: SteuerungBau.t2.id, satz: 0))
    }

    @Test("Die Erkennung zählt Sätze im Bereich, die Seite im Text der Szene")
    func satzImText() throws {
        let raster = SpannenRaster.bauen(plan: DrehSollBeispiel.plan, tempo: DrehSollBeispiel.tempo)
        // Abschnitt b beginnt beim zweiten Satz seiner Szene.
        let b = StimmenStelle(bereichId: DrehSollBeispiel.b, satz: 0)
        #expect(raster.imText(b) == StimmenStelle(bereichId: DrehSollBeispiel.b, satz: 1))
        #expect(raster.imText(StimmenStelle(bereichId: DrehSollBeispiel.b, satz: 5)) == nil)
    }

    @Test("Der Zeiger läuft nur, solange die Kamera aufnimmt: bis zum Ende des Satzes, nicht im Countdown")
    func laeuftNurBeiAufnahme() throws {
        var e = DrehSollBeispiel.aufnahme()
        let live = try #require(e.live)
        let bereich = try #require(live.bereichId)
        let einheit = try #require(e.sitzung.spanne?.raster.einheit(bereich: bereich, satz: live.satz))
        let reihe = FilmSeite.bauen(e).reihe
        #expect(reihe.zeigerMs == einheit.vonMs)
        #expect(reihe.laeuftBisMs == einheit.bisMs)
        e.live?.anlauf = 2
        #expect(FilmSeite.bauen(e).reihe.anlauf == 2)
        e.phase = .countdown
        #expect(FilmSeite.bauen(e).reihe.laeuftBisMs == nil)
        e.phase = .pause
        #expect(FilmSeite.bauen(e).reihe.laeuftBisMs == nil)
    }

    @Test("Soll-Bild 2: Vier Sekunden nach dem Start bei 0:37 steht der Zeiger auf 0:41, nie hinter dem Satz; ohne Aufnahme bleibt er")
    func zeigerNachVierSekunden() throws {
        let reihe = FilmSeite.bauen(DrehSollBeispiel.aufnahme()).reihe
        #expect(DauerText.uhr(ms: reihe.zeigerMs) == "0:37")
        let nach = reihe.zeiger(nachMs: DrehSollBeispiel.aufnahmeMs)
        #expect(nach == reihe.zeigerMs + DrehSollBeispiel.aufnahmeMs)
        #expect(DauerText.uhr(ms: nach) == "0:41")
        let ende = try #require(reihe.laeuftBisMs)
        #expect(reihe.zeiger(nachMs: 600_000) == ende)
        let ruhe = FilmSeite.bauen(DrehSollBeispiel.bereit()).reihe
        #expect(ruhe.zeiger(nachMs: DrehSollBeispiel.aufnahmeMs) == ruhe.zeigerMs)
    }

    // MARK: Treffer

    @Test("Treffer: Die Reihe bestimmt die Größe; jedes sichtbare Stück ist in seiner Mitte zu treffen; darüber liegt das Lineal")
    func treffer() {
        let reihe = Self.vierzig()
        let l = lage(146)
        let a = l.ganz(gesamtMs: 200_000).haltend(ms: 24_000, beiX: 0, punkte: 10)
        #expect(l.treffer(x: 200, y: 38, reihe: reihe, a) == .stueck(reihe.zeilen[0][0].id))
        #expect(l.treffer(x: 200, y: 70, reihe: reihe, a) == .stueck(reihe.zeilen[1][2].id))
        #expect(l.treffer(x: 200, y: 100, reihe: reihe, a) == .stueck(reihe.zeilen[2][8].id))
        #expect(l.treffer(x: 200, y: 10, reihe: reihe, a) == .stelle(ms: 44_000))
        for zoom in [2.0, 10, 60] {
            let nah = l.ganz(gesamtMs: 200_000).haltend(ms: 60_000, beiX: 100, punkte: zoom)
            for s in l.stuecke(reihe.zeilen, nah) {
                let links = max(s.flaeche.x, 0)
                let rechts = min(s.flaeche.x + s.flaeche.breite, 400)
                let mitte = s.flaeche.y + s.flaeche.hoehe / 2
                #expect(l.treffer(x: (links + rechts) / 2, y: mitte, reihe: reihe, nah) == .stueck(s.stueck.id))
            }
        }
        // Vor dem Anfang ist nichts.
        let vorn = l.ganz(gesamtMs: 200_000)
        #expect(l.treffer(x: 2, y: 70, reihe: reihe, vorn) == .leer)
        #expect(l.treffer(x: 2, y: 10, reihe: reihe, vorn) == .leer)
    }

    @Test("Ohne Plan: hinter dem Ende trifft der Finger das nächste Stück")
    func trefferNeu() {
        let s = FilmReiheStueck(id: Kennung(), ebene: .szene, name: "Stück 1", kurz: "1", vonMs: 0, bisMs: 10_000, farbe: 1, gedreht: true,
                                gewaehlt: false)
        var reihe = FilmReihe(zeilen: [[s]], gesamtMs: 10_000, zeigerMs: 10_000, neu: true)
        let l = lage(116, reihen: 1, mitPlan: false)
        let a = l.ganz(gesamtMs: 10_000)
        #expect(l.treffer(x: 100, y: 60, reihe: reihe, a) == .stueck(s.id))
        #expect(l.treffer(x: 230, y: 60, reihe: reihe, a) == .neu)
        reihe.neu = false
        #expect(l.treffer(x: 230, y: 60, reihe: reihe, a) == .leer)
    }

    // MARK: Griffe

    @Test("Griffe: 44 breit und hoch zu fassen, der nähere zählt, enge Griffe überdecken sich nicht; sonst schiebt der Finger")
    func griffe() throws {
        let l = lage(146)
        #expect(l.griff(x: 100, y: 130, zeigerX: 300, spanneX: (100, 200)) == .strich(.von))
        #expect(l.griff(x: 121, y: 107, zeigerX: 300, spanneX: (100, 200)) == .strich(.von))
        #expect(l.griff(x: 180, y: 145, zeigerX: 300, spanneX: (100, 200)) == .strich(.bis))
        #expect(l.griff(x: 150, y: 130, zeigerX: 300, spanneX: (100, 200)) == nil)
        #expect(l.griff(x: 100, y: 70, zeigerX: 300, spanneX: (100, 200)) == nil)
        #expect(l.griff(x: 290, y: 22, zeigerX: 300, spanneX: (100, 200)) == .zeiger)
        #expect(l.griff(x: 290, y: 60, zeigerX: 300, spanneX: (100, 200)) == nil)
        let von = try #require(l.griff(.von, vonX: 100, bisX: 104))
        let bis = try #require(l.griff(.bis, vonX: 100, bisX: 104))
        #expect(von.x + von.breite < bis.x)
        #expect(l.griff(x: 95, y: 130, zeigerX: 300, spanneX: (100, 104)) == .strich(.von))
        #expect(l.griff(x: 109, y: 130, zeigerX: 300, spanneX: (100, 104)) == .strich(.bis))
        #expect(l.griff(.von, vonX: -40, bisX: 104) == nil)
        #expect(lage(73).griff(x: 100, y: 60, zeigerX: 300, spanneX: (100, 200)) == nil)
    }

    // MARK: Einrasten

    @Test("Einrasten: Der Strich springt von Satz zu Satz und bleibt an Abschnitten stehen; die Reihe bringt ihr Raster mit")
    func einrasten() throws {
        var a = try FPTests.acht()
        a.plan.abschnitte[0].teile[0].abschnitte = [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1)]
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let reihe = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand())).reihe
        var spanne = try #require(reihe.spanne)
        #expect(spanne.vonMs == reihe.spanneVonMs)
        #expect(spanne.bisMs == reihe.spanneBisMs)
        let grenzen = Set(spanne.raster.einheiten.map { $0.bisMs })
        let abschnitt = try #require(reihe.zeilen.last?.first)
        #expect(grenzen.contains(abschnitt.bisMs))
        var gesehen: Set<Int> = []
        for ms in stride(from: spanne.vonMs, through: reihe.gesamtMs, by: 100) {
            spanne.strichZiehen(.bis, zuMs: ms)
            #expect(grenzen.contains(spanne.bisMs))
            #expect(spanne.bisMs > spanne.vonMs)
            gesehen.insert(spanne.bisMs)
        }
        #expect(gesehen == grenzen)
    }

    @Test("Angefangen: ein Bereich mit Take, der noch nicht fertig ist; fertig ist nicht mehr angefangen")
    func angefangen() throws {
        var a = try FPTests.acht()
        a.plan.abschnitte[0].teile[0].abschnitte = [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1)]
        let abschnitte = try #require(a.plan.abschnitte[0].teile[0].abschnitte)
        let erster = abschnitte[0].id
        let zweiter = abschnitte[1].id
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        func szene(_ stand: FilmTakeStand) throws -> FilmReiheStueck {
            try #require(FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: stand)).reihe.zeilen[1].first)
        }
        #expect(try !szene(FilmTakeStand()).angefangen)
        let halb = try szene(FilmTakeStand(gedreht: [erster], hoechsterTake: [erster: 1]))
        #expect(halb.angefangen && !halb.gedreht)
        let ganz = try szene(FilmTakeStand(gedreht: [erster, zweiter], hoechsterTake: [erster: 1, zweiter: 1]))
        #expect(!ganz.angefangen && ganz.gedreht)
    }
}
