import Foundation
import Testing
@testable import DrehKern

@Suite("TL: Timeline im Schnitt – Zeiger in der Mitte, Treffer, Fenster, Weiterlaufen am Rand")
struct TLSchnittTests {
    private let breite = 400.0
    private let bildHoehe = 80.0

    private func ausschnitt(_ filmMs: Int, zeigerMs: Int = 0, punkte: Double = 48) -> TimelineAusschnitt {
        let s = SchnittAusschnitt(massstab: SchnittMassstab(punkteJeSekunde: punkte), zeigerMs: zeigerMs)
        return .mitte(s, filmMs: filmMs, breite: breite, rand: 42)
    }

    private func finger(_ a: SchnittAnsicht, zeigerMs: Int = 0, punkte: Double = 48, gewaehlt: Kennung? = nil) -> SchnittFinger {
        SchnittFinger(ansicht: a, lage: .schnitt(breite: breite, bildHoehe: bildHoehe),
                      ausschnitt: ausschnitt(a.film.dauerMs, zeigerMs: zeigerMs, punkte: punkte), gewaehlt: gewaehlt)
    }

    // MARK: Ausschnitt

    @Test("Der Zeiger steht in der Mitte: am Anfang, am Ende und dazwischen; schieben geht genau von 0 bis zum Ende")
    func zeigerMitte() {
        for ms in [0, 7_300, 60_000] {
            let a = ausschnitt(60_000, zeigerMs: ms)
            #expect(abs(a.x(ms: Double(ms)) - 200) < 0.001)
            #expect(abs(a.mitteMs - Double(ms)) < 0.001)
        }
        let a = ausschnitt(60_000, zeigerMs: 30_000)
        #expect(abs(a.gescrollt(um: -99_999).mitteMs) < 0.001)
        #expect(abs(a.gescrollt(um: 99_999).mitteMs - 60_000) < 0.001)
        // Federn über das Ende: Der Zeiger bleibt im Film.
        var federt = a
        federt.versatzPt = a.maxVersatzPt + 80
        #expect(federt.mitteMs == 60_000)
        federt.versatzPt = a.minVersatzPt - 80
        #expect(federt.mitteMs == 0)
    }

    @Test("Ganz herausgezoomt passt der Film zwischen die Ränder; hinein geht es bis zur größten Stufe")
    func zoomGrenzen() {
        let weit = ausschnitt(60_000, zeigerMs: 30_000, punkte: 0.2)
        #expect(abs(weit.inhaltPt - (400 - 84)) < 0.001)
        #expect(abs(weit.x(ms: 0) - 42) < 0.001)
        let nah = ausschnitt(60_000, zeigerMs: 30_000, punkte: 9_999)
        #expect(nah.punkteJeSekunde == SchnittMassstab.groesst)
    }

    @Test("Vergrößern im Schnitt hält die Stelle unter den Fingern")
    func zoomUmPunkt() {
        let a = ausschnitt(60_000, zeigerMs: 30_000)
        let unter = a.ms(beiX: 300)
        let b = a.haltend(ms: unter, beiX: 300, punkte: a.punkteJeSekunde * 2)
        #expect(abs(b.x(ms: unter) - 300) < 0.001)
        #expect(b.punkteJeSekunde == a.punkteJeSekunde * 2)
    }

    @Test("Mit Luft läuft die Timeline über das Ende hinaus, ohne dass sich beim Anfassen etwas bewegt")
    func luft() {
        let a = ausschnitt(60_000, zeigerMs: 60_000)
        let l = a.mitLuft(200)
        #expect(l.versatzPt == a.versatzPt)
        #expect(l.punkteJeSekunde == a.punkteJeSekunde)
        #expect(l.gescrollt(um: 500).versatzPt == a.versatzPt + 200)
        #expect(a.gescrollt(um: 500).versatzPt == a.versatzPt)
    }

    @Test("Die Höhen: Zeit und Lineal oben, dann die Bilder in genau der verlangten Höhe")
    func hoehen() throws {
        let l = TimelineLage.schnitt(breite: breite, bildHoehe: bildHoehe)
        #expect(l.reihen == [TimelineBand(y: TimelineLage.schnittOben, hoehe: bildHoehe)])
        let lineal = try #require(l.lineal)
        #expect(lineal.ende <= TimelineLage.schnittOben)
        // Auch die kleinste Höhe der Film-Seite behält ihr Lineal.
        #expect(TimelineLage.schnitt(breite: breite, bildHoehe: 36).lineal != nil)
        #expect(TimelineLage.schnitt(breite: breite, bildHoehe: 36).reihen[0].hoehe == 36)
    }

    // MARK: Treffer

