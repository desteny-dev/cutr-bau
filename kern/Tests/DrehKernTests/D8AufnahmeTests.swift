import Foundation
import Testing
@testable import DrehKern

/// Auftrag D8, Punkt 7: Aufnahme. Stand der Stelle (Rand der Pille), „mehr Zeit“ verschiebt alles danach, Take fixieren und von–bis,
/// die Wahl „Nur diese Szene · Ab hier · Bereich · Alles am Stück“ mit dem Text der Pille, die Wiedergabe beim Zurückscrollen,
/// die Stufen des Texts. Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert.
@Suite("D8 Aufnahme: Stellen, mehr Zeit, Takes, Wahl, Wiedergabe, Text")
struct D8AufnahmeTests {
    static func take(_ nummer: Int, dauer: Int = 10_000, _ bewertung: AufnahmeBewertung? = nil, fixiert: Bool = false)
        -> AufnahmeTakeEingabe
    {
        AufnahmeTakeEingabe(nummer: nummer, dauerMs: dauer, bewertung: bewertung, fixiert: fixiert)
    }

    // MARK: Stand der Stelle

    @Test("Stand einer Szene: ohne Take offen, guter oder fixierter Take fertig, sonst in Arbeit")
    func stellenStand() {
        #expect(AufnahmeStellenStand.szene(takes: [], wunsch: nil) == .offen)
        #expect(AufnahmeStellenStand.szene(takes: [Self.take(1, .gut)], wunsch: nil) == .fertig)
        #expect(AufnahmeStellenStand.szene(takes: [Self.take(1, .schlecht)], wunsch: nil) == .inArbeit)
        #expect(AufnahmeStellenStand.szene(takes: [Self.take(1)], wunsch: nil) == .inArbeit)
        // Der fixierte Take gilt, auch wenn ein neuerer Take da ist.
        let fest = [Self.take(1, .schlecht, fixiert: true), Self.take(2)]
        #expect(AufnahmeStellenStand.szene(takes: fest, wunsch: nil) == .fertig)
    }

    @Test("Stand eines Kapitels aus seinen Szenen")
    func kapitelStand() {
        #expect(AufnahmeStellenStand.zusammen([]) == .offen)
        #expect(AufnahmeStellenStand.zusammen([.offen, .offen]) == .offen)
        #expect(AufnahmeStellenStand.zusammen([.fertig, .fertig]) == .fertig)
        #expect(AufnahmeStellenStand.zusammen([.fertig, .offen]) == .inArbeit)
        #expect(AufnahmeStellenStand.zusammen([.inArbeit, .offen]) == .inArbeit)
        #expect(Set(AufnahmeStellenStand.allCases.map(\.wort)).count == AufnahmeStellenStand.allCases.count)
    }

    // MARK: Takes: fixieren und von–bis

    @Test("Fixieren: genau ein Take je Szene; ein zweiter Tipp löst ihn; eine unbekannte Nummer ändert nichts")
    func fixieren() {
        let takes = [Self.take(1), Self.take(2), Self.take(3)]
        let eins = AufnahmeTakes.fixieren(takes, nummer: 2)
        #expect(eins.filter(\.fixiert).map(\.nummer) == [2])
        let wechsel = AufnahmeTakes.fixieren(eins, nummer: 3)
        #expect(wechsel.filter(\.fixiert).map(\.nummer) == [3])
        let geloest = AufnahmeTakes.fixieren(wechsel, nummer: 3)
        #expect(geloest.filter(\.fixiert).isEmpty)
        #expect(AufnahmeTakes.fixieren(takes, nummer: 9) == takes)
        // Der fixierte Take gilt, auch gegen einen Wunsch und den neuesten.
        #expect(AufnahmeTakes.gewaehlt(eins, wunsch: 1)?.nummer == 2)
        #expect(AufnahmeTakes.gewaehlt(takes, wunsch: 1)?.nummer == 1)
        #expect(AufnahmeTakes.gewaehlt(takes, wunsch: nil)?.nummer == 3)
    }

