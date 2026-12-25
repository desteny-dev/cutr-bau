import Foundation
import Testing
@testable import DrehKern

/// Auftrag SN: Was in den Soll-Bildern steht, ergibt sich aus den Regeln.
@Suite("Schnitt nach dem Zielbild") struct SchnittSollTests {
    typealias Soll = SchnittSollBeispiel
    static let ansicht = SchnittAnsicht(Soll.bauen().stand)

    @Test("Sechs Stücke, 0:58, vier Pausen, 0:06; Nummern, Namen und Farben wie im Bild")
    func film() {
        let a = Self.ansicht
        #expect(a.stuecke.map { $0.id } == Soll.stuecke)
        #expect(a.stuecke.map { a.schild(teil: $0.id) } == ["1.1", "1.2", "2.1 a", "2.1 b", "2.1 c", "2.2"])
        #expect(a.stuecke.map { a.farbe(teil: $0.id) } == [1, 1, 2, 2, 2, 2])
        #expect(DauerText.uhr(ms: a.dauerMs) == "0:58")
        #expect(a.stilleAnzahl == 4)
        #expect(DauerText.uhr(ms: a.stilleMs) == "0:06")
        #expect(a.titel(teil: Soll.b) == "Wo stehen wir")
        #expect(a.nummer(teil: Soll.b) == "2.1")
        #expect(a.buchstabe(teil: Soll.b) == "b")
        #expect(a.buchstabe(teil: Soll.stuecke[0]) == nil)
        #expect(a.stueck(teil: Soll.b).map { DauerText.uhr(ms: $0.dauerMs) } == "0:09")
    }

    @Test("Zwei Takes: einer im Film, der andere mit dem Hinweis")
    func takes() {
        let a = Self.ansicht
        let zeilen = a.takes(teil: Soll.b)
        // Der neueste oben, wie im Dreh.
        #expect(zeilen.map { $0.wahl.nummer } == [2, 1])
        #expect(zeilen.map { $0.wahl.gewaehlt } == [true, false])
        #expect(zeilen.map { a.takeHinweis($0) } == [nil, DrehTakes.nichtZuEnde])
        #expect(zeilen.map { DauerText.uhr(ms: $0.wahl.dauerMs) } == ["0:09", "0:11"])
    }

    @Test("Jeder Take hat sein eigenes Bild aus einer Datei, die da ist", arguments: [1, 2])
    func takeBilder(kameras: Int) throws {
        let a = SchnittAnsicht(Soll.bauen(kameras: kameras).stand)
        for teil in Soll.stuecke {
            let zeilen = a.takes(teil: teil)
            #expect(!zeilen.isEmpty)
            var bilder: Set<SchnittBild> = []
            for z in zeilen {
                let bild = try #require(a.takeBild(teil: teil, drehId: z.wahl.drehId, nummer: z.wahl.nummer))
                #expect(a.stand.vorhandeneDateien.contains(bild.dateiname))
                bilder.insert(bild)
            }
            #expect(bilder.count == zeilen.count)
        }
    }

    // MARK: Text

    @Test("Der Text läuft mit: am Zeiger 0:26 der Satz aus 2.1 b, jeder Satz führt zu seiner Stelle")
    func rede() {
        let r = Self.ansicht.rede
        #expect(r.saetze.count == 6)
        #expect(r.satz(beiMs: 26_000).map { r.saetze[$0].text } == "Der erste Guss hatte einen Riss, quer durch die Form.")
        #expect(r.satz(beiMs: 0) == 0)
        for (i, s) in r.saetze.enumerated() {
            #expect(r.satz(beiMs: s.filmVonMs) == i)
            #expect(Self.ansicht.stueck(beiMs: s.filmVonMs)?.id == s.teil)
        }
        #expect(SchnittRede(saetze: []).satz(beiMs: 5) == nil)
    }

    @Test("Ohne Transkript gibt es keinen Text")
    func ohneTranskript() {
        var stand = Soll.bauen().stand
        stand.transkripte = []
        let a = SchnittAnsicht(stand)
        #expect(a.rede.saetze.isEmpty)
        #expect(a.woerter(teil: Soll.b).isEmpty)
    }

