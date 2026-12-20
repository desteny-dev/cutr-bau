import Foundation
import Testing
@testable import DrehKern

// Auftrag DA14: Tests zu Bibliothek, Vorschau, „Bitte prüfen“ und Bewertung (Konzept DA 4.4–4.7, 4.11) mit dem erfundenen Beispiel.
// Erwartete Zahlen kommen aus der Lage vor dem Tipp (vorher/nachher) oder aus dem, was der Kern selbst liefert.

@Suite("DA14: Wahl, Empfehlung, Bewertung, Maße, Rückgängig")
struct DA14Tests {
    let bsp = TakeBeispiel.bauen()
    var jetzt: Zeitpunkt { TakeBeispiel.jetzt }

    @Test("Beispiel: Abschnitt b hat drei Takes, Take 3 gilt als Empfehlung, die Empfehlung ist dieselbe")
    func ausgangslage() throws {
        let b = bsp.abschnitte1[1]
        let w = try #require(bsp.lage.wahl(b))
        #expect(w.giltNummer == 3)
        #expect(w.giltTakeId == bsp.takes[2])
        #expect(w.marke == .empfehlung)
        #expect(w.giltText == "Take 3 \u{00B7} Empfehlung")
        #expect(w.empfehlungText == nil)
        let bib = try #require(bsp.lage.bibliothek(bsp.szene1))
        let zeilen = bib.kinder.first { $0.knotenId == b }?.zeilen ?? []
        #expect(zeilen.count == 3)
        // Abschnitt c hat keinen Take: ein Eingang zum Drehen.
        let c = bib.kinder.first { $0.knotenId == bsp.abschnitte1[2] }
        #expect(c?.drehen == true)
        #expect(c?.drehenKnopfText != nil)
    }

    @Test("Der Auftrag: Take 2 ziehen (Ende 0,4 s vor), als Bester Take, bewerten → „Take 2 · deine Wahl“, Empfehlung bleibt")
    func beispielDesAuftrags() throws {
        let b = bsp.abschnitte1[1]
        let vorher = try #require(bsp.lage.vorschau(bsp.takes[1]))
        #expect(vorher.zurueckAufErkanntSichtbar == false)
        let nachher = bsp.gezogenUndGewaehlt()
        let v = try #require(nachher.vorschau(bsp.takes[1]))
        #expect(v.bisMs == vorher.bisMs - 400)
        #expect(v.vonMs == vorher.vonMs)
        #expect(v.zurueckAufErkanntSichtbar)
        let w = try #require(nachher.wahl(b))
        #expect(w.giltNummer == 2)
        #expect(w.marke == .deineWahl)
        #expect(w.giltText == "Take 2 \u{00B7} deine Wahl")
        #expect(w.empfohlenNummer == 3)
        #expect(w.empfehlungText == "Empfehlung: Take 3")
        let zwei = try #require(nachher.takeBlick(bsp.takes[1]))
        #expect(zwei.gilt)
        #expect(zwei.markeText == "Take 2 \u{00B7} deine Wahl")
        let drei = try #require(nachher.takeBlick(bsp.takes[2]))
        #expect(drei.gilt == false)
        #expect(drei.empfohlen)
        #expect(drei.markeText == "Take 3")
    }

    @Test("Empfehlung (◇) und deine Bewertung (◆) sind zwei Dinge; deine geht vor, die Empfehlung bleibt")
    func bewertungGetrennt() throws {
        let vorher = try #require(bsp.lage.takeBlick(bsp.takes[1]))
        #expect(vorher.nutzer == nil)
        #expect(vorher.empfehlung?.vomNutzer == false)
        #expect(vorher.empfehlung?.quelle == .regel)
        #expect(vorher.empfehlung?.zeichen == "\u{25C7}")
        #expect(vorher.empfehlung?.herkunftText == "Empfehlung der App")
        #expect(vorher.wirksam == vorher.empfehlung)
        let empfohlen = try #require(vorher.empfehlung?.wert)
        // Du sagst das Gegenteil von dem, was empfohlen ist.
        let anders: AufnahmeBewertung = empfohlen == .schlecht ? .gut : .schlecht
        let tipp = try #require(bsp.lage.bewerten(takeId: bsp.takes[1], wert: anders, jetzt: jetzt))
        let danach = try #require(bsp.lage.nach([tipp]).takeBlick(bsp.takes[1]))
        #expect(danach.nutzer?.wert == anders)
        #expect(danach.nutzer?.vomNutzer == true)
        #expect(danach.nutzer?.zeichen == "\u{25C6}")
        #expect(danach.nutzer?.herkunftText == "Deine Bewertung")
        #expect(danach.empfehlung?.wert == empfohlen)
        #expect(danach.wirksam == danach.nutzer)
    }

