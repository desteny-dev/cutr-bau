import Foundation
import Testing
@testable import DrehKern

// Auftrag DA08: die große Timeline als Rechnung (Konzept DA 4.8): Breite aus Ist und Soll, Soll-Marke, Take-Zahl, Zoom um einen Punkt,
// Scroll-Grenzen, was auf der Pille steht, Mitlaufen mit 3 s Pause, Farben je Ebene (D10). Alles erfunden. Erwartete Zahlen kommen
// aus den Eingaben, aus dem Kern (PlanGliederung, GeltendeTakes) oder aus dem Code selbst (`ms(beiX:)`), nicht aus Kopf-Rechnungen.

enum DA08Bau {
    typealias B = DA05Bau

    /// Kapitel 1 (Farbe 1): Szene mit drei Abschnitten, dann eine Handlung; Kapitel 2 (Farbe 2): eine Handlung.
    struct Welt {
        var plan: Plan
        var szeneA: Teil
        var abschnitte: [Kennung]
        var szeneB: Teil
        var szeneC: Teil
        var gliederung: PlanGliederung
    }

    static func welt() -> Welt {
        let a = B.szene(saetze: 3, abschnitte: true)
        let b = PlanBau.handlung("Zwei", sekunden: 30)
        let c = PlanBau.handlung("Drei", sekunden: 20)
        let plan = PlanBau.plan([
            PlanBau.abschnitt("Eins", farbe: 1, ziel: 60, [a, b]),
            PlanBau.abschnitt("Zwei", farbe: 2, ziel: 20, [c]),
        ])
        return Welt(
            plan: plan, szeneA: a, abschnitte: PlanGliederung.gueltigeAbschnitte(von: a).map { $0.id }, szeneB: b, szeneC: c,
            gliederung: PlanGliederung.bauen(plan: plan, tempo: nil))
    }

    /// Ein Plan, in dem jede Szene Abschnitte hat (alle drei Reihen überall).
    static func dreiReihenPlan() -> Plan {
        PlanBau.plan([
            PlanBau.abschnitt("Eins", farbe: 1, ziel: 60, [B.szene(saetze: 3, abschnitte: true), B.szene(saetze: 2, abschnitte: true)]),
            PlanBau.abschnitt("Zwei", farbe: 3, ziel: 60, [B.szene(saetze: 4, abschnitte: true)]),
        ])
    }

    static func nahe(_ a: Double, _ b: Double, _ toleranz: Double = 1e-6) -> Bool { abs(a - b) <= toleranz }
}

@Suite("DA08: die große Timeline")
struct DA08Tests {
    typealias B = DA05Bau
    typealias W = DA08Bau

    // MARK: Breite: Ist oder Soll