    @Test("Ein Tipp in die Mitte eines Stücks wählt es, auf eine Naht die Schnittstelle, aufs Lineal springt er")
    func tippBilder() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let y = TimelineLage.schnittOben + bildHoehe / 2
        for s in a.stuecke where s.dauerMs > 3_000 {
            let mitte = (s.filmVonMs + s.filmBisMs) / 2
            let f = finger(a, zeigerMs: mitte)
            #expect(f.tipp(x: 200, y: y) == .waehlen(.stueck(s.teilId)))
        }
        let naht = try #require(a.naehte.first)
        #expect(finger(a, zeigerMs: naht.filmMs).tipp(x: 200, y: y) == .waehlen(.schnittstelle(naht.teilId)))
        #expect(finger(a, zeigerMs: 5_000).tipp(x: 200, y: 20) == .stelle(ms: 5_000))
        // Links vom Anfang ist nichts.
        #expect(finger(a).tipp(x: 40, y: y) == .leer)
        #expect(finger(a).tipp(x: 40, y: 20) == .leer)
    }

    @Test("Unter den Bildern trifft ein Tipp die nächste Marke; ihre Fläche ist mindestens 44 breit")
    func tippMarken() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let y = TimelineLage.schnittOben + bildHoehe + 20
        let p = try #require(a.pausen.first)
        let f = finger(a, zeigerMs: p.filmMs, punkte: 200)
        let r = f.flaeche(p)
        #expect(r.breite >= 44)
        #expect(f.tipp(x: r.x + r.breite / 2, y: y) == .waehlen(.pause(teil: p.teilId, drehVonMs: p.drehVonMs)))
        for q in a.pausen { #expect(finger(a, zeigerMs: q.filmMs).flaeche(q).breite >= 44) }
    }

    @Test("Griffe gibt es nur am gewählten Stück und nur in der Bild-Zeile; ein Tipp auf den Griff ändert nichts")
    func griffe() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let s = try #require(a.stuecke.first { $0.dauerMs > 3_000 })
        let y = TimelineLage.schnittOben + bildHoehe / 2
        let f = finger(a, zeigerMs: s.filmBisMs, gewaehlt: s.teilId)
        #expect(f.kante(x: 198, y: y) == .ende)
        #expect(f.tipp(x: 198, y: y) == .griff)
        #expect(f.kante(x: 198, y: 10) == nil)
        #expect(f.kante(x: 198, y: TimelineLage.schnittOben + bildHoehe + 10) == nil)
        #expect(finger(a, zeigerMs: s.filmBisMs).kante(x: 198, y: y) == nil)
        #expect(finger(a, zeigerMs: s.filmVonMs, gewaehlt: s.teilId).kante(x: 202, y: y) == .anfang)
    }

    @Test("Stelle raus: Der nähere der zwei Griffe zählt; weiter als 22 Punkte weg schiebt der Finger")
    func rausGriffe() {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let f = finger(a, zeigerMs: 5_000)
        let y = TimelineLage.schnittOben + 10
        // 48 Punkte je Sekunde: 5,0 s steht bei 200, 5,5 s bei 224.
        #expect(f.rausGriff(x: 195, y: y, vonMs: 5_000, bisMs: 5_500) == .anfang)
        #expect(f.rausGriff(x: 220, y: y, vonMs: 5_000, bisMs: 5_500) == .ende)
        #expect(f.rausGriff(x: 170, y: y, vonMs: 5_000, bisMs: 5_500) == nil)
        #expect(f.rausGriff(x: 260, y: y, vonMs: 5_000, bisMs: 5_500) == nil)
        #expect(f.rausGriff(x: 200, y: 5, vonMs: 5_000, bisMs: 5_500) == nil)
    }

    // MARK: Fenster, Spanne, Zeiger-Fläche

    @Test("Das feste Fenster deckt immer alles Sichtbare und bleibt beim Schieben lange dasselbe")
    func fenster() {
        let l = TimelineLage.schnitt(breite: breite, bildHoehe: bildHoehe)
        let a = ausschnitt(60_000, zeigerMs: 0)
        var verschiedene: Set<Double> = []
        for schritt in 0...100 {
            let b = a.gescrollt(um: Double(schritt) * 8)
            let f = l.fenster(b)
            verschiedene.insert(f.ausschnitt.versatzPt)
            #expect(f.ausschnitt.versatzPt <= b.versatzPt)
            #expect(f.ausschnitt.versatzPt + f.ausschnitt.breitePt >= b.versatzPt + breite)
            #expect(f.lage.breite == f.ausschnitt.breitePt)
            #expect(f.lage.reihen == l.reihen)
        }
        // 800 Punkte Weg, je 200 Punkte ein neues Fenster.
        #expect(verschiedene.count <= 5)
    }

    @Test("Die geänderte Spanne ist danach zu sehen; passt sie nicht, zählt der bewegte Strich")
    func zeigtSpanne() {
        let l = TimelineLage(breite: breite, hoehe: 146, reihen: 3, mitPlan: true)
        let a = l.ganz(gesamtMs: 200_000).haltend(ms: 0, beiX: 20, punkte: 20)
        let kurz = a.zeigtSpanne(vonMs: 50_000, bisMs: 55_000, vorherVonMs: 0, vorherBisMs: 5_000, luftPt: 44)
        #expect(kurz.x(ms: 50_000) >= 43.999 && kurz.x(ms: 55_000) <= 356.001)
        // 60 s sind 1200 Punkte: Nur das Ende hat sich bewegt, also ist das Ende zu sehen.
        let ende = a.zeigtSpanne(vonMs: 0, bisMs: 60_000, vorherVonMs: 0, vorherBisMs: 5_000, luftPt: 44)
        #expect(abs(ende.x(ms: 60_000) - 356) < 0.001)
        let anfang = ende.zeigtSpanne(vonMs: 10_000, bisMs: 60_000, vorherVonMs: 0, vorherBisMs: 60_000, luftPt: 44)
        #expect(abs(anfang.x(ms: 10_000) - 44) < 0.001)
        let beide = a.zeigtSpanne(vonMs: 80_000, bisMs: 140_000, vorherVonMs: 0, vorherBisMs: 5_000, luftPt: 44)
        #expect(abs(beide.x(ms: 80_000) - 44) < 0.001)
        // Schon zu sehen: nichts bewegt sich.
        #expect(a.zeigtSpanne(vonMs: 5_000, bisMs: 10_000, vorherVonMs: 0, vorherBisMs: 5_000, luftPt: 44) == a)
    }

    @Test("Die Fläche des Zeigers für VoiceOver bleibt im Bild, auch wenn er links oder rechts draußen steht")
    func zeigerFlaeche() {
        let l = TimelineLage(breite: breite, hoehe: 146, reihen: 3, mitPlan: true)
        #expect(l.zeigerFlaeche(x: 200).x == 178)
        #expect(l.zeigerFlaeche(x: -500).x == 0)
        #expect(l.zeigerFlaeche(x: 900).x == 356)
        #expect(l.zeigerFlaeche(x: 900).breite == 44)
    }

    @Test("Am Rand: Wer einen Griff schon im Streifen anfasst, schiebt noch nichts; weiter außen läuft die Timeline, höchstens so schnell")
    func randSchub() {
        func schub(_ x: Double, start: Double) -> Double {
            SchnittAusschnitt.randSchub(fingerX: x, startX: start, breite: 400, rand: 44)
        }
        #expect(schub(200, start: 200) == 0)
        #expect(schub(390, start: 390) == 0)
        #expect(schub(395, start: 390) > 0)
        #expect(schub(380, start: 200) > 0)
        #expect(schub(20, start: 200) < 0)
        #expect(schub(10, start: 10) == 0)
        #expect(schub(400, start: 200) == SchnittAusschnitt.randSchubGroesst)
        #expect(schub(-50, start: 200) == -SchnittAusschnitt.randSchubGroesst)
    }

    @Test("Steht die Ansicht schon richtig, rückt nichts nach: gleiche Stelle und gleicher Maßstab")
    func steht() {
        let s = SchnittAusschnitt(massstab: SchnittMassstab(punkteJeSekunde: 40), zeigerMs: 12_345)
        let a = TimelineAusschnitt.mitte(s, filmMs: 60_000, breite: breite, rand: 34)
        #expect(a.steht(s))
        #expect(!a.steht(SchnittAusschnitt(massstab: s.massstab, zeigerMs: 12_400)))
        #expect(!a.steht(SchnittAusschnitt(massstab: SchnittMassstab(punkteJeSekunde: 41), zeigerMs: 12_345)))
        #expect(a.mitLuft(TimelineLage.schnittLuft).steht(s))
    }

    @Test("Höhe der Timeline und Höhe der Bilder gehören zusammen; die Bilder liegen zwischen Lineal und Marken")
    func hoehe() {
        #expect(TimelineLage.schnittBildHoehe(hoehe: 150) == 68)
        #expect(TimelineLage.schnittHoehe(bildHoehe: 68) == 150)
        let band = TimelineLage.schnitt(breite: breite, bildHoehe: 68).reihen[0]
        #expect(band.y == TimelineLage.schnittOben)
        #expect(band.hoehe == 68)
    }

    @Test("Der Zeiger gleitet im Schnitt kürzer als bei der Aufnahme")
    func gleitenKurz() {
        var g = ZeigerGleiten(ms: 0, dauer: 60)
        g.zu(50, uhr: 1_000, gleitet: true)
        #expect(g.stelle(uhr: 1_030) == 25)
        #expect(g.fertig(uhr: 1_060))
        #expect(!g.fertig(uhr: 1_059))
    }
}