    @Test("Dreier-Wahl: gut · teils gut · schlecht, die Empfehlung ist markiert, deine Wahl auch")
    func dreierWahl() throws {
        let b = try #require(bsp.lage.takeBlick(bsp.takes[2]))
        #expect(b.plaetze.map { $0.text } == ["gut", "teils gut", "schlecht"])
        let markiert = b.plaetze.filter { $0.empfohlen }.map { $0.wert }
        #expect(markiert.count == 1)
        #expect(markiert.first == b.empfehlung?.wert)
        #expect(b.plaetze.allSatisfy { !$0.gewaehlt })
        let tipp = try #require(bsp.lage.bewerten(takeId: bsp.takes[2], wert: .teilsGut, jetzt: jetzt))
        let danach = try #require(bsp.lage.nach([tipp]).takeBlick(bsp.takes[2]))
        let gewaehlt = danach.plaetze.filter { $0.gewaehlt }.map { $0.wert }
        #expect(gewaehlt == [AufnahmeBewertung.teilsGut])
        #expect(danach.plaetze.filter { $0.empfohlen }.map { $0.wert } == markiert)
    }

    @Test("Regel-Empfehlung: der ganze Take ist besser als der angebrochene")
    func regel() throws {
        let ganz = try #require(bsp.lage.takeBlick(bsp.takes[2])?.empfehlung?.wert)
        let halb = try #require(bsp.lage.takeBlick(bsp.takes[0])?.empfehlung?.wert)
        #expect(ganz == .gut)
        #expect(halb != .gut)
    }

    @Test("Eine gespeicherte Empfehlung der KI ersetzt die Regel und bleibt neben deiner Bewertung")
    func kiEmpfehlung() throws {
        let dreh = bsp.lage.drehs[0]
        // Das Beispiel hat eine eigene Regie-Kennung: das Ereignis wird mit ihr gebaut.
        let regie = try #require(TakeAbleitung.regieGeraet(dreh))
        let inhalt = TakeBewertet(takeId: bsp.takes[1], empfehlung: TakeEmpfehlung(wert: .teilsGut, quelle: .ki))
        let e = Ereignis.takeBewertet(drehId: dreh.dreh.id, regieId: regie, zeitMs: 250_000, inhalt: inhalt)
        let b = try #require(bsp.lage.nach([e]).takeBlick(bsp.takes[1]))
        #expect(b.empfehlung?.wert == .teilsGut)
        #expect(b.empfehlung?.quelle == .ki)
        #expect(b.empfehlung?.herkunftText == "Empfehlung von Claude")
    }