    @Test("Von–bis: bleibt im Take, Anfang vor Ende, mindestens die Mindest-Länge")
    func bereich() throws {
        let takes = [Self.take(1, dauer: 10_000)]
        let weit = try #require(AufnahmeTakes.bereichSetzen(takes, nummer: 1, vonMs: -500, bisMs: 99_000).first)
        #expect(weit.vonMs == 0)
        #expect(weit.endeMs == 10_000)
        let eng = try #require(AufnahmeTakes.bereichSetzen(takes, nummer: 1, vonMs: 4_000, bisMs: 4_100).first)
        #expect(eng.vonMs == 4_000)
        #expect(eng.nutzDauerMs == AufnahmeTakes.nutzMindestMs)
        let spaet = try #require(AufnahmeTakes.bereichSetzen(takes, nummer: 1, vonMs: 20_000, bisMs: 30_000).first)
        #expect(spaet.endeMs == 10_000)
        #expect(spaet.nutzDauerMs == AufnahmeTakes.nutzMindestMs)
        #expect(AufnahmeTakes.bereichSetzen(takes, nummer: 7, vonMs: 1_000, bisMs: 2_000) == takes)
    }

    @Test("Kante verschieben: ein Schritt je Tipp, nie über die andere Kante")
    func kante() throws {
        let takes = [Self.take(1, dauer: 10_000)]
        let rechts = try #require(AufnahmeTakes.kanteVerschieben(takes, nummer: 1, kante: .von, schritte: 2).first)
        #expect(rechts.vonMs == 2 * AufnahmeTakes.kanteSchrittMs)
        let links = try #require(AufnahmeTakes.kanteVerschieben([rechts], nummer: 1, kante: .bis, schritte: -3).first)
        #expect(links.endeMs == 10_000 - 3 * AufnahmeTakes.kanteSchrittMs)
        let zuweit = try #require(AufnahmeTakes.kanteVerschieben(takes, nummer: 1, kante: .von, schritte: 99).first)
        #expect(zuweit.nutzDauerMs == AufnahmeTakes.nutzMindestMs)
        #expect(zuweit.endeMs == 10_000)
        let text = links.bereichText
        #expect(text == DauerText.uhr(ms: links.vonMs) + "–" + DauerText.uhr(ms: links.endeMs))
    }

    // MARK: Mehr Zeit

    @Test("Mehr Zeit: Zugabe je Szene, in Schritten, höchstens die Grenze, 0 steht nicht in der Liste")
    func zugabe() {
        let szene = Kennung()
        let eins = AufnahmeZugabe.mehrZeit([:], szene: szene)
        #expect(eins[szene] == AufnahmeZugabe.schrittMs)
        let zwei = AufnahmeZugabe.mehrZeit(eins, szene: szene)
        #expect(zwei[szene] == 2 * AufnahmeZugabe.schrittMs)
        let zurueck = AufnahmeZugabe.mehrZeit(zwei, szene: szene, ms: -2 * AufnahmeZugabe.schrittMs)
        #expect(zurueck.isEmpty)
        let zuViel = AufnahmeZugabe.mehrZeit([:], szene: szene, ms: 10 * AufnahmeZugabe.hoechstMs)
        #expect(zuViel[szene] == AufnahmeZugabe.hoechstMs)
        #expect(AufnahmeZugabe.text(ms: 0) == nil)
        let text = AufnahmeZugabe.text(ms: AufnahmeZugabe.schrittMs)
        #expect(text == "+" + DauerText.uhr(ms: AufnahmeZugabe.schrittMs))
    }