    @Test("Zwei Kameras mit Transkript: jedes Wort einmal")
    func zweiKameras() {
        #expect(SchnittAnsicht(Soll.bauen(kameras: 2).stand).rede.saetze == Self.ansicht.rede.saetze)
    }

    @Test("Kante ziehen: Wörter hinter der Kante fallen heraus, weiter gezogen kommen sie dazu")
    func kante() throws {
        let a = SchnittAnsicht(Soll.bauen(.danach).stand)
        let woerter = a.woerter(teil: Soll.b, mitUmgebung: true)
        func weg(_ um: Int) -> [String] {
            woerter.filter { a.faelltRaus($0, teil: Soll.b, seite: .ende, umMs: um) }.map { $0.text }
        }
        #expect(weg(0) == ["Also,", "äh"])
        #expect(weg(1_800) == [])
        #expect(weg(-1_300) == ["Form.", "Also,", "äh"])
        // Ohne Umgebung nur, was im Stück liegt.
        #expect(a.woerter(teil: Soll.b).allSatisfy { $0.imFilm })
    }

    @Test("Stelle raus: über Wörter gewischt, herausgenommen, wieder da")
    func stelleRaus() throws {
        let a = SchnittAnsicht(Soll.bauen(.mitte).stand)
        let woerter = a.woerter(teil: Soll.b)
        let also = try #require(woerter.first { $0.text == "also," })
        let aeh = try #require(woerter.first { $0.text == "äh," })
        let vor = try #require(a.stelle(von: also, bis: aeh, in: woerter))
        let zurueck = try #require(a.stelle(von: aeh, bis: also, in: woerter))
        #expect(vor == zurueck)
        #expect(SchnittTexte.sekunden(vor.bisMs - vor.vonMs) == "1,8 s")
        let w = try #require(a.raus(vonMs: vor.vonMs, bisMs: vor.bisMs, jetzt: Zeitpunkt(millisekunden: 5)))
        let danach = SchnittAnsicht(a.stand.mit(w))
        #expect(danach.dauerMs == a.dauerMs - (vor.bisMs - vor.vonMs))
        let neu = danach.woerter(teil: Soll.b)
        #expect(neu.filter { !$0.imFilm }.map { $0.text } == ["also,", "äh,"])
        #expect(danach.rede.saetze[3].text == "Der erste Guss hatte einen Riss, quer durch die Form.")
        let stelle = try #require(neu.first { !$0.imFilm }.flatMap { danach.stelle(zu: $0) })
        let heim = try #require(danach.zurueckholen(stelle, jetzt: Zeitpunkt(millisekunden: 6)))
        #expect(SchnittAnsicht(danach.stand.mit(heim)).dauerMs == a.dauerMs)
    }

