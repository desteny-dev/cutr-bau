import Foundation
import Testing
@testable import DrehKern

/// Auftrag D6, Punkt 8: Timeline-Ebenen, Auswahl, Durchlauf und Kamera-Anzeige der Aufnahme-Seite.
/// Erwartet wird, was `PlanRechnung` und `DrehBereich` selbst liefern (kein Kopfrechnen).
@Suite("Aufnahme: Timeline, Auswahl, Durchlauf, Kameras")
struct AufnahmeTimelineTests {
    static let elon = Teil(
        titel: "Elon", art: .sprechen,
        text: ["Elon Musk gründete SpaceX im Jahr zweitausendzwei.", "Die ersten Raketen explodierten."])
    static let raketen = Teil(titel: "Raketen", art: .sprechen, text: ["Heute landen Raketen wieder auf der Erde."])
    static let film = Teil(titel: "Aufnahmen", art: .bRoll, festeDauerMs: 8_000)
    static let bill = Teil(titel: "Bill", art: .sprechen, text: ["Bill Gates gründete Microsoft."])

    static var plan: Plan {
        Plan(
            videoId: Kennung(),
            abschnitte: [
                Abschnitt(titel: "SpaceX", farbe: 0, zielDauerMs: 60_000, teile: [elon, raketen, film]),
                Abschnitt(titel: "Microsoft", farbe: 1, zielDauerMs: 30_000, teile: [bill]),
            ])
    }

    @Test("Die Länge ist die geplante Länge aus Text und Tempo")
    func laenge() {
        let t = AufnahmeTimelineBau.bauen(plan: Self.plan, tempo: 120, zeigerMs: 0)
        #expect(t.gesamtMs == PlanRechnung.dauerMs(plan: Self.plan, tempo: 120))
        #expect(t.gesamtText == DauerText.uhr(ms: t.gesamtMs))
        // Ein anderes Tempo ändert die Länge.
        let schnell = AufnahmeTimelineBau.bauen(plan: Self.plan, tempo: 240, zeigerMs: 0)
        #expect(schnell.gesamtMs != t.gesamtMs)
    }

    @Test("Ebenen: Abschnitte, Teile, Sätze; jede füllt die Länge ohne Lücke")
    func ebenen() {
        let t = AufnahmeTimelineBau.bauen(plan: Self.plan, tempo: nil, zeigerMs: 0)
        #expect(t.ebenen.map(\.art) == [.abschnitt, .teil, .satz])
        #expect(t.ebenen[0].stuecke.map(\.titel) == ["SpaceX", "Microsoft"])
        #expect(t.ebenen[1].stuecke.map(\.titel) == ["Elon", "Raketen", "Aufnahmen", "Bill"])
        // Sätze nur bei gesprochenen Teilen: 2 + 1 + 1.
        #expect(t.ebenen[2].stuecke.count == 4)
        for ebene in t.ebenen.prefix(2) {
            #expect(ebene.stuecke.first?.vonMs == 0)
            #expect(ebene.stuecke.last?.bisMs == t.gesamtMs)
            for (a, b) in zip(ebene.stuecke, ebene.stuecke.dropFirst()) {
                #expect(a.bisMs == b.vonMs)
            }
        }
        #expect(t.ebenen[0].stuecke.last?.bisPromille == 1000)
    }

    @Test("Sätze: der letzte Satz endet genau am Ende seines Teils")
    func saetzeEnden() {
        let t = AufnahmeTimelineBau.bauen(plan: Self.plan, tempo: nil, zeigerMs: 0)
        let elonTeil = t.ebenen[1].stuecke[0]
        let saetze = t.ebenen[2].stuecke.filter { $0.teilId == elonTeil.teilId }
        #expect(saetze.count == 2)
        #expect(saetze.first?.vonMs == elonTeil.vonMs)
        #expect(saetze.last?.bisMs == elonTeil.bisMs)
        #expect(saetze[0].bisMs == saetze[1].vonMs)
    }