    @Test("Rückgängig: 5 s, hebt Bewertung, Ziehen und Bester Take auf; danach nicht mehr")
    func rueckgaengig() throws {
        let b = bsp.abschnitte1[1]
        let v0 = try #require(bsp.lage.vorschau(bsp.takes[1]))
        let ziehen = try #require(bsp.lage.ziehen(takeId: bsp.takes[1], vonMs: v0.vonMs, bisMs: v0.bisMs - 400, jetzt: jetzt))
        let bester = try #require(bsp.lage.besterTakeWaehlen(takeId: bsp.takes[1], bereichId: b, jetzt: jetzt))
        let bewertet = try #require(bsp.lage.bewerten(takeId: bsp.takes[1], wert: .schlecht, jetzt: jetzt))
        let alle = bsp.lage.nach([ziehen, bester, bewertet])
        #expect(alle.wahl(b)?.giltNummer == 2)
        let spaeter = Zeitpunkt(millisekunden: jetzt.millisekunden + 2_000)
        let zurueck = try [bewertet, bester, ziehen].map { try #require(alle.rueckgaengig($0, jetzt: spaeter)) }
        let danach = alle.nach(zurueck)
        #expect(danach.takeBlick(bsp.takes[1])?.nutzer == nil)
        #expect(danach.wahl(b)?.giltNummer == 3)
        #expect(danach.vorschau(bsp.takes[1])?.bisMs == v0.bisMs)
        // Nach 5 s geht es nicht mehr.
        let zuSpaet = Zeitpunkt(millisekunden: jetzt.millisekunden + 6_000)
        #expect(alle.rueckgaengig(bewertet, jetzt: zuSpaet) == nil)
        // Und nur Tipps dieser Seiten lassen sich zurücknehmen.
        let fremd = Ereignis(drehId: bewertet.drehId, geraetId: bewertet.geraetId, zeitMs: bewertet.zeitMs, art: .merken)
        #expect(alle.rueckgaengig(fremd, jetzt: spaeter) == nil)
    }

    @Test("Rückgängig nimmt auch „Verwerfen“ und „Gehört hierher“ zurück")
    func rueckgaengigVerwerfenUndPruefen() throws {
        let verwerfen = try #require(bsp.lage.verwerfen(takeId: bsp.takes[0], jetzt: jetzt))
        let nachVerwerfen = bsp.lage.nach([verwerfen])
        #expect(nachVerwerfen.take(bsp.takes[0]) == nil)
        let spaeter = Zeitpunkt(millisekunden: jetzt.millisekunden + 1_000)
        let zurueck = try #require(nachVerwerfen.rueckgaengig(verwerfen, jetzt: spaeter))
        #expect(nachVerwerfen.nach([zurueck]).take(bsp.takes[0]) != nil)

        let vorherAnzahl = try #require(bsp.lage.pruefListe(knoten: nil)).zeilen.count
        let zuordnen = try #require(bsp.lage.pruefZuordnen(pruefId: bsp.pruefZwei, bereichId: bsp.abschnitte1[1], jetzt: jetzt))
        let geloest = bsp.lage.nach([zuordnen])
        #expect(try #require(geloest.pruefListe(knoten: nil)).zeilen.count == vorherAnzahl - 1)
        let ungeloest = try #require(geloest.rueckgaengig(zuordnen, jetzt: spaeter))
        #expect(try #require(geloest.nach([ungeloest]).pruefListe(knoten: nil)).zeilen.count == vorherAnzahl)
    }

    @Test("Maße: Anteil im Fenster und zurück, begrenzt auf 0 … 1")
    func fensterMasse() throws {
        let v = try #require(bsp.lage.vorschau(bsp.takes[1]))
        let f = v.fenster
        #expect(f.anteil(f.vonMs) == 0)
        #expect(f.anteil(f.bisMs) == 1)
        #expect(f.anteil(f.vonMs - 5_000) == 0)
        #expect(f.anteil(f.bisMs + 5_000) == 1)
        let mitte = f.ms(anteil: 0.5)
        #expect(abs(mitte - (f.vonMs + f.bisMs) / 2) <= 1)
        #expect(f.ms(anteil: -1) == f.vonMs)
        #expect(f.ms(anteil: 2) == f.bisMs)
        let g = v.griffe
        // Der linke Griff stoppt am Nachbarn, der rechte auch.
        #expect(g.linkerGriff(g.freiVonMs - 9_000) == g.freiVonMs)
        #expect(g.rechterGriff(g.freiBisMs + 9_000) == g.freiBisMs)
    }

    @Test("Grenze fehlt: die Griffe liegen auf dem alten Take, Anteil und Zeit rechnen im Rahmen")
    func grenzeFehltMasse() throws {
        let liste = try #require(bsp.lage.pruefListe(knoten: bsp.szene2))
        let z = try #require(liste.zeilen.first { $0.grund == .grenzeFehlt })
        let g = try #require(z.griffe)
        #expect(g.takeId == bsp.takeUngeteilt)
        #expect(g.anteil(g.rahmenVonMs) == 0)
        #expect(g.anteil(g.rahmenBisMs) == 1)
        #expect(g.ms(anteil: 0) == g.rahmenVonMs)
        #expect(g.ms(anteil: 1) == g.rahmenBisMs)
        #expect(z.knoepfe.isEmpty == false)
    }

    @Test("Bitte prüfen am Video: Unklar hat Zeilen, jede mit Knopf oder Griffen; „Sonst gesagt“ ist eingeklappt")
    func pruefenAmVideo() throws {
        let liste = try #require(bsp.lage.pruefListe(knoten: nil))
        #expect(liste.anzahl == liste.zeilen.count)
        #expect(liste.anzahl >= 2)
        for z in liste.zeilen { #expect(!z.knoepfe.isEmpty || z.griffe != nil) }
        #expect(liste.sonstGesagtEingeklappt)
        #expect(liste.alleWegSichtbar == !liste.sonstGesagt.isEmpty)
    }

    @Test("Abspielen: die Kamera, die gilt; ohne Kamera-Wahl die Haupt-Kamera; Stelle im Clip")
    func abspielen() throws {
        let zwei = try #require(bsp.lage.abspielStelle(takeId: bsp.takes[1]))
        #expect(zwei.dateiname == "D13_L01_B_001.mov")
        let v = try #require(bsp.lage.vorschau(bsp.takes[1]))
        #expect(zwei.vonImClipMs == v.vonMs)
        #expect(zwei.bisImClipMs == v.bisMs)
        #expect(zwei.dauerMs == v.bisMs - v.vonMs)
        // Take 3 hat Kamera B nicht ganz: die Haupt-Kamera (D) spielt.
        let drei = try #require(bsp.lage.abspielStelle(takeId: bsp.takes[2]))
        #expect(drei.dateiname == "D13_L01_D_001.mov")
        // Eine andere Kamera auf Wunsch, und ein engerer Ausschnitt (die Griffe).
        let d = try #require(bsp.lage.abspielStelle(takeId: bsp.takes[1], kamera: .d, vonMs: v.vonMs + 1_000, bisMs: v.bisMs - 400))
        #expect(d.dateiname == "D13_L01_D_001.mov")
        #expect(d.vonImClipMs == v.vonMs + 1_000)
        // Take 3 auf Kamera B: nicht möglich.
        #expect(bsp.lage.abspielStelle(takeId: bsp.takes[2], kamera: .b) == nil)
        #expect(bsp.lage.abspielStelle(takeId: Kennung()) == nil)
    }

    @Test("Kamera wählen: ein Tipp auf Kamera B für Take 3 geht nicht (sie hat ihn nicht ganz), für Take 2 geht er")
    func kameraWaehlen() throws {
        #expect(bsp.lage.kameraWaehlen(takeId: bsp.takes[2], buchstabe: .b, jetzt: jetzt) == nil)
        let tipp = try #require(bsp.lage.kameraWaehlen(takeId: bsp.takes[1], buchstabe: .d, jetzt: jetzt))
        let v = try #require(bsp.lage.nach([tipp]).vorschau(bsp.takes[1]))
        #expect(v.kamera.gilt == .d)
        let vorher = try #require(bsp.lage.vorschau(bsp.takes[1]))
        #expect(vorher.kamera.gilt == .b)
    }

    @Test("Ein Take, den es nicht gibt, hat keinen Blick; ein Bereich ohne Take keine Marke")
    func unbekannt() {
        #expect(bsp.lage.takeBlick(Kennung()) == nil)
        #expect(bsp.lage.wahl(Kennung()) == nil)
        let c = bsp.lage.wahl(bsp.abschnitte1[2])
        #expect(c?.giltText == nil)
        #expect(c?.marke == nil)
    }
}