    @Test("Wörter stehen in Zeilen, keins ragt heraus, jeder Finger trifft ein Wort")
    func umbruch() {
        let breiten = [40.0, 60, 30, 120, 20, 500, 10]
        let u = WortUmbruch(breiten: breiten, leer: 5, platz: 150, zeile: 33)
        #expect(u.plaetze.allSatisfy { $0.x >= 0 && $0.rechts <= 150 })
        #expect(u.zeilen == [0, 0, 0, 1, 1, 2, 3])
        #expect(u.hoehe == 132)
        for (i, p) in u.plaetze.enumerated() { #expect(u.treffer(x: p.mitteX, y: p.mitteY) == i) }
        #expect(u.treffer(x: 149, y: 5) == 2)
        #expect(u.treffer(x: -9, y: -50) == 0)
        #expect(u.ersteZeile(um: 6, platz: 70) == 2)
        #expect(u.ersteZeile(um: 0, platz: 70) == 0)
        #expect(u.ersteZeile(um: 6, platz: 500) == 0)
        // Nur eine Zeile hat Platz: Dann die mit dem Wort, nicht die davor.
        #expect(u.ersteZeile(um: 3, platz: 40) == u.zeilen[3])
        #expect(WortUmbruch(breiten: [], leer: 5, platz: 100, zeile: 33).treffer(x: 1, y: 1) == nil)
    }

    // MARK: Streifen und Übersicht

    @Test("Der ganze Film passt von Rand zu Rand; Lineal, Zeiger und Streifen stehen übereinander")
    func streifen() {
        let l = TimelineLage.streifen(breite: 424, streifen: 84)
        let a = l.ganzerFilm(gesamtMs: 58_000)
        #expect(abs(a.x(ms: 0) - 12) < 0.01)
        #expect(abs(a.x(ms: 58_000) - 412) < 0.01)
        #expect(l.reihen == [TimelineBand(y: 34, hoehe: 84)])
        #expect(l.zeiger.ende == l.reihen[0].ende + 7)
        #expect(l.hoehe == 138)
        // Das Fenster zum Zeichnen hat dieselben Bänder.
        let f = l.fenster(a)
        #expect(f.lage.reihen == l.reihen && f.lage.lineal == l.lineal && f.lage.hoehe == l.hoehe)
        #expect(f.lage.breite == 636)
    }

    @Test("Eine Kante anfassen holt heran, und die Kante bleibt unter dem Finger")
    func heran() {
        let l = TimelineLage.streifen(breite: 424, streifen: 84)
        let a = l.ganzerFilm(gesamtMs: 58_000)
        for ms in [0.0, 31_000, 58_000] {
            let nah = a.heran(anMs: ms)
            #expect(nah.punkteJeSekunde == 40)
            #expect(abs(nah.x(ms: ms) - a.x(ms: ms)) < 0.01)
        }
        var schon = a
        schon.punkteJeSekunde = 90
        #expect(schon.heran(anMs: 5) == schon)
        // Mehr Rand für die Griffe: der Film ist danach noch da.
        let luft = a.mitRand(TimelineLage.streifenLuft)
        #expect(luft.x(ms: 0) >= 21.9 && luft.x(ms: 58_000) <= 402.1)
    }

    @Test("Übersicht: ein Balken je Kapitel, der Rahmen zeigt das Fenster und schiebt es")
    func uebersicht() {
        let film = Self.ansicht
        let u = SchnittUebersicht(breite: 392, gesamtMs: film.dauerMs)
        let balken = film.abschnittLagen.map { u.kapitel($0) }
        #expect(balken.count == 2)
        #expect(balken[0].x == 0 && balken[0].rechts < balken[1].x)
        #expect(abs(balken[1].rechts - 392) < 0.01)
        let l = TimelineLage.streifen(breite: 424, streifen: 84)
        let ganz = l.ganzerFilm(gesamtMs: film.dauerMs)
        #expect(u.rahmen(ganz).breite == 396)
        let nah = ganz.gezoomt(auf: 30, fokusPt: 212)
        let vorher = u.rahmen(nah)
        let nachher = u.rahmen(u.gezogen(nah, um: 20))
        #expect(abs(nachher.x - vorher.x - 20) < 0.5)
        #expect(abs(u.rahmen(u.zu(nah, x: 100)).mitteX - 100) < 0.5)
        // Nie über den Rand hinaus, nie zu schmal.
        for x in stride(from: -50.0, through: 450, by: 25) {
            let r = u.rahmen(u.zu(ganz.gezoomt(auf: 600, fokusPt: 10), x: x))
            #expect(r.x >= -2 && r.rechts <= 394.01 && r.breite >= 14)
        }
        #expect(SchnittUebersicht(breite: 392, gesamtMs: 0).rahmen(l.ganzerFilm(gesamtMs: 0)).breite >= 14)
    }

    // MARK: Tonkurve

    @Test("Die Balken zeigen den Ton: Wort hoch, Pause klein, leiser kleiner, stumm ganz klein")
    func tonKurve() throws {
        let b = Soll.bauen()
        let s = try #require(Self.ansicht.stueck(teil: Soll.stuecke[0]))
        let pegel = try #require(b.pegel.values.first)
        let k = TonKurve(pegel: pegel, stueck: s.roh)
        // Die Pausen sind heraus: genau so viele Werte, wie das Stück im Film lang ist.
        #expect(abs(k.werte.count * TonKurve.schrittMs - s.dauerMs) <= 2 * TonKurve.schrittMs)
        func balken(_ laut: Int, _ stumm: Bool) -> [Double] {
            k.balken(links: 0, rechts: 280, punkteJeSekunde: 40, vonX: 0, bisX: 280, lautstaerke: laut, stumm: stumm).map { $0.hoehe }
        }
        let voll = balken(100, false)
        #expect(voll.count > 60)
        #expect((voll.max() ?? 0) > 9)
        #expect(voll.first == 3)
        #expect(zip(voll, balken(50, false)).allSatisfy { $0.0 >= $0.1 })
        #expect(balken(100, true).allSatisfy { $0 == 3 })
        // Beim Schieben wandern dieselben Balken mit.
        let teil = k.balken(links: -100, rechts: 180, punkteJeSekunde: 40, vonX: 0, bisX: 100, lautstaerke: 100, stumm: false)
        let alle = k.balken(links: 0, rechts: 280, punkteJeSekunde: 40, vonX: 0, bisX: 280, lautstaerke: 100, stumm: false)
        for t in teil { #expect(alle.contains { abs($0.x - 100 - t.x) < 0.001 && $0.hoehe == t.hoehe }) }
    }

    // MARK: Zeiten

    @Test("Mit Zehnteln")
    func zehntel() {
        #expect(DauerText.uhrZehntel(ms: 31_200) == "0:31,2")
        #expect(DauerText.uhrZehntel(ms: 59_960) == "1:00,0")
        #expect(DauerText.uhrZehntel(ms: -5) == "0:00,0")
    }

    // MARK: Abschnitte im Film

    @Test("Takes von Abschnitten sind im Film: jeder Abschnitt ein Stück, Dreh und Schnitt sagen dasselbe")
    func abschnitteImFilm() throws {
        let a = Self.ansicht
        let imFilm = Set(a.stuecke.compactMap { $0.takeId })
        #expect(imFilm == DrehTakes.imFilm(a.lage))
        // Dreh und Schnitt stehen an derselben Stelle.
        for s in a.stuecke {
            let mitte = (s.filmVonMs + s.filmBisMs) / 2
            let imPlan = try #require(FilmBruecke.planMs(filmMs: mitte, plan: a.stand.plan, tempo: nil, film: a.film))
            let zurueck = try #require(FilmBruecke.filmMs(planMs: imPlan, plan: a.stand.plan, tempo: nil, film: a.film))
            #expect(a.stueck(beiMs: zurueck)?.id == s.id)
        }
    }

    @Test("Ein Abschnitt fehlt noch: die gedrehten sind trotzdem im Film")
    func abschnittFehlt() {
        var stand = Self.ansicht.stand
        stand.plan.abschnitte[1].teile[0].text.append("Noch ein Satz.")
        stand.plan.abschnitte[1].teile[0].abschnitte?.append(TeilAbschnitt(abSatz: 3))
        #expect(SchnittAnsicht(stand).stuecke.map { $0.id } == Soll.stuecke)
    }

    @Test("Trennen, entfernen, Blende: das Beispiel aus dem Auftrag an einem Abschnitt")
    func beispiel() throws {
        var a = Self.ansicht
        func t(_ n: Int) -> Zeitpunkt { Zeitpunkt(millisekunden: n) }
        let s = try #require(a.stueck(teil: Soll.b))
        a = SchnittAnsicht(a.stand.mit(try #require(a.trennen(filmMs: (s.filmVonMs + s.filmBisMs) / 2, jetzt: t(1)))))
        #expect(a.stuecke.count == 7)
        #expect(a.schild(teil: a.stuecke[4].id) == "2.1 b")
        let vorher = a.dauerMs
        let hinten = a.stuecke[4]
        a = SchnittAnsicht(a.stand.mit(try #require(a.entfernen(teil: hinten.id, jetzt: t(2)))))
        #expect(a.dauerMs == vorher - hinten.dauerMs)
        a = SchnittAnsicht(a.stand.mit(try #require(a.uebergang(teil: Soll.stuecke[4], .blende, dauerMs: 500, jetzt: t(3)))))
        #expect(a.naehte.first { $0.teilId == Soll.stuecke[4] }?.art == .blende)
        #expect(a.dauerMs == vorher - hinten.dauerMs)
    }
}
