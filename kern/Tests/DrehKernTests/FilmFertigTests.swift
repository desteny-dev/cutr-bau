import Foundation
import Testing
@testable import DrehKern

// Auftrag FP2: die Film-Seite ganz fertig. Stücke anfassen (wählen, ziehen, Knöpfe), eine Timeline mit gemerktem Maßstab,
// Abspielen am Zeiger, Stichworte am Stück. Erwartete Zahlen kommen aus dem Code (Lagen der Stücke, Takes), nicht aus dem Kopf.

@Suite("Auftrag FP2: Film-Seite fertig")
struct FilmFertigTests {
    // MARK: Das Beispiel aus dem Auftrag

    @Test("Losfilmen: drei Stücke, drittes an den Anfang, „Einstieg“, zweites löschen und zurück, Zeiger mitten ins erste, Schnitt gleich")
    func beispielAusDemAuftrag() async throws {
        let video = OPHilfe.video()
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        let lauf = DA10Lauf(erkennung: false, plan: erstes.plan)
        var gespeichert: [Schritt] = erstes.schritte

        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: erstes.teil.id))
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hallo und willkommen")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()

        let zweites = Losfilmen.neuesStueck(plan: erstes.plan, video: video, nach: erstes.teil.id)
        gespeichert += zweites.schritte
        #expect(await lauf.steuerung.planErsetzen(zweites.plan))
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: zweites.teil.id))
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hier ist die Werkstatt mit allen Werkzeugen")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()

        let drittes = Losfilmen.neuesStueck(plan: zweites.plan, video: video, nach: zweites.teil.id)
        gespeichert += drittes.schritte
        #expect(await lauf.steuerung.planErsetzen(drittes.plan))
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: drittes.teil.id))
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Worum es heute geht")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()

        var plan = try #require(OPHilfe.anwenden(gespeichert, auf: nil))
        #expect(OPHilfe.ids(plan) == [erstes.teil.id, zweites.teil.id, drittes.teil.id])

        // Das dritte an den Anfang ziehen: Es fällt an Stelle 0, weil seine Mitte vor der Mitte des ersten steht.
        let ereignisse = await lauf.alle()
        let drehs = [DrehMitEreignissen(dreh: lauf.dreh, ereignisse: ereignisse)]
        let takes = TakeAbleitung.takes(drehs)
        let vorher = FilmLosReihe(FilmSeite.losStuecke(plan: plan, takes: takes))
        let erstesLage = try #require(vorher.lage(erstes.teil.id))
        let stelle = vorher.zielStelle(drittes.teil.id, mitteMs: erstesLage.mitteMs - 1)
        #expect(stelle == 0)
        let verschoben = try #require(Losfilmen.verschieben(plan: plan, teil: drittes.teil.id, zuStelle: stelle))
        plan = verschoben.plan
        gespeichert.append(verschoben.schritt)
        let umbenannt = try #require(Losfilmen.umbenennen(plan: plan, teil: drittes.teil.id, titel: "Einstieg"))
        plan = umbenannt.plan
        gespeichert.append(umbenannt.schritt)
        #expect(OPHilfe.titel(plan) == ["Einstieg", "Stück 1", "Stück 2"])

        // Das zweite (jetzt an Stelle 2) löschen und zurückholen.
        let geloescht = try #require(Losfilmen.loeschen(plan: plan, teil: zweites.teil.id))
        #expect(OPHilfe.ids(geloescht.plan) == [drittes.teil.id, erstes.teil.id])
        let zurueck = try #require(Losfilmen.zurueckholen(plan: geloescht.plan, geloescht: geloescht))
        plan = zurueck.plan
        gespeichert += [geloescht.schritt, zurueck.schritt]
        #expect(OPHilfe.ids(plan) == [drittes.teil.id, erstes.teil.id, zweites.teil.id])
        // Gespeichert und neu geladen: dieselbe Reihenfolge, derselbe Name.
        let geladen = try #require(OPHilfe.anwenden(gespeichert, auf: nil))
        #expect(geladen == plan)

        // Die Timeline zeigt die Stücke mit ihrem Namen in dieser Reihenfolge.
        let stuecke = FilmSeite.losStuecke(plan: plan, takes: takes)
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        let reihe0 = FilmSeite.bauen(FilmSeitenEingabe(plan: nil, video: video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung,
                                                      phase: .pause, freiStuecke: stuecke)).reihe
        #expect(reihe0.zeilen.first?.map { $0.name } == ["Einstieg", "Stück 1", "Stück 2"])

        // Vergrößern: Der Maßstab wird gemerkt und kommt nach dem Neustart wieder.
        var merker = FilmMerker()
        merker.massstab = merker.massstab.gezoomt(3)
        let wieder = FilmMerker.lesen(merker.daten)
        #expect(wieder.massstab == merker.massstab)
        #expect(wieder.massstab.punkteJeSekunde > SchnittMassstab.anfang)

        // Zeiger mitten ins erste Stück („Einstieg“): gewählt ist es, Abspielen beginnt genau dort in seinem Take.
        let lage = FilmLosReihe(stuecke)
        let einstieg = try #require(lage.lage(drittes.teil.id))
        let mitte = einstieg.mitteMs
        sitzung.zeigerZiehen(zuMs: mitte, stuecke: stuecke)
        #expect(sitzung.stueck == drittes.teil.id)
        let spiel = try #require(FilmSeite.spielStelle(sitzung, takes: takes, stuecke: stuecke))
        #expect(spiel.take.teilId == drittes.teil.id)
        #expect(spiel.abMs == mitte - einstieg.vonMs)
        #expect(spiel.abMs > 0)
        let stand = FilmSeite.bauen(FilmSeitenEingabe(plan: nil, video: video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung,
                                                     phase: .pause, freiStuecke: stuecke))
        #expect(stand.reihe.zeigerMs == mitte)
        #expect(stand.stueckKnoepfe == FilmStueckKnopf.allCases)

        // Auf Schnitt: derselbe Film in derselben Reihenfolge, dieselbe Stelle (hin und zurück).
        let clips = OPHilfe.clips(ereignisse, dreh: lauf.dreh)
        let film = FilmBau.bauen(plan: plan, drehs: drehs, clips: clips, geraete: [],
                                 vorhandeneDateien: Set(clips.map { $0.dateiname })).film
        #expect(film.stuecke.map { $0.teilId } == OPHilfe.ids(plan))
        let filmMs = try #require(FilmBruecke.filmMs(losMs: mitte, stuecke: stuecke, film: film))
        let position = try #require(film.position(beiMs: filmMs))
        #expect(film.stuecke[position.stueck].teilId == drittes.teil.id)
        let zurueckMs = try #require(FilmBruecke.losMs(filmMs: filmMs, stuecke: stuecke, film: film))
        #expect(abs(zurueckMs - mitte) <= 1)
    }

    // MARK: Einzelne Regeln

    static func stuecke(_ dauern: [Int]) -> [FilmFreiStueck] {
        dauern.map { FilmFreiStueck(id: Kennung(), dauerMs: $0) }
    }

    @Test("Ziehen: Ein Stück fällt dorthin, wo seine Mitte unter den übrigen steht")
    func zielStelleBeimZiehen() {
        let s = Self.stuecke([4_000, 6_000, 8_000])
        let r = FilmLosReihe(s)
        let mitten = r.lagen.map { $0.mitteMs }
        // Das erste ganz nach hinten.
        #expect(r.zielStelle(s[0].id, mitteMs: r.gesamtMs) == 2)
        // Das erste kaum bewegt: bleibt an Stelle 0.
        #expect(r.zielStelle(s[0].id, mitteMs: mitten[0] + 1) == 0)
        // Das letzte hinter die Mitte des ersten: Stelle 1.
        #expect(r.zielStelle(s[2].id, mitteMs: mitten[0] + 1) == 1)
        #expect(r.zielStelle(s[2].id, mitteMs: 0) == 0)
    }

    @Test("Das Stück an einer Stelle; hinter dem letzten keins")
    func stueckAnDerStelle() throws {
        let s = Self.stuecke([4_000, 0, 6_000])
        let r = FilmLosReihe(s)
        // Ein Stück ohne Take ist 1 ms lang (wie in der Reihe).
        #expect(r.lagen[1].bisMs - r.lagen[1].vonMs == 1)
        let drin = try #require(r.stueck(beiMs: r.lagen[2].vonMs + 10))
        #expect(drin.id == s[2].id)
        #expect(drin.imStueckMs == 10)
        #expect(r.stueck(beiMs: r.gesamtMs) == nil)
        #expect(r.stueck(beiMs: -1) == nil)
    }

    @Test("Zeiger ohne Plan: geklemmt, wählt das Stück darunter, hinter dem letzten keins; Antippen setzt ihn an den Anfang")
    func zeigerOhnePlan() {
        let s = Self.stuecke([4_000, 6_000])
        let r = FilmLosReihe(s)
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        sitzung.zeigerZiehen(zuMs: r.gesamtMs + 9_000, stuecke: s)
        #expect(sitzung.zeigerMs == r.gesamtMs)
        #expect(sitzung.stueck == nil)
        sitzung.zeigerZiehen(zuMs: -5, stuecke: s)
        #expect(sitzung.zeigerMs == 0)
        #expect(sitzung.stueck == s[0].id)
        sitzung.stueckAntippen(s[1].id, stuecke: s)
        #expect(sitzung.zeigerMs == r.lagen[1].vonMs)
        #expect(sitzung.siehtFilm)
    }

    @Test("Reihe ohne Plan: Beim Live-Bild steht der Zeiger hinter dem gewählten Stück (dort kommt die nächste Aufnahme hin)")
    func zeigerHinterDemGewaehlten() {
        let s = Self.stuecke([4_000, 6_000, 2_000])
        let r = FilmLosReihe(s)
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        func reihe() -> FilmReihe {
            FilmSeite.bauen(FilmSeitenEingabe(plan: nil, video: OPHilfe.video(), tempo: nil, stand: FilmTakeStand(), sitzung: sitzung,
                                              phase: .pause, freiStuecke: s)).reihe
        }
        #expect(reihe().zeigerMs == r.gesamtMs)
        sitzung.stueckWaehlen(s[0].id)
        #expect(reihe().zeigerMs == r.lagen[0].bisMs)
        #expect(!sitzung.siehtFilm)
    }

    @Test("Knöpfe am gewählten Stück: nur ohne Plan, mit Wahl, nicht während der Aufnahme")
    func knoepfeAmStueck() {
        let s = Self.stuecke([4_000])
        #expect(FilmStueckKnopf.fuer(plan: nil, gewaehlt: s[0].id, stuecke: s, phase: .pause) == FilmStueckKnopf.allCases)
        #expect(FilmStueckKnopf.fuer(plan: nil, gewaehlt: nil, stuecke: s, phase: .pause).isEmpty)
        #expect(FilmStueckKnopf.fuer(plan: nil, gewaehlt: Kennung(), stuecke: s, phase: .pause).isEmpty)
        for phase in [SteuerungsPhase.countdown, .aufnahme, .nachlauf] {
            #expect(FilmStueckKnopf.fuer(plan: nil, gewaehlt: s[0].id, stuecke: s, phase: phase).isEmpty)
        }
        let plan = Losfilmen.neuesStueck(plan: nil, video: OPHilfe.video()).plan
        #expect(FilmStueckKnopf.fuer(plan: plan, gewaehlt: s[0].id, stuecke: s, phase: .pause).isEmpty)
    }

    static func take(_ teil: Kennung, nummer: Int, dauer: Int, urteil: TakeUrteil? = nil) -> Take {
        Take(teilId: teil, drehId: Kennung(), clip: nummer, clipStartMs: 0, vonMs: 0, bisMs: dauer, urteil: urteil, sicher: true,
             nummer: nummer)
    }

    @Test("Abspielen ohne Plan: hinter dem letzten Stück das gewählte von vorn; Takes-Blatt zeigt die des gewählten Stücks")
    func abspielenHinterDemLetzten() throws {
        let s = Self.stuecke([4_000, 6_000])
        let takes = [Self.take(s[0].id, nummer: 1, dauer: 4_000), Self.take(s[1].id, nummer: 1, dauer: 6_000)]
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        sitzung.zeigerZiehen(zuMs: FilmLosReihe(s).gesamtMs, stuecke: s)
        let letztes = try #require(FilmSeite.spielStelle(sitzung, takes: takes, stuecke: s))
        #expect(letztes.take.teilId == s[1].id)
        #expect(letztes.abMs == 0)
        sitzung.stueckWaehlen(s[0].id)
        #expect(FilmSeite.spielStelle(sitzung, takes: takes, stuecke: s)?.take.teilId == s[0].id)
        #expect(FilmSeite.takesAmZeiger(sitzung, takes: takes).map { $0.teilId } == [s[0].id])
    }

    @Test("Abspielen mit Plan: Die Stelle im Bereich wird gleichmäßig auf den Take umgerechnet")
    func abspielenMitPlan() throws {
        let a = try FPTests.acht()
        let take = Self.take(a.stueck(1), nummer: 1, dauer: 20_000, urteil: .gut)
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let raster = try #require(sitzung.spanne?.raster)
        let stellen = try #require(raster.stellen(von: a.stueck(1)))
        let von = raster.einheiten[stellen.lowerBound].vonMs
        let bis = raster.einheiten[stellen.upperBound].bisMs
        let mitte = von + (bis - von) / 2
        sitzung.zeigerZiehen(zuMs: mitte)
        let spiel = try #require(FilmSeite.spielStelle(sitzung, takes: [take], stuecke: []))
        #expect(spiel.abMs == FilmBruecke.umrechnen(mitte, von: (von, bis), nach: (0, take.dauerMs)))
        #expect(spiel.abMs > 0 && spiel.abMs < take.dauerMs)
        // Am Anfang des Bereichs: vom Anfang des Takes.
        sitzung.zeigerZiehen(zuMs: von)
        #expect(FilmSeite.spielStelle(sitzung, takes: [take], stuecke: [])?.abMs == 0)
    }

    @Test("Stichworte gehören zum Stück: gespeichert mit dem Plan, leere Zeilen fallen weg, schon notierte gehen ins neue Stück")
    func stichworteAmStueck() throws {
        let video = OPHilfe.video()
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video, stichworte: [" Begrüßung ", "", "Werkstatt"])
        #expect(erstes.teil.stichworte == ["Begrüßung", "Werkstatt"])
        let plan = try #require(OPHilfe.anwenden(erstes.schritte, auf: nil))
        #expect(plan.alleTeile[0].stichworte == ["Begrüßung", "Werkstatt"])
        let neu = try #require(Losfilmen.stichworte(plan: plan, teil: erstes.teil.id, zeilen: ["Frage", "  "]))
        #expect(neu.plan.alleTeile[0].stichworte == ["Frage"])
        let geladen = try #require(OPHilfe.anwenden(erstes.schritte + [neu.schritt], auf: nil))
        #expect(geladen.alleTeile[0].stichworte == ["Frage"])
        // Nichts geändert oder unbekanntes Stück: kein Schritt.
        #expect(Losfilmen.stichworte(plan: neu.plan, teil: erstes.teil.id, zeilen: ["Frage"]) == nil)
        #expect(Losfilmen.stichworte(plan: neu.plan, teil: Kennung(), zeilen: ["X"]) == nil)
        // Ein Stück mit Stichworten bekommt trotzdem das Gehörte als Text.
        #expect(Losfilmen.istLeeresStueck(neu.plan.alleTeile[0]))
    }

    @Test("Maßstab im Merker: in den Grenzen, alte Daten ohne Maßstab nehmen den Anfang")
    func massstabImMerker() throws {
        #expect(FilmMerker(punkteJeSekunde: 1).punkteJeSekunde == SchnittMassstab.kleinst)
        #expect(FilmMerker(punkteJeSekunde: 1e9).punkteJeSekunde == SchnittMassstab.groesst)
        let alt = try #require(#"{"schriftStufe":2,"kameraSeite":"hinten","bildHilfen":[]}"#.data(using: .utf8))
        let gelesen = FilmMerker.lesen(alt)
        #expect(gelesen.schriftStufe == 2)
        #expect(gelesen.punkteJeSekunde == SchnittMassstab.anfang)
        let kaputt = try #require(#"{"punkteJeSekunde":"viel"}"#.data(using: .utf8))
        #expect(FilmMerker.lesen(kaputt).punkteJeSekunde == SchnittMassstab.anfang)
    }

    @Test("Bilder der Dreh-Timeline: Stücke mit Datei liegen, wo die Timeline sie zeigt, ohne Überlappung")
    func drehFilmBilder() throws {
        let s = Self.stuecke([4_000, 6_000, 2_000])
        let e = FilmSeitenEingabe(plan: nil, video: OPHilfe.video(), tempo: nil, stand: FilmTakeStand(),
                                  sitzung: FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand()), freiStuecke: s)
        let reihe = FilmSeite.bauen(e).reihe
        let stellen = [s[0].id: DateiStelle(dateiname: "a.mov", vonMs: 1_000, bisMs: 5_000),
                       s[2].id: DateiStelle(dateiname: "c.mov", vonMs: 0, bisMs: 2_000)]
        let film = FilmSeite.drehFilm(reihe, stellen: stellen)
        #expect(film.dauerMs == reihe.gesamtMs)
        #expect(film.stuecke.map { $0.teilId } == [s[0].id, s[2].id])
        let r = FilmLosReihe(s)
        #expect(film.stuecke.map { $0.filmVonMs } == [r.lagen[0].vonMs, r.lagen[2].vonMs])
        let bild = try #require(film.bild(beiMs: r.lagen[2].vonMs + 500))
        #expect(bild.dateiname == "c.mov")
        // Das Stück ohne Datei bekommt keine Bilder (die Timeline zeigt es leer).
        let stellen2 = film.bildStellen(abstandMs: 1_000)
        #expect(!stellen2.contains { $0.filmMs >= r.lagen[1].vonMs && $0.filmMs < r.lagen[1].bisMs })
    }

    @Test("Bild-Takes: ohne Plan der letzte, mit Plan der letzte gute")
    func bildTakes() {
        let teil = Kennung()
        let takes = [Self.take(teil, nummer: 1, dauer: 1_000, urteil: .gut), Self.take(teil, nummer: 2, dauer: 1_000, urteil: .nochmal)]
        #expect(FilmSeite.bildTakes(takes, ohnePlan: true)[teil]?.nummer == 2)
        #expect(FilmSeite.bildTakes(takes, ohnePlan: false)[teil]?.nummer == 1)
    }

    @Test("„Nochmal“ am gewählten Stück, bevor in dieser Sitzung gedreht wurde: ein neuer Dreh, dasselbe Stück")
    func nochmalOhneDreh() {
        #expect(Losfilmen.befehl(knopf: .nochmal, phase: nil) == LosfilmBefehl(befehl: .neuerDreh, neuesStueck: false))
        #expect(Losfilmen.befehl(knopf: .start, phase: nil) == LosfilmBefehl(befehl: .neuerDreh, neuesStueck: true))
    }

    // MARK: Nachtrag FP2

    @Test("Eine Stelle, ein Stand: Info-Zone und Titelkarte sagen dasselbe; mit Take im Bild beide den Take")
    func eineStelleEinStand() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        sitzung.zeigerZiehen(zuMs: 0)
        let leer = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(leer.bild == .titelkarte)
        let karte = try #require(leer.titelkarte)
        #expect(karte.zeile.hasSuffix(Titelkarte.nochNichtGedreht))
        #expect(leer.infoKurz?.hasSuffix(Titelkarte.nochNichtGedreht) == true)
        let zone = try #require(leer.info)
        #expect(zone.details.first { $0.art == .take }?.text == Titelkarte.nochNichtGedreht)
        #expect(leer.infoKurz?.contains("Take") == false)

        // Mit einem Take am Zeiger: keine Titelkarte, oben der Take.
        let stand = FPTests.gedreht([a.stueck(1)])
        let mitTake = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: stand))
        #expect(mitTake.titelkarte == nil)
        #expect(mitTake.infoKurz == mitTake.info?.take.text)
        #expect(mitTake.infoKurz?.contains(Titelkarte.nochNichtGedreht) == false)
    }

    @Test("Der Knopf neben einem Fehler ist kurz genug für eine Zeile")
    func loesungKurz() {
        for loesung in FilmLoesung.allCases where loesung != .einstellungen {
            #expect(loesung.wort.count <= 10)
        }
        #expect(FilmLoesung.nochmalVersuchen.wort == "Erneut")
    }

    @Test("Abschnitte stehen nur bei der gewählten Szene; Kapitel und Szenen immer")
    func abschnitteNurBeimGewaehlten() throws {
        var a = try FPTests.acht()
        a.plan.abschnitte[0].teile[0].abschnitte = [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1)]
        a.plan.abschnitte[1].teile[0].abschnitte = [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1)]
        let raster = SpannenRaster.bauen(plan: a.plan, tempo: nil)
        func abschnitte(_ sitzung: FilmSitzung) -> [FilmReiheStueck] {
            FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand())).reihe.zeilen
                .first { $0.first?.ebene == .abschnitt } ?? []
        }
        func vonMs(_ id: Kennung) throws -> Int { raster.einheiten[try #require(raster.stellen(von: id)).lowerBound].vonMs }
        func bisMs(_ id: Kennung) throws -> Int { raster.einheiten[try #require(raster.stellen(von: id)).upperBound].bisMs }

        // Am Anfang ist die erste Szene gewählt: nur ihre zwei Abschnitte, alle innerhalb der Szene.
        let erste = a.plan.abschnitte[0].teile[0].id
        let sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let liste = abschnitte(sitzung)
        #expect(liste.count == 2)
        let von = try vonMs(erste)
        let bis = try bisMs(erste)
        #expect(liste.allSatisfy { $0.vonMs >= von && $0.bisMs <= bis })

        // Die fünfte Szene antippen: jetzt ihre Abschnitte, die der ersten nicht mehr.
        let fuenfte = a.plan.abschnitte[1].teile[0].id
        var andere = sitzung
        andere.antippen(fuenfte)
        let neu = abschnitte(andere)
        #expect(neu.count == 2)
        let von5 = try vonMs(fuenfte)
        #expect(neu.allSatisfy { $0.vonMs >= von5 })
        let reihe = FilmSeite.bauen(FPTests.eingabe(a, andere, stand: FilmTakeStand())).reihe
        #expect(reihe.zeilen.first?.first?.ebene == .kapitel)
        #expect(reihe.zeilen.count == 3)
    }

    @Test("Im Schnitt weiß die Seite, ob der Dreh eine Text-Zone hätte (Bild an derselben Stelle); die laufende Zeit nur bei Aufnahme")
    func schnittKenntDenDreh() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        let dreh = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(dreh.text != nil)
        #expect(dreh.drehMitText)
        #expect(dreh.aufnahmeZeit == nil)
        sitzung.modusWechseln(.schnitt)
        let schnitt = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(schnitt.text == nil)
        #expect(schnitt.drehMitText == dreh.drehMitText)

        var laeuft = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        _ = laeuft.aufnahmeBeginnt(stand: FilmTakeStand())
        let live = FilmLive(bereichId: a.stueck(1), satz: 0, gelaufenMs: 12_000)
        let aufnahme = FilmSeite.bauen(FPTests.eingabe(a, laeuft, stand: FilmTakeStand(), phase: .aufnahme, live: live))
        #expect(aufnahme.aufnahmeZeit == DauerText.uhr(ms: 12_000))
        #expect(aufnahme.schalterFrei == false)
    }

    @Test("Laufender Dreh: neue Aufnahmen und Änderungen aus dem Schnitt gelten zusammen, nichts doppelt")
    func laufenderDrehVereint() {
        let dreh = Dreh(videoId: Kennung(), nummer: 1, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))
        func e(_ zeit: Int) -> Ereignis { Ereignis(drehId: dreh.id, geraetId: Kennung(), zeitMs: zeit, art: .aufnahmeStart) }
        let alt = e(0), neu = e(10), schnitt = e(5)
        let vereint = DrehSeite.mitLaufendem(
            [DrehMitEreignissen(dreh: dreh, ereignisse: [alt, schnitt])],
            laufend: DrehMitEreignissen(dreh: dreh, ereignisse: [alt, neu]))
        #expect(vereint.count == 1)
        #expect(vereint.first?.ereignisse == [alt, neu, schnitt])
        // Noch nicht in den Daten: Der Dreh kommt dazu.
        #expect(DrehSeite.mitLaufendem([], laufend: vereint.first).count == 1)
    }
}