    @Test("Mehr Zeit verschiebt alle folgenden Stellen um die Zugabe; die Stellen davor bleiben")
    func zugabeVerschiebt() throws {
        let plan = D8PlanTests.beispielPlan()
        let vorher = PlanGliederung.bauen(plan: plan, tempo: 150)
        let szenen = vorher.szenen
        let zweite = try #require(szenen[1].szeneId)
        let zugaben = AufnahmeZugabe.mehrZeit([:], szene: zweite)
        let zusatz = AufnahmeZugabe.schrittMs
        let nachher = AufnahmeZugabe.verschieben(vorher, zugaben: zugaben)
        let neu = nachher.szenen
        #expect(neu.count == szenen.count)
        // Davor: unverändert.
        #expect(neu[0] == szenen[0])
        // Die Szene selbst: gleicher Anfang, um die Zugabe länger.
        #expect(neu[1].vonMs == szenen[1].vonMs)
        #expect(neu[1].bisMs == szenen[1].bisMs + zusatz)
        // Alle danach: um die Zugabe nach rechts.
        for stelle in 2..<szenen.count {
            #expect(neu[stelle].vonMs == szenen[stelle].vonMs + zusatz)
            #expect(neu[stelle].bisMs == szenen[stelle].bisMs + zusatz)
        }
        #expect(nachher.gesamtMs == vorher.gesamtMs + zusatz)
        // Kapitel wachsen mit: das erste um die Zugabe, das zweite beginnt später.
        #expect(nachher.kapitel[0].kapitel.bisMs == vorher.kapitel[0].kapitel.bisMs + zusatz)
        #expect(nachher.kapitel[1].kapitel.vonMs == vorher.kapitel[1].kapitel.vonMs + zusatz)
        // Die Abschnitte der Szene: der letzte reicht bis zum neuen Ende der Szene.
        let abschnitte = nachher.kapitel[0].szenen[1].abschnitte
        #expect(abschnitte.last?.bisMs == neu[1].bisMs)
        #expect(abschnitte.first?.vonMs == vorher.kapitel[0].szenen[1].abschnitte.first?.vonMs)
        // Ohne Zugabe ändert sich nichts; eine Szene, die es nicht gibt, zählt nicht.
        #expect(AufnahmeZugabe.verschieben(vorher, zugaben: [:]) == vorher)
        #expect(AufnahmeZugabe.verschieben(vorher, zugaben: [Kennung(): 5_000]) == vorher)
    }

    // MARK: Die Wahl und die Pille

    @Test("Wahl: Nur diese Szene · Ab hier · Bereich · Alles am Stück; „Ab hier“ reicht bis zum Ende")
    func wahl() throws {
        let plan = D8PlanTests.beispielPlan()
        let alle = plan.alleTeile.map(\.id)
        #expect(AufnahmeAuswahl.Art.allCases.map(\.wort) == ["Nur diese Szene", "Ab hier", "Bereich", "Alles am Stück"])
        #expect(AufnahmeAuswahl.teil(alle[1]).teilIds(plan: plan) == [alle[1]])
        #expect(AufnahmeAuswahl.abHier(alle[1]).teilIds(plan: plan) == Array(alle[1...]))
        #expect(AufnahmeAuswahl.abHier(Kennung()).teilIds(plan: plan).isEmpty)
        #expect(AufnahmeAuswahl.abHier(alle[1]).drehArt == AufnahmeAuswahl.alles.drehArt)
        // Der Tipp auf eine Szene setzt „Ab hier“ dorthin; der Wechsel der Art nimmt die aktuelle Szene.
        #expect(AufnahmeAuswahl.abHier(alle[0]).angetippt(alle[2]) == .abHier(alle[2]))
        #expect(AufnahmeAuswahl.wechsel(zu: .abHier, aktuellerTeil: alle[2], plan: plan) == .abHier(alle[2]))
        #expect(AufnahmeAuswahl.abHier(alle[1]).ersteSzene(plan: plan) == alle[1])
    }

    @Test("Pille: genau die Wahl mit der Zahl der Szenen („Ab hier · 3 Szenen“); „Nur diese Szene“ steht allein")
    func pille() {
        let plan = D8PlanTests.beispielPlan()
        let alle = plan.alleTeile.map(\.id)
        let ab = AufnahmeAuswahl.abHier(alle[1])
        let zahl = ab.bereich(plan: plan, tempo: 150).teilIds.count
        #expect(ab.pillenText(plan: plan, tempo: 150) == "Ab hier · " + AufnahmeAuswahl.szenenText(zahl))
        #expect(AufnahmeAuswahl.teil(alle[0]).pillenText(plan: plan, tempo: 150) == "Nur diese Szene")
        #expect(AufnahmeAuswahl.szenenText(1) == "1 Szene")
        #expect(AufnahmeAuswahl.szenenText(3) == "3 Szenen")
    }