    @Test("Ein Plan ohne Sprechtext hat eine leere Satz-Ebene, die nicht gezeigt wird")
    func leereEbene() {
        let plan = Plan(
            videoId: Kennung(),
            abschnitte: [Abschnitt(titel: "A", farbe: 0, zielDauerMs: 10_000, teile: [Self.film])])
        let t = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0)
        #expect(t.ebenen[2].istLeer)
        #expect(t.sichtbareEbenen.map(\.art) == [.abschnitt, .teil])
        #expect(t.aktuellerSatz == "Aufnahmen")
    }

    @Test("Der Zeiger bestimmt Teil, Satz, Titel und Zeile; er wird geklemmt")
    func zeiger() {
        let plan = Self.plan
        let ohne = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0)
        let raketenAnfang = ohne.ebenen[1].stuecke[1].vonMs
        let t = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: raketenAnfang, takeNummer: 3)
        #expect(t.kopf == "SpaceX · Raketen · Take 3")
        #expect(t.szene?.titel == "Raketen")
        #expect(t.aktuellerSatz == Self.raketen.text[0])
        #expect(t.ebenen[1].stuecke.filter(\.aktuell).map(\.titel) == ["Raketen"])
        #expect(t.ebenen[0].stuecke.filter(\.aktuell).map(\.titel) == ["SpaceX"])
        #expect(t.textZeilen.filter { $0.rolle == .jetzt }.count == 1)
        #expect(t.textZeilen.first?.rolle == .vorher)
        #expect(t.textZeilen.last?.rolle == .danach)
        #expect(t.zeigerPromille == t.ebenen[1].stuecke[1].vonPromille)
        // Hinter dem Ende und vor dem Anfang.
        let spaet = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: t.gesamtMs + 99_000)
        #expect(spaet.zeigerMs == spaet.gesamtMs)
        #expect(spaet.kopf == "Microsoft · Bill")
        let frueh = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: -5)
        #expect(frueh.zeigerMs == 0)
        #expect(frueh.kopf == "SpaceX · Elon")
    }

    @Test("Takes: Text, Bewertung des geltenden Takes, Balken und Auswahl")
    func takes() {
        let plan = Self.plan
        let id = Self.elon.id
        let liste = [
            AufnahmeTakeEingabe(nummer: 1, dauerMs: 9_000, bewertung: .schlecht),
            AufnahmeTakeEingabe(nummer: 2, dauerMs: 11_000, bewertung: .gut),
        ]
        let t = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0, takes: [id: liste])
        #expect(t.szene?.takesText == "2 Takes")
        // Ohne Wunsch gilt der letzte.
        #expect(t.szene?.bewertung == .gut)
        #expect(t.takes.filter(\.gewaehlt).map(\.nummer) == [2])
        // Mit Wunsch der gewünschte.
        let wahl = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0, takes: [id: liste], gewaehlteTakes: [id: 1])
        #expect(wahl.szene?.bewertung == .schlecht)
        #expect(wahl.takes.filter(\.gewaehlt).map(\.nummer) == [1])
        // Ein Teil ohne Take.
        let leer = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: t.gesamtMs)
        #expect(leer.szene?.takesText == "Noch kein Take")
        #expect(leer.takes.isEmpty)
    }

    @Test("Bewertung von Hand und der Vorschlag aus dem Urteil")
    func bewertung() {
        #expect(AufnahmeBewertung.vorschlag(urteil: .gut) == .gut)
        #expect(AufnahmeBewertung.vorschlag(urteil: .nochmal) == .schlecht)
        #expect(AufnahmeBewertung.vorschlag(urteil: .abgebrochen) == .schlecht)
        #expect(AufnahmeBewertung.vorschlag(urteil: nil) == nil)
        let vorher = [AufnahmeTakeEingabe(nummer: 1, dauerMs: 5_000), AufnahmeTakeEingabe(nummer: 2, dauerMs: 6_000)]
        let nachher = AufnahmeTakes.bewerten(vorher, nummer: 2, als: .teilsGut)
        #expect(nachher.map(\.bewertung) == [nil, .teilsGut])
        #expect(AufnahmeTakes.bewerten(vorher, nummer: 9, als: .gut) == vorher)
    }

    @Test("Auswahl: die Teile kommen aus dem Bereich des Kerns")
    func auswahl() {
        let plan = Self.plan
        let alle = AufnahmeAuswahl.alles
        let erwartet = DrehBereich.berechnen(plan: plan, teilIds: plan.alleTeile.map(\.id), art: .inEinemDurch, tempo: 150)
        #expect(alle.bereich(plan: plan, tempo: 150) == erwartet)
        // B-Roll bleibt bei „alles am Stück“ draußen.
        #expect(!alle.bereich(plan: plan, tempo: 150).teilIds.contains(Self.film.id))
        let ein = AufnahmeAuswahl.teil(Self.raketen.id)
        #expect(ein.teilIds(plan: plan) == [Self.raketen.id])
        #expect(ein.drehArt == .teilFuerTeil)
        // Von–bis in beiden Richtungen.
        let vorwaerts = AufnahmeAuswahl.vonBis(von: Self.elon.id, bis: Self.film.id).teilIds(plan: plan)
        let rueckwaerts = AufnahmeAuswahl.vonBis(von: Self.film.id, bis: Self.elon.id).teilIds(plan: plan)
        #expect(vorwaerts == [Self.elon.id, Self.raketen.id, Self.film.id])
        #expect(rueckwaerts == vorwaerts)
        #expect(AufnahmeAuswahl.vonBis(von: Kennung(), bis: Self.elon.id).teilIds(plan: plan).isEmpty)
        // Nochmal: Plan-Reihenfolge, Unbekanntes zählt nicht.
        let nochmal = AufnahmeAuswahl.nochmal([Self.bill.id, Kennung(), Self.elon.id])
        #expect(nochmal.teilIds(plan: plan) == [Self.elon.id, Self.bill.id])
        #expect(nochmal.drehArt == .nachdrehen)
    }

    @Test("Tipp auf einen Teil: je nach Wahl")
    func tippen() {
        let a = Self.elon.id
        let b = Self.raketen.id
        let c = Self.bill.id
        #expect(AufnahmeAuswahl.alles.angetippt(a) == .alles)
        #expect(AufnahmeAuswahl.teil(a).angetippt(b) == .teil(b))
        // Von–bis: erster Tipp setzt Anfang und Ende, der zweite spannt auf, der dritte beginnt neu.
        let eins = AufnahmeAuswahl.vonBis(von: a, bis: a)
        let zwei = eins.angetippt(c)
        #expect(zwei == .vonBis(von: a, bis: c))
        #expect(zwei.angetippt(b) == .vonBis(von: b, bis: b))
    }

    @Test("Wechsel der Art nimmt den Teil am Zeiger")
    func wechsel() {
        let plan = Self.plan
        #expect(AufnahmeAuswahl.wechsel(zu: .alles, aktuellerTeil: Self.bill.id, plan: plan) == .alles)
        #expect(AufnahmeAuswahl.wechsel(zu: .teil, aktuellerTeil: Self.bill.id, plan: plan) == .teil(Self.bill.id))
        #expect(
            AufnahmeAuswahl.wechsel(zu: .vonBis, aktuellerTeil: nil, plan: plan)
                == .vonBis(von: Self.elon.id, bis: Self.elon.id))
    }

    @Test("Auswahl-Text nennt Teile und Dauer aus dem Kern")
    func auswahlText() {
        let plan = Self.plan
        let bereich = AufnahmeAuswahl.alles.bereich(plan: plan, tempo: nil)
        let text = AufnahmeAuswahl.alles.text(plan: plan, tempo: nil)
        let teile = DrehBereichSaetze.teile(bereich.teilIds.count)
        let dauer = DauerText.uhr(ms: bereich.dauerMs)
        let erwartet = ["Alles am Stück", teile, dauer].joined(separator: " · ")
        #expect(text == erwartet)
        #expect(AufnahmeAuswahl.nochmal([Self.bill.id]).wort == "Nochmal")
    }

    @Test("Durchlauf: nochmal kommt dran, was keinen Take hat oder dessen geltender Take schlecht ist; B-Roll bleibt draußen")
    func durchlauf() {
        let plan = Self.plan
        let takes: [Kennung: [AufnahmeTakeEingabe]] = [
            Self.elon.id: [AufnahmeTakeEingabe(nummer: 1, dauerMs: 9_000, bewertung: .schlecht)],
            Self.raketen.id: [
                AufnahmeTakeEingabe(nummer: 1, dauerMs: 5_000, bewertung: .gut),
                AufnahmeTakeEingabe(nummer: 2, dauerMs: 5_000, bewertung: .schlecht),
            ],
        ]
        // Bei den Raketen gilt Take 1 (gut), obwohl Take 2 schlecht ist.
        let lauf = AufnahmeDurchlauf.bauen(plan: plan, takes: takes, gewaehlt: [Self.raketen.id: 1])
        #expect(lauf.zeilen.map(\.titel) == ["Elon", "Raketen", "Bill"])
        #expect(lauf.nochmalIds == [Self.elon.id, Self.bill.id])
        let zweiNochmal = DrehBereichSaetze.teile(2) + " nochmal"
        #expect(lauf.nochmalText == zweiNochmal)
        #expect(lauf.nochmalAuswahl == .nochmal([Self.elon.id, Self.bill.id]))
        #expect(lauf.knoepfe == [.vonVorn, .nochmal, .weiter])
        #expect(lauf.hauptKnopf == .nochmal)
        // Ohne Wunsch gilt der letzte Take: Raketen sind dann auch schlecht.
        let spaeter = AufnahmeDurchlauf.bauen(plan: plan, takes: takes, gewaehlt: [:])
        #expect(spaeter.nochmalIds == [Self.elon.id, Self.raketen.id, Self.bill.id])
        // Alles gut: kein Nochmal.
        let gut = AufnahmeDurchlauf.bauen(
            plan: plan,
            takes: [
                Self.elon.id: [AufnahmeTakeEingabe(nummer: 1, dauerMs: 1, bewertung: .gut)],
                Self.raketen.id: [AufnahmeTakeEingabe(nummer: 1, dauerMs: 1, bewertung: .teilsGut)],
                Self.bill.id: [AufnahmeTakeEingabe(nummer: 1, dauerMs: 1, bewertung: .gut)],
            ],
            gewaehlt: [:])
        #expect(gut.nochmalIds.isEmpty)
        #expect(gut.nochmalText == nil)
        #expect(gut.nochmalAuswahl == nil)
        #expect(gut.knoepfe == [.vonVorn, .weiter])
        #expect(gut.hauptKnopf == .weiter)
    }

    @Test("Kameras: Wahl schaltet an und aus, die letzte bleibt; Anordnung 1, 2, 2+1, 2+2")
    func kameras() {
        let alle: [KameraBuchstabe] = [.a, .b, .c, .d]
        #expect(AufnahmeKameraAnzeige.umschalten(gewaehlt: [.a], buchstabe: .a, verfuegbar: alle) == [.a])
        #expect(AufnahmeKameraAnzeige.umschalten(gewaehlt: [.a], buchstabe: .c, verfuegbar: alle) == [.a, .c])
        #expect(AufnahmeKameraAnzeige.umschalten(gewaehlt: [.c, .a], buchstabe: .a, verfuegbar: alle) == [.c])
        #expect(AufnahmeKameraAnzeige.umschalten(gewaehlt: [.a], buchstabe: .d, verfuegbar: [.a, .b]) == [.a])
        #expect(AufnahmeKameraAnzeige.sichtbar([.d], verfuegbar: [.a, .b]) == [.a])
        #expect(AufnahmeKameraAnzeige.zeilen([.a]) == [[.a]])
        #expect(AufnahmeKameraAnzeige.zeilen([.a, .b]) == [[.a, .b]])
        #expect(AufnahmeKameraAnzeige.zeilen([.a, .b, .c]) == [[.a, .b], [.c]])
        #expect(AufnahmeKameraAnzeige.zeilen(alle) == [[.a, .b], [.c, .d]])
        #expect(AufnahmeKameraAnzeige.wahlText(gewaehlt: [.a, .b], verfuegbar: alle) == "A + B")
        #expect(AufnahmeKameraAnzeige.wahlText(gewaehlt: alle, verfuegbar: alle) == "Alle")
        #expect(AufnahmeKameraAnzeige.wahlText(gewaehlt: [.a], verfuegbar: [.a]) == "A")
    }

    @Test("Bereiche: die Anteile ergeben immer 1000; der große ist der größte")
    func bereiche() {
        for mit in [true, false] {
            for gross in AufnahmeBereich.allCases {
                let a = AufnahmeBereich.anteile(gross: gross, mitTimeline: mit)
                #expect(a.kameras + a.timeline + a.text == 1000)
                if mit {
                    let hoechster = AufnahmeBereich.allCases.max { a.promille($0) < a.promille($1) }
                    #expect(hoechster == gross)
                }
            }
        }
        #expect(AufnahmeBereich.anteile(gross: .kameras, mitTimeline: false).timeline == 0)
    }

    @Test("Zoom: Stufen laufen im Kreis, der Ausschnitt bleibt im Bild und zeigt den Zeiger")
    func zoom() {
        #expect(AufnahmeZoom.naechste(1) == 2)
        #expect(AufnahmeZoom.naechste(4) == 1)
        #expect(AufnahmeZoom.naechste(7) == 1)
        let mitte = AufnahmeZoom.ausschnitt(stufe: 4, zeigerPromille: 500)
        #expect(mitte.von <= 500 && 500 <= mitte.bis)
        let rand = AufnahmeZoom.ausschnitt(stufe: 4, zeigerPromille: 1000)
        #expect(rand.bis == 1000)
        let anfang = AufnahmeZoom.ausschnitt(stufe: 2, zeigerPromille: 0)
        #expect(anfang.von == 0)
        let ganz = AufnahmeZoom.ausschnitt(stufe: 1, zeigerPromille: 300)
        #expect(ganz.von == 0 && ganz.bis == 1000)
        // Ein Stück im Ausschnitt: Anteil der Breite, am Rand geschnitten, außerhalb nil.
        let halb = AufnahmeZoom.ausschnitt(stufe: 2, zeigerPromille: 0)
        let drin = AufnahmeZoom.spanne(vonPromille: 100, bisPromille: 300, ausschnitt: halb)
        #expect(drin?.von == 0.2)
        #expect(drin?.bis == 0.6)
        let geschnitten = AufnahmeZoom.spanne(vonPromille: 400, bisPromille: 900, ausschnitt: halb)
        #expect(geschnitten?.bis == 1.0)
        #expect(AufnahmeZoom.spanne(vonPromille: 600, bisPromille: 900, ausschnitt: halb) == nil)
        // Zurück: die Mitte des Ausschnitts ist die Mitte der Stelle; außerhalb wird geklemmt.
        #expect(AufnahmeZoom.promille(anteil: 0.5, ausschnitt: halb) == 250)
        #expect(AufnahmeZoom.promille(anteil: 3, ausschnitt: halb) == halb.bis)
        #expect(AufnahmeTimelineBau.ms(promille: 500, gesamtMs: 60_000) == 30_000)
        #expect(AufnahmeTimelineBau.ms(promille: 2_000, gesamtMs: 60_000) == 60_000)
    }

    @Test("Info der Kameras: Probleme zuerst, die bisherige Reihenfolge bleibt")
    func infoProblemZuerst() {
        let geraete = [
            AufnahmeGeraet(
                buchstabe: .a, name: "A Regie", istRegie: true, stand: .bereit, zustand: AufnahmeAnsichtTests.zustand(akku: 80)),
            AufnahmeGeraet(
                buchstabe: .b, name: "B nah", istRegie: false, stand: .bereit,
                zustand: AufnahmeAnsichtTests.zustand(akku: Bereit.akkuMindestProzent - 1)),
        ]
        let ansicht = AufnahmeAnsicht.bauen(
            phase: .bereit, teilNummer: 1, takeNummer: 1, zeitText: "0:05", countdownRestMs: nil, satz: nil,
            saetze: ["Eins"], vonVornMoeglich: false, bilanzText: "", geraete: geraete, gewaehlt: .a)
        #expect(ansicht.info.first?.hatProblem == false)
        #expect(ansicht.infoNachProblem.first?.buchstabe == .b)
        let ordnung = ansicht.infoNachProblem.map(\.hatProblem)
        let problemeZuerst = ordnung.sorted { links, rechts in links && !rechts }
        #expect(ordnung == problemeZuerst)
        #expect(Set(ansicht.infoNachProblem.map(\.buchstabe)) == Set(ansicht.info.map(\.buchstabe)))
    }
}