    @Test("Gedreht: die Breite ist das, was gedreht wurde; offen: das Soll. Die Reihen schließen ohne Lücke")
    func breiteAusIstOderSoll() {
        let w = W.welt()
        let d = B.dreh(ende: 80_000, takes: [
            B.ganzerTake(Kennung(), w.abschnitte[0], 0, 12_000),
            B.ungeteilterTake(Kennung(), w.szeneB.id, 20_000, 70_000),
        ])
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d])
        let u = GeltendeTakes.uebersicht(plan: w.plan, tempo: nil, drehs: [d])
        let blatt = w.gliederung.abschnitte
        #expect(tl.pille(w.abschnitte[0])?.breiteMs == 12_000)
        #expect(tl.pille(w.szeneB.id)?.breiteMs == 50_000)
        #expect(tl.pille(w.abschnitte[1])?.breiteMs == blatt[1].dauerMs)
        #expect(tl.pille(w.abschnitte[2])?.breiteMs == blatt[2].dauerMs)
        #expect(tl.pille(w.szeneC.id)?.breiteMs == w.gliederung.szenen[2].dauerMs)
        // Die Achse ist die Summe der kleinsten Bereiche aus der Übersicht.
        let summe = u.bereiche.reduce(0) { $0 + $1.istMs }
        #expect(tl.gesamtMs == summe)
        #expect(tl.reihen.map { $0.ebene } == [.kapitel, .szene, .abschnitt])
        for reihe in tl.reihen.prefix(2) {
            #expect(reihe.pillen.first?.vonMs == 0)
            #expect(reihe.pillen.last?.bisMs == tl.gesamtMs)
            for i in reihe.pillen.indices.dropFirst() { #expect(reihe.pillen[i].vonMs == reihe.pillen[i - 1].bisMs) }
        }
        // Eine Szene mit Abschnitten ist so breit wie ihre Abschnitte zusammen, ein Kapitel wie seine Szenen.
        let abschnittSumme = w.abschnitte.reduce(0) { $0 + (tl.pille($1)?.breiteMs ?? -1) }
        #expect(tl.pille(w.szeneA.id)?.breiteMs == abschnittSumme)
        let k1 = tl.pille(w.plan.abschnitte[0].id)?.breiteMs
        let szenen1 = (tl.pille(w.szeneA.id)?.breiteMs ?? -1) + (tl.pille(w.szeneB.id)?.breiteMs ?? -1)
        #expect(k1 == szenen1)
    }

    @Test("Ohne Dreh ist die Achse das Soll; gedrehte Takes verschieben die Stellen dahinter")
    func offenIstSoll() {
        let w = W.welt()
        let leer = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [])
        #expect(leer.gesamtMs == leer.sollGesamtMs)
        for p in leer.pillen {
            #expect(p.breiteMs == p.sollMs)
            #expect(!p.gedreht)
            #expect(!p.zeigtSollMarke)
        }
        let d = B.dreh(ende: 70_000, takes: [B.ungeteilterTake(Kennung(), w.szeneB.id, 0, 50_000)])
        let mit = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d])
        let vorher = leer.pille(w.szeneC.id)?.vonMs ?? -1
        let nachher = mit.pille(w.szeneC.id)?.vonMs ?? -1
        let sollB = leer.pille(w.szeneB.id)?.breiteMs ?? 0
        #expect(nachher - vorher == 50_000 - sollB)
        #expect(mit.pille(w.szeneC.id)?.breiteMs == leer.pille(w.szeneC.id)?.breiteMs)
    }

    @Test("Ein Plan ohne Abschnitte hat nur zwei Reihen; leere Kapitel haben keine Pille")
    func ohneAbschnitte() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("Eins", ziel: 30, [PlanBau.handlung("A", sekunden: 30)]),
            PlanBau.abschnitt("Leer", farbe: 2, ziel: 10, []),
        ])
        let tl = GrosseTimeline.bauen(plan: plan, tempo: nil, drehs: [])
        #expect(tl.reihen.map { $0.ebene } == [.kapitel, .szene])
        #expect(tl.reihen[0].pillen.count == 1)
        let w = W.welt()
        let leer = GrosseTimeline.bauen(plan: PlanBau.plan([]), tempo: nil, drehs: [])
        #expect(leer.reihen.isEmpty)
        #expect(leer.gesamtMs == 0)
        #expect(leer.bereichAm(ms: 0) == nil)
        #expect(leer.aktiv(bei: 0).isEmpty)
        _ = w
    }

    // MARK: Soll-Marke

    @Test("Soll-Marke: Anfang der Pille plus Soll; sichtbar ab einer halben Sekunde Abweichung (wie „± 0“)")
    func sollMarke() {
        let w = W.welt()
        let soll = w.gliederung.szenen[1].dauerMs
        func marke(_ gedrehtMs: Int) -> GrossePille? {
            let d = B.dreh(ende: 100_000, takes: [B.ungeteilterTake(Kennung(), w.szeneB.id, 0, gedrehtMs)])
            return GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d]).pille(w.szeneB.id)
        }
        let zuLang = marke(soll + 5_000)
        #expect(zuLang?.sollEndeMs == (zuLang?.vonMs ?? -1) + soll)
        #expect((zuLang?.sollEndeMs ?? 0) < (zuLang?.bisMs ?? 0))
        #expect(zuLang?.zeigtSollMarke == true)
        #expect(zuLang?.abweichungText == "+0:05")
        let zuKurz = marke(soll - 5_000)
        #expect((zuKurz?.sollEndeMs ?? 0) > (zuKurz?.bisMs ?? 0))
        #expect(zuKurz?.zeigtSollMarke == true)
        let genau = marke(soll)
        #expect(genau?.sollEndeMs == genau?.bisMs)
        #expect(genau?.zeigtSollMarke == false)
        // Wie `DauerText.abweichung`: 499 ms zeigen „± 0“ und keine Marke, 500 ms „+0:01“ und eine Marke.
        let fast = marke(soll + 499)
        #expect(fast?.abweichungText == "± 0")
        #expect(fast?.zeigtSollMarke == false)
        let gerade = marke(soll + 500)
        #expect(gerade?.abweichungText == "+0:01")
        #expect(gerade?.zeigtSollMarke == true)
    }

    @Test("Soll-Marke eines Kapitels: sein Anfang plus das Soll seiner kleinsten Bereiche; Ende minus Abweichung gilt für kleinste Bereiche")
    func sollMarkeGrosserBereich() {
        let w = W.welt()
        let d = B.dreh(ende: 100_000, takes: [
            B.ganzerTake(Kennung(), w.abschnitte[0], 0, 12_000),
            B.ungeteilterTake(Kennung(), w.szeneB.id, 20_000, 70_000),
        ])
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d])
        let u = GeltendeTakes.uebersicht(plan: w.plan, tempo: nil, drehs: [d])
        for p in tl.pillen {
            let sollDerBlaetter = p.bereiche.reduce(0) { $0 + (u.bereich($1)?.sollMs ?? 0) }
            #expect(p.sollEndeMs == p.vonMs + sollDerBlaetter)
            if p.bereiche.count == 1 { #expect(p.sollEndeMs == p.bisMs - p.abweichungMs) }
        }
        // Ein Kapitel, in dem eine Szene länger und eine kürzer wurde, hat seine Marke vor dem Ende, wenn die Summe länger wurde.
        let k1 = tl.pille(w.plan.abschnitte[0].id)
        let szeneBMarke = tl.pille(w.szeneB.id)
        #expect(k1?.zeigtSollMarke == ((k1?.sollEndeMs ?? 0) != (k1?.bisMs ?? 0) && abs((k1?.sollEndeMs ?? 0) - (k1?.bisMs ?? 0)) >= 500))
        #expect(szeneBMarke?.gedreht == true)
    }

    // MARK: Take-Zahl

    @Test("Take-Zahl: ein kleinster Bereich zählt seine Takes; offen ist 0")
    func takeZahlKleinsterBereich() {
        let w = W.welt()
        let d = B.dreh(ende: 60_000, takes: [
            B.ganzerTake(Kennung(), w.abschnitte[0], 0, 10_000),
            B.ganzerTake(Kennung(), w.abschnitte[0], 20_000, 30_000),
        ])
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d])
        #expect(tl.pille(w.abschnitte[0])?.takes == 2)
        #expect(tl.pille(w.abschnitte[1])?.takes == 0)
        #expect(tl.pille(w.szeneC.id)?.takes == 0)
    }

    @Test("Take-Zahl: a b c in einem Zug, dann zweimal a → Szene und Kapitel 3 Takes, Abschnitt a 3, b und c je 1")
    func takeZahlGruppen() {
        let b = DA05Tests.beispiel24()
        let d = B.dreh(id: b.dreh, ende: 65_000, takes: b.ereignisse)
        let tl = GrosseTimeline.bauen(plan: b.plan, tempo: nil, drehs: [d])
        let erwartet = GeltendeTakes.gruppen(plan: b.plan, drehs: [d], bereichId: b.szene.id).count
        #expect(erwartet == 3)
        #expect(tl.pille(b.szene.id)?.takes == erwartet)
        #expect(tl.pille(b.plan.abschnitte[0].id)?.takes == erwartet)
        #expect(tl.pille(b.ids[0])?.takes == 3)
        #expect(tl.pille(b.ids[1])?.takes == 1)
        #expect(tl.pille(b.ids[2])?.takes == 1)
    }

    @Test("Take-Zahl: a b c nur in einem Zug → Szene 1 Take (nicht 3), jeder Abschnitt 1")
    func takeZahlEinZug() {
        let b = DA05Tests.beispiel24()
        let d = B.dreh(id: b.dreh, ende: 35_000, takes: Array(b.ereignisse.prefix(3)))
        let tl = GrosseTimeline.bauen(plan: b.plan, tempo: nil, drehs: [d])
        #expect(tl.pille(b.szene.id)?.takes == 1)
        #expect(tl.pille(b.plan.abschnitte[0].id)?.takes == 1)
        for id in b.ids { #expect(tl.pille(id)?.takes == 1) }
    }

    // MARK: Zoom um einen Punkt

    @Test("Zoom: die Stelle unter den Fingern bleibt stehen (ms vor und nach gleich), auch aus gescrollter Ansicht")
    func zoomUmPunkt() {
        let start = TimelineAusschnitt(gesamtMs: 600_000, breitePt: 400)
        // Erst heranzoomen, dann scrollen, dann um eine andere Stelle weiter zoomen.
        let eins = start.gezoomt(faktor: 3, fokusPt: 100)
        #expect(W.nahe(eins.ms(beiX: 100), start.ms(beiX: 100), 1e-6 * 600_000))
        let zwei = eins.gescrollt(um: 150)
        for fokus in [0.0, 100, 200, 399] {
            for faktor in [1.5, 0.8, 2.0] {
                let neu = zwei.gezoomt(faktor: faktor, fokusPt: fokus)
                let kannHalten = neu.versatzPt > 0 && neu.versatzPt < neu.maxVersatzPt
                    && neu.punkteJeSekunde > neu.minPunkte && neu.punkteJeSekunde < neu.maxPunkte
                if kannHalten { #expect(W.nahe(neu.ms(beiX: fokus), zwei.ms(beiX: fokus), 1e-6 * 600_000)) }
                let zurueck = neu.versatzPt >= 0 && neu.versatzPt <= neu.maxVersatzPt
                #expect(zurueck)
            }
        }
        // Mindestens eine der Proben oben wurde nicht geklemmt (sonst prüft die Schleife nichts).
        let probe = zwei.gezoomt(faktor: 1.5, fokusPt: 200)
        #expect(probe.versatzPt > 0 && probe.versatzPt < probe.maxVersatzPt)
        #expect(W.nahe(probe.ms(beiX: 200), zwei.ms(beiX: 200), 1e-6 * 600_000))
        // Der Faktor gilt: 3-fach größer heißt 3-fache Punkte je Sekunde.
        #expect(W.nahe(eins.punkteJeSekunde, start.punkteJeSekunde * 3))
    }

    @Test("Zoom: ganz heraus passt das Video in die Breite, ganz heran sind es 60 Punkte je Sekunde; weiter geht nicht")
    func zoomGrenzen() {
        let start = TimelineAusschnitt(gesamtMs: 120_000, breitePt: 400)
        #expect(W.nahe(start.inhaltPt, 400))
        #expect(start.versatzPt == 0)
        #expect(start.maxVersatzPt == 0)
        let heran = start.gezoomt(faktor: 1000, fokusPt: 200)
        #expect(heran.punkteJeSekunde == TimelineMass.punkteJeSekundeMax)
        #expect(heran.punkteJeSekunde == 60)
        let hinaus = heran.gezoomt(faktor: 0.0001, fokusPt: 200)
        #expect(W.nahe(hinaus.punkteJeSekunde, start.punkteJeSekunde))
        #expect(hinaus.versatzPt == 0)
        // Ungültige Faktoren ändern nichts.
        #expect(start.gezoomt(faktor: 0, fokusPt: 10) == start)
        #expect(start.gezoomt(faktor: -2, fokusPt: 10) == start)
        #expect(start.gezoomt(faktor: .nan, fokusPt: 10) == start)
        // Ein Fokus außerhalb der Breite wird an den Rand gelegt, nichts bricht.
        let weit = start.gezoomt(faktor: 2, fokusPt: 9_999)
        #expect(weit.versatzPt <= weit.maxVersatzPt)
    }

    @Test("Zoom: ein kürzeres Video als die Breite hat nichts zu zoomen; eine leere Achse bricht nicht")
    func zoomKurzUndLeer() {
        let kurz = TimelineAusschnitt(gesamtMs: 3_000, breitePt: 400)
        #expect(kurz.minPunkte > TimelineMass.punkteJeSekundeMax)
        #expect(kurz.minPunkte == kurz.maxPunkte)
        #expect(kurz.gezoomt(faktor: 5, fokusPt: 100) == kurz)
        #expect(kurz.gezoomt(faktor: 0.2, fokusPt: 100) == kurz)
        #expect(kurz.gescrollt(um: 50) == kurz)
        let leer = TimelineAusschnitt(gesamtMs: 0, breitePt: 400)
        #expect(leer.punkteJeSekunde == 60)
        #expect(leer.inhaltPt == 0)
        #expect(leer.gescrollt(um: 50) == leer)
        #expect(leer.gezoomt(faktor: 2, fokusPt: 10).versatzPt == 0)
        let ohneBreite = TimelineAusschnitt(gesamtMs: 120_000, breitePt: 0)
        #expect(ohneBreite.gezoomt(faktor: 2, fokusPt: 0).versatzPt >= 0)
        #expect(ohneBreite.gefuellt(vonMs: 0, bisMs: 1_000) == ohneBreite)
    }

    // MARK: Scroll-Grenzen

    @Test("Scrollen: nie vor den Anfang, nie hinter das Ende; ganz herausgezoomt gibt es nichts zu scrollen")
    func scrollGrenzen() {
        let start = TimelineAusschnitt(gesamtMs: 120_000, breitePt: 400)
        #expect(start.gescrollt(um: 200).versatzPt == 0)
        let heran = start.gezoomt(faktor: 1000, fokusPt: 0)
        #expect(heran.versatzPt == 0)
        #expect(heran.gescrollt(um: -50).versatzPt == 0)
        let ende = heran.gescrollt(um: 1_000_000)
        #expect(ende.versatzPt == heran.maxVersatzPt)
        #expect(W.nahe(ende.sichtbarBisMs, 120_000, 1e-6 * 120_000))
        #expect(W.nahe(heran.inhaltPt, 120 * 60))
        let mitte = heran.gescrollt(um: 300)
        #expect(W.nahe(mitte.versatzPt, 300))
        #expect(mitte.gescrollt(um: -100).versatzPt < mitte.versatzPt)
        #expect(mitte.gescrollt(um: -1_000_000).versatzPt == 0)
        // Beim Herauszoomen am Ende bleibt der Versatz im erlaubten Bereich.
        let zurueck = ende.gezoomt(faktor: 0.5, fokusPt: 400)
        #expect(zurueck.versatzPt <= zurueck.maxVersatzPt)
        #expect(zurueck.versatzPt >= 0)
    }

    @Test("Doppeltipp: der Bereich füllt die Breite; ist er zu kurz für den größten Zoom, steht er in der Mitte")
    func doppeltipp() {
        let start = TimelineAusschnitt(gesamtMs: 600_000, breitePt: 400)
        let a = start.gefuellt(vonMs: 200_000, bisMs: 230_000)
        #expect(W.nahe(a.sichtbarVonMs, 200_000, 1e-6 * 600_000))
        #expect(W.nahe(a.sichtbarBisMs, 230_000, 1e-6 * 600_000))
        let kurz = start.gefuellt(vonMs: 300_000, bisMs: 301_000)
        #expect(kurz.punkteJeSekunde == TimelineMass.punkteJeSekundeMax)
        let mitte = kurz.x(ms: 300_500)
        #expect(W.nahe(mitte, 200, 1e-6 * 400))
        // Am Anfang klemmt der Versatz bei 0; der Bereich liegt dann links.
        let anfang = start.gefuellt(vonMs: 0, bisMs: 1_000)
        #expect(anfang.versatzPt == 0)
        // Ein Bereich ohne Länge ändert nichts.
        #expect(start.gefuellt(vonMs: 5_000, bisMs: 5_000) == start)
        // Der ganze Bereich ist das ganze Video.
        let alles = a.gefuellt(vonMs: 0, bisMs: 600_000)
        #expect(W.nahe(alles.punkteJeSekunde, start.punkteJeSekunde))
        #expect(alles.versatzPt == 0)
    }

    @Test("Wechselt Länge oder Breite (ein Take wächst, das Gerät dreht), bleibt der Zoom, wo er erlaubt ist; wer ganz heraus war, bleibt es")
    func angepasst() {
        let ganz = TimelineAusschnitt(gesamtMs: 100_000, breitePt: 400)
        let laenger = ganz.angepasst(gesamtMs: 130_000, breitePt: 400)
        #expect(W.nahe(laenger.punkteJeSekunde, laenger.minPunkte))
        let heran = ganz.gezoomt(faktor: 8, fokusPt: 200).gescrollt(um: 500)
        let wachsen = heran.angepasst(gesamtMs: 130_000, breitePt: 400)
        #expect(W.nahe(wachsen.punkteJeSekunde, heran.punkteJeSekunde))
        #expect(wachsen.versatzPt == heran.versatzPt)
        let schmal = heran.angepasst(gesamtMs: 10_000, breitePt: 400)
        #expect(schmal.versatzPt <= schmal.maxVersatzPt)
        #expect(schmal.punkteJeSekunde >= schmal.minPunkte)
    }

    // MARK: Was auf der Pille steht

    @Test("Pille: schmal nichts, dann die Nummer, dann der Name, dann der Name mit Take-Zahl; mit mehr Breite nie weniger")
    func pillenInhaltStufen() {
        let name = "Abschnitt 2"
        #expect(PillenInhalt.fuer(breitePt: 0, nummer: "2", name: name, takes: 3) == .leer)
        #expect(PillenInhalt.fuer(breitePt: PillenInhalt.brauchtPt(zeichen: 1) - 0.1, nummer: "2", name: name, takes: 3) == .leer)
        #expect(PillenInhalt.fuer(breitePt: PillenInhalt.brauchtPt(zeichen: 1), nummer: "2", name: name, takes: 3) == .nummer("2"))
        #expect(PillenInhalt.fuer(breitePt: PillenInhalt.brauchtPt(zeichen: name.count) - 0.1, nummer: "2", name: name, takes: 3) == .nummer("2"))
        #expect(PillenInhalt.fuer(breitePt: PillenInhalt.brauchtPt(zeichen: name.count), nummer: "2", name: name, takes: 3) == .name(name))
        let mitTakes = PillenInhalt.brauchtPt(zeichen: name.count + 2)
        #expect(PillenInhalt.fuer(breitePt: mitTakes - 0.1, nummer: "2", name: name, takes: 3) == .name(name))
        #expect(PillenInhalt.fuer(breitePt: mitTakes, nummer: "2", name: name, takes: 3) == .nameMitTakes(name, 3))
        // Eine zweistellige Take-Zahl braucht ein Zeichen mehr.
        let mitZweistellig = PillenInhalt.brauchtPt(zeichen: name.count + 3)
        #expect(PillenInhalt.fuer(breitePt: mitZweistellig - 0.1, nummer: "2", name: name, takes: 12) == .name(name))
        #expect(PillenInhalt.fuer(breitePt: mitZweistellig, nummer: "2", name: name, takes: 12) == .nameMitTakes(name, 12))
        // Ohne Take keine Take-Zahl, auch bei sehr viel Platz.
        #expect(PillenInhalt.fuer(breitePt: 10_000, nummer: "2", name: name, takes: 0) == .name(name))
        // Monoton: Schritt für Schritt breiter, die Stufe fällt nie.
        var letzte = 0
        var sprung = 0
        for pt in stride(from: 0.0, through: 600.0, by: 0.5) {
            let stufe = PillenInhalt.fuer(breitePt: pt, nummer: "2", name: name, takes: 3).stufe
            #expect(stufe >= letzte)
            if stufe > letzte { sprung += 1 }
            letzte = stufe
        }
        #expect(sprung == 3)
    }

    @Test("Pille: ganz herausgezoomt zeigt keine Pille einen Namen, der nicht hineinpasst; ganz herangezoomt zeigen sie mehr")
    func pillenInhaltBeiZoom() {
        let w = W.welt()
        // Ein langes Video: Kapitel 1 ist weit über eine Stunde, die kleinen Bereiche sind im Kleinen schmal.
        let d = B.dreh(ende: 2_300_000, takes: [
            B.ganzerTake(Kennung(), w.abschnitte[0], 0, 2_000_000),
            B.ungeteilterTake(Kennung(), w.szeneB.id, 2_100_000, 2_200_000),
        ])
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d])
        let fern = TimelineAusschnitt(gesamtMs: tl.gesamtMs, breitePt: 360)
        let nah = fern.gezoomt(faktor: 10_000, fokusPt: 0)
        var nahMehr = 0
        for p in tl.pillen {
            let breiteFern = fern.breite(vonMs: p.vonMs, bisMs: p.bisMs)
            let breiteNah = nah.breite(vonMs: p.vonMs, bisMs: p.bisMs)
            let inhaltFern = p.inhalt(breitePt: breiteFern)
            let inhaltNah = p.inhalt(breitePt: breiteNah)
            if case .name = inhaltFern { #expect(breiteFern >= PillenInhalt.brauchtPt(zeichen: p.name.count)) }
            if case .nameMitTakes = inhaltFern { #expect(breiteFern >= PillenInhalt.brauchtPt(zeichen: p.name.count + 2)) }
            #expect(inhaltNah.stufe >= inhaltFern.stufe)
            if inhaltNah.stufe > inhaltFern.stufe { nahMehr += 1 }
        }
        #expect(nahMehr > 0)
        // Die schmalste Pille ganz heraus: nur Nummer oder nichts.
        let schmal = tl.pillen.min { $0.breiteMs < $1.breiteMs }
        let schmalFern = schmal.map { $0.inhalt(breitePt: fern.breite(vonMs: $0.vonMs, bisMs: $0.bisMs)).stufe } ?? 99
        #expect(schmalFern <= 1)
        // Ganz heran zeigt die breiteste Pille ihren Namen, die gedrehte mit ihrer Take-Zahl.
        let a0 = tl.pille(w.abschnitte[0])
        let inhalt = a0.map { $0.inhalt(breitePt: nah.breite(vonMs: $0.vonMs, bisMs: $0.bisMs)) }
        #expect(inhalt == .nameMitTakes(a0?.name ?? "", 1))
    }

    @Test("Pille: die Nummer ist die Nummer der Ebene, der Name der eingegebene")
    func pillenNameUndNummer() {
        let w = W.welt()
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [])
        #expect(tl.pille(w.plan.abschnitte[0].id)?.name == "Eins")
        #expect(tl.pille(w.plan.abschnitte[1].id)?.nummer == "2")
        #expect(tl.pille(w.szeneC.id)?.nummer == "3")
        #expect(tl.pille(w.abschnitte[1])?.nummer == "2")
        #expect(tl.pille(w.abschnitte[1])?.name == "Abschnitt 2")
        let p = tl.pille(w.abschnitte[1])
        #expect(p?.inhalt(breitePt: 20) == .nummer("2"))
    }

    // MARK: drei Reihen bei jedem Zoom

    @Test("In einem Plan, in dem jede Szene Abschnitte hat, sind bei jedem Zoom und an jeder Stelle alle drei Reihen sichtbar")
    func dreiReihenImmer() {
        let tl = GrosseTimeline.bauen(plan: W.dreiReihenPlan(), tempo: nil, drehs: [])
        #expect(tl.reihen.map { $0.ebene } == [.kapitel, .szene, .abschnitt])
        let fern = TimelineAusschnitt(gesamtMs: tl.gesamtMs, breitePt: 390)
        var ausschnitte = [fern]
        for faktor in [1.5, 4.0, 20.0, 1_000.0] {
            let z = fern.gezoomt(faktor: faktor, fokusPt: 195)
            ausschnitte.append(z)
            ausschnitte.append(z.gescrollt(um: -1_000_000))
            ausschnitte.append(z.gescrollt(um: 1_000_000))
            ausschnitte.append(z.gescrollt(um: z.maxVersatzPt / 2))
        }
        for a in ausschnitte {
            for reihe in tl.reihen { #expect(!reihe.sichtbar(in: a).isEmpty) }
        }
        // Und die Stellen der Pillen liegen in jeder Reihe lückenlos, auch für die Abschnitte.
        for reihe in tl.reihen {
            #expect(reihe.pillen.first?.vonMs == 0)
            #expect(reihe.pillen.last?.bisMs == tl.gesamtMs)
        }
    }

    @Test("Sichtbar sind nur die Pillen, die in den Ausschnitt reichen")
    func sichtbarFiltert() {
        let tl = GrosseTimeline.bauen(plan: W.dreiReihenPlan(), tempo: nil, drehs: [])
        let fern = TimelineAusschnitt(gesamtMs: tl.gesamtMs, breitePt: 390)
        let nah = fern.gezoomt(faktor: 1_000, fokusPt: 0)
        let reihe = tl.reihen[2]
        #expect(reihe.sichtbar(in: fern).count == reihe.pillen.count)
        #expect(reihe.sichtbar(in: nah).count < reihe.pillen.count)
        for p in reihe.sichtbar(in: nah) { #expect(Double(p.vonMs) < nah.sichtbarBisMs) }
    }

    // MARK: Mitlaufen

    @Test("Mitlaufen: nach 3 s ohne Berührung (2999 ms noch nicht, 3000 ms ja), nie bei Berührung, nie ohne Aufnahme")
    func mitlaufDreiSekunden() {
        var m = TimelineMitlauf()
        // Nie berührt: es läuft sofort mit.
        #expect(m.folgt(jetztMs: 0, aufnahmeLaeuft: true))
        #expect(!m.folgt(jetztMs: 0, aufnahmeLaeuft: false))
        m.beruehrungBeginnt()
        #expect(!m.folgt(jetztMs: 1_000_000, aufnahmeLaeuft: true))
        m.beruehrungEndet(jetztMs: 10_000)
        #expect(!m.folgt(jetztMs: 10_000, aufnahmeLaeuft: true))
        #expect(!m.folgt(jetztMs: 12_999, aufnahmeLaeuft: true))
        #expect(m.folgt(jetztMs: 13_000, aufnahmeLaeuft: true))
        #expect(m.folgt(jetztMs: 99_000, aufnahmeLaeuft: true))
        #expect(!m.folgt(jetztMs: 13_000, aufnahmeLaeuft: false))
        // Eine neue Berührung vor Ablauf hält die Uhr an und beginnt nach dem Loslassen von vorn.
        m.beruehrungBeginnt()
        #expect(!m.folgt(jetztMs: 13_001, aufnahmeLaeuft: true))
        m.beruehrungEndet(jetztMs: 20_000)
        #expect(!m.folgt(jetztMs: 22_999, aufnahmeLaeuft: true))
        #expect(m.folgt(jetztMs: 23_000, aufnahmeLaeuft: true))
        #expect(TimelineMass.mitlaufPauseMs == 3_000)
        // Ein neuer Dreh beginnt: sofort wieder mit.
        m.beruehrungEndet(jetztMs: 30_000)
        m.zuruecksetzen()
        #expect(m.folgt(jetztMs: 30_001, aufnahmeLaeuft: true))
    }

    @Test("Mitlaufen: der Zeiger steht in der Mitte, die Ansicht klemmt an Anfang und Ende; beim Schauen bleibt sie, wie der Nutzer sie hat")
    func mitlaufAusschnitt() {
        let fern = TimelineAusschnitt(gesamtMs: 600_000, breitePt: 400)
        let heran = fern.gezoomt(faktor: 10, fokusPt: 0)
        var m = TimelineMitlauf()
        let mitte = m.ausschnitt(heran, zeigerMs: 300_000, jetztMs: 5_000, aufnahmeLaeuft: true)
        #expect(W.nahe(mitte.x(ms: 300_000), 400 * TimelineMass.mitlaufZeigerAnteil, 1e-6 * 400))
        let anfang = m.ausschnitt(heran, zeigerMs: 1_000, jetztMs: 5_000, aufnahmeLaeuft: true)
        #expect(anfang.versatzPt == 0)
        let ende = m.ausschnitt(heran, zeigerMs: 599_000, jetztMs: 5_000, aufnahmeLaeuft: true)
        #expect(ende.versatzPt == heran.maxVersatzPt)
        // Der Zoom ändert das Mitlaufen nicht.
        #expect(mitte.punkteJeSekunde == heran.punkteJeSekunde)
        // Berührt: unverändert. Nach 2999 ms: unverändert. Nach 3000 ms: wieder mit.
        let weg = heran.gescrollt(um: 700)
        m.beruehrungBeginnt()
        #expect(m.ausschnitt(weg, zeigerMs: 300_000, jetztMs: 6_000, aufnahmeLaeuft: true) == weg)
        m.beruehrungEndet(jetztMs: 6_000)
        #expect(m.ausschnitt(weg, zeigerMs: 300_000, jetztMs: 8_999, aufnahmeLaeuft: true) == weg)
        let zurueck = m.ausschnitt(weg, zeigerMs: 300_000, jetztMs: 9_000, aufnahmeLaeuft: true)
        #expect(W.nahe(zurueck.x(ms: 300_000), 200, 1e-6 * 400))
        // Ohne Aufnahme oder ohne Zeiger bleibt alles, wie es ist.
        #expect(m.ausschnitt(weg, zeigerMs: 300_000, jetztMs: 99_000, aufnahmeLaeuft: false) == weg)
        #expect(m.ausschnitt(weg, zeigerMs: nil, jetztMs: 99_000, aufnahmeLaeuft: true) == weg)
    }

    @Test("Laufender Take: er verbreitert seinen Bereich, wenn er länger ist als das Ist, und gibt den Zeiger her")
    func laufenderTake() {
        let w = W.welt()
        let ohne = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [])
        let soll = ohne.pille(w.abschnitte[1])?.breiteMs ?? 0
        // Kürzer als das Soll: die Breite bleibt, der Zeiger steht im Bereich.
        let kurz = MitlaufTake(bereichId: w.abschnitte[1], dauerMs: 1_000)
        let tlKurz = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [], laufend: kurz)
        #expect(tlKurz.gesamtMs == ohne.gesamtMs)
        let von = tlKurz.pille(w.abschnitte[1])?.vonMs ?? -1
        #expect(tlKurz.zeigerMs(laufend: kurz) == von + 1_000)
        #expect(tlKurz.bereichAm(ms: von + 1_000) == w.abschnitte[1])
        // Länger: der Bereich wächst, alles dahinter rückt.
        let lang = MitlaufTake(bereichId: w.abschnitte[1], dauerMs: soll + 7_000)
        let tlLang = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [], laufend: lang)
        #expect(tlLang.pille(w.abschnitte[1])?.breiteMs == soll + 7_000)
        #expect(tlLang.gesamtMs == ohne.gesamtMs + 7_000)
        #expect(tlLang.zeigerMs(laufend: lang) == (tlLang.pille(w.abschnitte[1])?.bisMs ?? -1))
        #expect(tlLang.pille(w.szeneA.id)?.breiteMs == (ohne.pille(w.szeneA.id)?.breiteMs ?? 0) + 7_000)
        // Einen Bereich, den es nicht gibt, kennt der Zeiger nicht; eine negative Dauer zählt als 0.
        #expect(tlLang.zeigerMs(laufend: MitlaufTake(bereichId: Kennung(), dauerMs: 5)) == nil)
        #expect(MitlaufTake(bereichId: w.abschnitte[1], dauerMs: -5).dauerMs == 0)
    }

    @Test("Aktiv: der Bereich am Zeiger und alles, was ihn enthält")
    func aktivAmZeiger() {
        let w = W.welt()
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [])
        let a1 = tl.pille(w.abschnitte[1])
        let mitte = ((a1?.vonMs ?? 0) + (a1?.bisMs ?? 0)) / 2
        #expect(tl.aktiv(bei: mitte) == [w.abschnitte[1], w.szeneA.id, w.plan.abschnitte[0].id])
        let c = tl.pille(w.szeneC.id)
        #expect(tl.aktiv(bei: (c?.vonMs ?? 0) + 1) == [w.szeneC.id, w.plan.abschnitte[1].id])
        // Vor dem Anfang der erste, hinter dem Ende der letzte Bereich.
        #expect(tl.aktiv(bei: -5).contains(w.abschnitte[0]))
        #expect(tl.aktiv(bei: tl.gesamtMs + 100_000).contains(w.szeneC.id))
    }

    // MARK: Farben aus D10

    @Test("Farben: Ton und Rand wie im Kapitel, die Füllung je Ebene aus der Farbfamilie (kräftig → zart); keine neuen Farbwerte")
    func farbenAusD10() {
        let w = W.welt()
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [])
        for p in tl.pillen {
            #expect(p.stil == EbenenFarbe.stil(p.ebene, fassung: EbenenFarbe.gewaehlt))
        }
        let k = tl.reihen[0].pillen[0].stil.fuellProzent
        let s = tl.reihen[1].pillen[0].stil.fuellProzent
        let a = tl.reihen[2].pillen[0].stil.fuellProzent
        #expect(k == EbenenFarbe.familieProzent[0])
        #expect(s == EbenenFarbe.familieProzent[1])
        #expect(a == EbenenFarbe.familieProzent[2])
        #expect(k > s)
        #expect(s > a)
        // Der Ton ist der des Kapitels, in dem die Pille liegt.
        #expect(tl.pille(w.plan.abschnitte[0].id)?.farbe == 1)
        #expect(tl.pille(w.szeneA.id)?.farbe == 1)
        #expect(tl.pille(w.abschnitte[2])?.farbe == 1)
        #expect(tl.pille(w.szeneB.id)?.farbe == 1)
        #expect(tl.pille(w.plan.abschnitte[1].id)?.farbe == 2)
        #expect(tl.pille(w.szeneC.id)?.farbe == 2)
    }

    @Test("Stand: der Rand der Pille ist der Stand aus der Übersicht (offen, in Arbeit, fertig)")
    func standAlsRand() {
        let w = W.welt()
        let d = B.dreh(ende: 100_000, takes: [B.ungeteilterTake(Kennung(), w.szeneB.id, 0, 30_000)])
        let u = GeltendeTakes.uebersicht(plan: w.plan, tempo: nil, drehs: [d])
        let tl = GrosseTimeline.bauen(plan: w.plan, tempo: nil, drehs: [d])
        for p in tl.pillen { #expect(p.stand == u.knoten(p.id)?.stand) }
        #expect(tl.pille(w.szeneB.id)?.stand == .fertig)
        #expect(tl.pille(w.szeneC.id)?.stand == .offen)
        #expect(tl.pille(w.plan.abschnitte[0].id)?.stand == .inArbeit)
    }
}