    // MARK: Zurückscrollen und Text

    @Test("Wiedergabe: nur beim Zurückscrollen ohne laufende Aufnahme und mit Take; „Wiedergabe Take 1“, kein roter Punkt")
    func wiedergabe() throws {
        let take = Self.take(1, dauer: 8_000)
        let da = try #require(AufnahmeWiedergabe.pruefen(
            zurueckgescrollt: true, aufnahmeLaeuft: false, take: take, szeneVonMs: 10_000, zeigerMs: 13_000))
        #expect(da.hinweis == "Wiedergabe Take 1")
        #expect(da.positionMs == 3_000)
        #expect(da.positionText == DauerText.uhr(ms: 3_000))
        #expect(!da.mitRotemPunkt)
        let klemmt = try #require(AufnahmeWiedergabe.pruefen(
            zurueckgescrollt: true, aufnahmeLaeuft: false, take: take, szeneVonMs: 10_000, zeigerMs: 99_000))
        #expect(klemmt.positionMs == take.dauerMs)
        #expect(AufnahmeWiedergabe.pruefen(
            zurueckgescrollt: false, aufnahmeLaeuft: false, take: take, szeneVonMs: 0, zeigerMs: 1_000) == nil)
        #expect(AufnahmeWiedergabe.pruefen(
            zurueckgescrollt: true, aufnahmeLaeuft: true, take: take, szeneVonMs: 0, zeigerMs: 1_000) == nil)
        #expect(AufnahmeWiedergabe.pruefen(
            zurueckgescrollt: true, aufnahmeLaeuft: false, take: nil, szeneVonMs: 0, zeigerMs: 1_000) == nil)
    }

    @Test("Text: die aktuelle Zeile ist immer deutlich größer; groß zeigt mehr Zeilen und blendet ferne weich aus")
    func textStil() {
        for gross in [false, true] {
            #expect(AufnahmeTextStil.skala(abstand: 0, gross: gross) == 1)
            #expect(AufnahmeTextStil.skala(abstand: 1, gross: gross) < 0.7)
            #expect(AufnahmeTextStil.skala(abstand: -1, gross: gross) == AufnahmeTextStil.skala(abstand: 1, gross: gross))
            #expect(AufnahmeTextStil.deckkraft(abstand: 0, gross: gross) == 1)
        }
        let klein = AufnahmeTextStil.fenster(gross: false)
        let gross = AufnahmeTextStil.fenster(gross: true)
        #expect(gross.davor + gross.danach > klein.davor + klein.danach)
        #expect(AufnahmeTextStil.deckkraft(abstand: 5, gross: true) < AufnahmeTextStil.deckkraft(abstand: 2, gross: true))
        #expect(AufnahmeTextStil.deckkraft(abstand: 2, gross: true) < 1)
    }
}

/// Auftrag D8, Punkt 7: die Stellen der Timeline der Aufnahme (Kapitel · Szene · Abschnitt), der Titel, Zurückrechnen der Zugaben,
/// die Bildhilfen. Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert.
@Suite("D8 Aufnahme: Stellen-Timeline, Titel, Zugaben, Bildhilfen")
struct D8AufnahmeStellenTests {
    /// Der Plan bekommt bei jedem Bau neue Kennungen (`Kennung()`): Wer Kennungen aus einem Plan nimmt, muss genau diesen Plan übergeben.
    static func bauen(
        plan: Plan = D8PlanTests.beispielPlan(),
        zeiger: Int, takes: [Kennung: [AufnahmeTakeEingabe]] = [:], zugaben: [Kennung: Int] = [:], take: Int? = nil
    ) -> AufnahmeStellenTimeline {
        AufnahmeStellenBau.bauen(
            plan: plan, tempo: 150, zeigerMs: zeiger, takes: takes, zugaben: zugaben, takeNummer: take)
    }

