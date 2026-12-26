import Foundation
import Testing
@testable import DrehKern

@Suite("TL: Streifen im Schnitt – Treffer, Fenster, Weiterlaufen am Rand")
struct TLSchnittTests {
    private let breite = 400.0
    private let bildHoehe = 80.0

    private let oben = SchnittAufteilung.streifenAb

    /// `zeigerMs` steht in der Mitte (bei 200).
    private func ausschnitt(_ filmMs: Int, zeigerMs: Int = 0, punkte: Double = 48) -> TimelineAusschnitt {
        TimelineAusschnitt(gesamtMs: filmMs, breitePt: breite, randVorPt: breite / 2, randNachPt: breite / 2,
                           groesstPunkte: SchnittMassstab.groesst, ganzHoechstens: 0.1)
            .haltend(ms: Double(zeigerMs), beiX: breite / 2, punkte: punkte)
    }

    private func finger(_ a: SchnittAnsicht, zeigerMs: Int = 0, punkte: Double = 48, gewaehlt: Kennung? = nil) -> SchnittFinger {
        SchnittFinger(ansicht: a, lage: .streifen(breite: breite, streifen: bildHoehe),
                      ausschnitt: ausschnitt(a.film.dauerMs, zeigerMs: zeigerMs, punkte: punkte), gewaehlt: gewaehlt)
    }

    // MARK: Ausschnitt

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

    // MARK: Treffer

    @Test("Ein Tipp in die Mitte eines Stücks wählt es, auf eine Naht die Schnittstelle, aufs Lineal springt er")
    func tippBilder() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let y = oben + bildHoehe / 2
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

    @Test("Unter den Bildern trifft ein Tipp nichts: Er hebt die Wahl auf")
    func tippDarunter() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let p = try #require(a.pausen.first)
        #expect(finger(a, zeigerMs: p.filmMs, punkte: 200).tipp(x: 200, y: oben + bildHoehe + 8) == .leer)
    }

    @Test("Griffe gibt es nur am gewählten Stück und nur in der Bild-Zeile; ein Tipp auf den Griff ändert nichts")
    func griffe() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let s = try #require(a.stuecke.first { $0.dauerMs > 3_000 })
        let y = oben + bildHoehe / 2
        let f = finger(a, zeigerMs: s.filmBisMs, gewaehlt: s.teilId)
        #expect(f.kante(x: 198, y: y) == .ende)
        #expect(f.tipp(x: 198, y: y) == .griff)
        #expect(f.kante(x: 198, y: 10) == nil)
        #expect(f.kante(x: 198, y: oben + bildHoehe + 10) == nil)
        #expect(finger(a, zeigerMs: s.filmBisMs).kante(x: 198, y: y) == nil)
        #expect(finger(a, zeigerMs: s.filmVonMs, gewaehlt: s.teilId).kante(x: 202, y: y) == .anfang)
    }

    @Test("UE: Ein kurzes gewähltes Stück decken seine Griffe ganz zu; vorgelesen wird es trotzdem, wie alle Stücke im Bild")
    func kurzesStueckVorgelesen() throws {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let stelle = try #require(a.stuecke.indices.min { a.stuecke[$0].dauerMs < a.stuecke[$1].dauerMs })
        let s = a.stuecke[stelle]
        // So klein, dass das Stück schmaler ist als seine zwei Griffe innen zusammen.
        let punkte = 20_000 / Double(s.dauerMs)
        let mitte = (s.filmVonMs + s.filmBisMs) / 2
        let f = finger(a, zeigerMs: mitte, punkte: punkte, gewaehlt: s.id)
        #expect(f.flaeche(.stueck(stelle)) == nil)
        let r = try #require(f.vorleseFlaeche(stueck: stelle))
        #expect(abs(r.breite - 20) < 0.5)
        #expect(r.x < 200 && r.x + r.breite > 200)
        // Am Tippen ändert sich nichts: Dort liegen die Griffe.
        #expect(f.tipp(x: 200, y: oben + bildHoehe / 2) == .griff)
        for i in a.stuecke.indices {
            let von = f.ausschnitt.x(ms: Double(a.stuecke[i].filmVonMs))
            let bis = f.ausschnitt.x(ms: Double(a.stuecke[i].filmBisMs))
            let imBild = min(bis, breite) - max(von, 0) >= 1
            if imBild { #expect(f.vorleseFlaeche(stueck: i) != nil) }
        }
        #expect(f.vorleseFlaeche(stueck: a.stuecke.count) == nil)
        // Nicht im Bild: weit weg vom Zeiger.
        let weit = finger(a, zeigerMs: a.film.dauerMs, punkte: 400, gewaehlt: s.id)
        if stelle < a.stuecke.count - 1 { #expect(weit.vorleseFlaeche(stueck: 0) == nil) }
    }

    @Test("Stelle raus: Der nähere der zwei Griffe zählt; weiter als 22 Punkte weg schiebt der Finger")
    func rausGriffe() {
        let a = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        let f = finger(a, zeigerMs: 5_000)
        let y = oben + 10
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
        let l = TimelineLage.streifen(breite: breite, streifen: bildHoehe)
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
            TimelineAusschnitt.randSchub(fingerX: x, startX: start, breite: 400, rand: 44)
        }
        #expect(schub(200, start: 200) == 0)
        #expect(schub(390, start: 390) == 0)
        #expect(schub(395, start: 390) > 0)
        #expect(schub(380, start: 200) > 0)
        #expect(schub(20, start: 200) < 0)
        #expect(schub(10, start: 10) == 0)
        #expect(schub(400, start: 200) == TimelineAusschnitt.randSchubGroesst)
        #expect(schub(-50, start: 200) == -TimelineAusschnitt.randSchubGroesst)
    }

    @Test("Der Zeiger gleitet so lange wie vorgegeben")
    func gleitenKurz() {
        var g = ZeigerGleiten(ms: 0, dauer: 60)
        g.zu(50, uhr: 1_000, gleitet: true)
        #expect(g.stelle(uhr: 1_030) == 25)
        #expect(g.fertig(uhr: 1_060))
        #expect(!g.fertig(uhr: 1_059))
    }
}