    @Test("Ebenen: Kapitel, Szenen und Abschnitte wie die Gliederung; genau eine Stelle je Ebene ist aktiv")
    func ebenen() {
        let plan = D8PlanTests.beispielPlan()
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 150)
        let t = Self.bauen(plan: plan, zeiger: 0)
        #expect(t.kapitel.map(\.name) == gliederung.kapitel.map(\.kapitel.name))
        #expect(t.szenen.map(\.name) == gliederung.szenen.map(\.name))
        #expect(t.abschnitte.map(\.name) == gliederung.abschnitte.map(\.name))
        #expect(t.ebenen.count == 3)
        #expect(t.gesamtMs == gliederung.gesamtMs)
        // Kapitel und Szene: genau eine Stelle ist aktiv. Abschnitt: nur, wenn die aktive Szene Abschnitte hat
        // (Szene 1 hat keine: dann ist keiner aktiv, der Titel nennt ihn nicht).
        #expect(t.kapitel.filter(\.aktiv).count == 1)
        #expect(t.szenen.filter(\.aktiv).count == 1)
        #expect(t.abschnitte.filter(\.aktiv).isEmpty)
        let zwei = Self.bauen(plan: plan, zeiger: gliederung.szenen[1].vonMs)
        #expect(zwei.ebenen.count == 3)
        for ebene in zwei.ebenen {
            #expect(ebene.filter(\.aktiv).count == 1)
        }
    }

    @Test("Titel: Kapitel · Szene · Abschnitt · Take; ohne Abschnitt und ohne Take entfallen die Teile")
    func titel() throws {
        let gliederung = PlanGliederung.bauen(plan: D8PlanTests.beispielPlan(), tempo: 150)
        let szenen = gliederung.szenen
        let anfang = Self.bauen(zeiger: szenen[0].vonMs)
        #expect(anfang.kopf == "Kapitel 1 · Szene 1")
        let mitTake = Self.bauen(zeiger: szenen[0].vonMs, take: 3)
        #expect(mitTake.kopf == "Kapitel 1 · Szene 1 · Take 3")
        // Die Szene 2 hat Abschnitte: der erste ohne Namen heißt „Abschnitt 1“.
        let zwei = Self.bauen(zeiger: szenen[1].vonMs, take: 1)
        #expect(zwei.kopf == "Kapitel 1 · Szene 2 · Abschnitt 1 · Take 1")
        // Im zweiten Kapitel steht der eingegebene Name.
        let schluss = Self.bauen(zeiger: szenen[3].vonMs)
        #expect(schluss.kopf == "Schluss · Ende")
        // Die Namen kommen aus der Gliederung (eine Quelle).
        #expect(schluss.aktivesKapitel?.name == gliederung.kapitel[1].kapitel.name)
    }

    @Test("Stand: Rand je Stelle aus den Takes; fixiert ist erkennbar; das Kapitel fasst seine Szenen zusammen")
    func stand() throws {
        let plan = D8PlanTests.beispielPlan()
        let ids = plan.alleTeile.map(\.id)
        let takes: [Kennung: [AufnahmeTakeEingabe]] = [
            ids[0]: [D8AufnahmeTests.take(1, .gut)],
            ids[1]: [D8AufnahmeTests.take(1, .schlecht, fixiert: true)],
        ]
        let t = Self.bauen(plan: plan, zeiger: 0, takes: takes)
        #expect(t.szenen[0].stand == .fertig)
        #expect(t.szenen[1].stand == .fertig)
        #expect(t.szenen[1].fixiert)
        #expect(!t.szenen[0].fixiert)
        #expect(t.szenen[2].stand == .offen)
        #expect(t.kapitel[0].stand == AufnahmeStellenStand.zusammen([t.szenen[0].stand, t.szenen[1].stand]))
        let zweites = t.szenen[2...3].filter { !$0.knoten.bleibtFuerSpaeter }.map(\.stand)
        #expect(t.kapitel[1].stand == AufnahmeStellenStand.zusammen(zweites))
        // Die Abschnitte tragen den Stand ihrer Szene.
        #expect(t.abschnitte.allSatisfy { $0.stand == t.szenen[1].stand })
    }

    @Test("Mehr Zeit: Die Stellen danach rücken, der Zeiger wird mit zurückgerechnet, davor bleibt alles")
    func mehrZeit() throws {
        let plan = D8PlanTests.beispielPlan()
        let roh = PlanGliederung.bauen(plan: plan, tempo: 150)
        let zweite = try #require(roh.szenen[1].szeneId)
        let zugaben = AufnahmeZugabe.mehrZeit([:], szene: zweite)
        let vorher = Self.bauen(plan: plan, zeiger: 0)
        let nachher = Self.bauen(plan: plan, zeiger: 0, zugaben: zugaben)
        #expect(nachher.gesamtMs == vorher.gesamtMs + AufnahmeZugabe.schrittMs)
        // Davor bleibt alles (nur der Anteil in Promille ändert sich, weil das Ganze länger wird).
        #expect(nachher.szenen[0].knoten == vorher.szenen[0].knoten)
        #expect(nachher.szenen[0].zugabeText == nil)
        #expect(nachher.szenen[1].zugabeText == AufnahmeZugabe.text(ms: AufnahmeZugabe.schrittMs))
        #expect(nachher.szenen[2].knoten.vonMs == vorher.szenen[2].knoten.vonMs + AufnahmeZugabe.schrittMs)
        // Zurückrechnen: Anfang der verschobenen Szene = Anfang im Plan; Zeiger in der Zugabe bleibt am Ende der Szene.
        let neu = AufnahmeZugabe.verschieben(roh, zugaben: zugaben)
        #expect(AufnahmeZugabe.zurueck(ms: neu.szenen[2].vonMs, gliederung: roh, zugaben: zugaben) == roh.szenen[2].vonMs)
        #expect(AufnahmeZugabe.zurueck(ms: neu.szenen[1].bisMs - 1, gliederung: roh, zugaben: zugaben) == roh.szenen[1].bisMs)
        #expect(AufnahmeZugabe.zurueck(ms: neu.szenen[0].vonMs, gliederung: roh, zugaben: zugaben) == 0)
        #expect(AufnahmeZugabe.zurueck(ms: neu.gesamtMs, gliederung: roh, zugaben: zugaben) == roh.gesamtMs)
        #expect(AufnahmeZugabe.zurueck(ms: 5_000, gliederung: roh, zugaben: [:]) == 5_000)
    }

    @Test("Bildhilfen: vier, jede mit Wort, Zeile und Symbol; Schalten ist umkehrbar")
    func bildhilfen() {
        #expect(AufnahmeBildHilfe.imBild.count == 4)
        #expect(Set(AufnahmeBildHilfe.imBild) == Set(AufnahmeBildHilfe.allCases))
        #expect(Set(AufnahmeBildHilfe.allCases.map(\.wort)).count == AufnahmeBildHilfe.allCases.count)
        for hilfe in AufnahmeBildHilfe.allCases {
            #expect(!hilfe.zeile.isEmpty && !hilfe.symbol.isEmpty)
            let an = AufnahmeBildHilfe.umschalten([], hilfe)
            #expect(an == [hilfe])
            #expect(AufnahmeBildHilfe.umschalten(an, hilfe).isEmpty)
        }
    }
}

@Suite("D8 Aufnahme: Voreinstellungen der Kamera-Anzeige")
struct D8AufnahmeKameraVoreinstellungTests {
    @Test("A, A + B, Alle; bei zwei Kameras ohne Doppelte; ohne Kamera leer")
    func voreinstellungen() {
        let drei = AufnahmeKameraAnzeige.voreinstellungen(verfuegbar: [.a, .b, .c])
        #expect(drei.count == 3)
        #expect(drei.map { AufnahmeKameraAnzeige.wahlText(gewaehlt: $0, verfuegbar: [.a, .b, .c]) } == ["A", "A + B", "Alle"])
        let zwei = AufnahmeKameraAnzeige.voreinstellungen(verfuegbar: [.a, .b])
        #expect(zwei.count == 2)
        #expect(AufnahmeKameraAnzeige.voreinstellungen(verfuegbar: [.a]).count == 1)
        #expect(AufnahmeKameraAnzeige.voreinstellungen(verfuegbar: []).isEmpty)
    }
}
