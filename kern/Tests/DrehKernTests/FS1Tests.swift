import Foundation
import Testing
@testable import DrehKern

/// Auftrag FS1: die Logik der Film-Seite (Konzept 13, 3.1–3.5; Rückmeldung 24.12.). Grundlage ist der Plan von Day 13
/// (`beispiele/day13`, unverändert); das Beispiel des Auftrags steht hier: Kapitel 2 heißt „Der Stand“ und liegt an der Werkbank,
/// Szene 2.1 heißt „Wo stehen wir“ und hat drei Abschnitte (a ab Satz 0, b ab Satz 3 mit Kamera B, c ab Satz 6). Alles erfunden.
@Suite("FS1 Film-Seite")
struct FS1Tests {
    // MARK: Hilfen

    static let werkbank = Ort(name: "Werkbank")

    struct Beispiel {
        var video: Video
        var plan: Plan
        var kapitel1: Abschnitt { plan.abschnitte[0] }
        var kapitel2: Abschnitt { plan.abschnitte[1] }
        var szene21: Teil { plan.abschnitte[1].teile[0] }
        var szene22: Teil { plan.abschnitte[1].teile[1] }
        var szene23: Teil { plan.abschnitte[1].teile[2] }
        var abschnittA: TeilAbschnitt { plan.abschnitte[1].teile[0].abschnitte![0] }
        var abschnittB: TeilAbschnitt { plan.abschnitte[1].teile[0].abschnitte![1] }
        var abschnittC: TeilAbschnitt { plan.abschnitte[1].teile[0].abschnitte![2] }
        var orte: [Ort] { [FS1Tests.werkbank] }
    }

    static func beispiel() throws -> Beispiel {
        let day13 = try Day13.laden()
        let video = try #require(day13.videos["day13"])
        var plan = try #require(day13.plaene["day13"])
        plan.abschnitte[1].titel = "Der Stand"
        plan.abschnitte[1].ortId = werkbank.id
        plan.abschnitte[1].teile[0].titel = "Wo stehen wir"
        plan.abschnitte[1].teile[0].abschnitte = [
            TeilAbschnitt(abSatz: 0),
            TeilAbschnitt(abSatz: 3, kameraWunsch: .b),
            TeilAbschnitt(abSatz: 6),
        ]
        return Beispiel(video: video, plan: plan)
    }

    static func raster(_ b: Beispiel) -> SpannenRaster { SpannenRaster.bauen(plan: b.plan, tempo: nil) }

    /// Die Einheit eines Satzes der Szene im Raster.
    static func einheit(_ r: SpannenRaster, szene: Teil, satz: Int) throws -> SpannenEinheit {
        try #require(r.einheiten.first { $0.szeneId == szene.id && $0.satz == satz })
    }

    // MARK: Aufnahme-Spanne: Raster

    @Test func rasterHatDieKleinstenBereicheDerErkennung() throws {
        let b = try Self.beispiel()
        let erkennung = Erkennung.bereiche(plan: b.plan).map { $0.teilId }
        #expect(Self.raster(b).bereiche == erkennung)
    }

    @Test func rasterZerlegtAbschnitteInSaetzeDerSzene() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        let saetze = r.einheiten.filter { $0.szeneId == b.szene21.id }
        #expect(saetze.map { $0.satz } == Array(0..<9).map { Optional($0) })
        let bereiche = saetze.map { $0.bereichId }
        let erwartet = [b.abschnittA.id, b.abschnittA.id, b.abschnittA.id, b.abschnittB.id, b.abschnittB.id, b.abschnittB.id,
                        b.abschnittC.id, b.abschnittC.id, b.abschnittC.id]
        #expect(bereiche == erwartet)
        // Ohne Text (Handlung „Der Riss“) ist die Szene eine Einheit.
        let riss = r.einheiten.filter { $0.szeneId == b.szene22.id }
        #expect(riss.count == 1)
        #expect(riss.first?.satz == nil)
        #expect(riss.first?.bereichId == b.szene22.id)
    }

    @Test func rasterZeitenWieDieGliederung() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        let g = PlanGliederung.bauen(plan: b.plan, tempo: nil)
        let knotenB = try #require(g.abschnitte.first { $0.szeneId == b.szene21.id && $0.nummer == 2 })
        let stellen = try #require(r.stellen(von: b.abschnittB.id))
        #expect(r.einheiten[stellen.lowerBound].vonMs == knotenB.vonMs)
        #expect(r.einheiten[stellen.upperBound].bisMs == knotenB.bisMs)
    }

    // MARK: Aufnahme-Spanne: Anfang

    @Test func ohnePlanKeineSpanne() {
        #expect(AufnahmeSpanne.anfang(plan: nil, tempo: nil, stand: FilmTakeStand()) == nil)
    }

    @Test func planOhneBereicheKeineSpanne() {
        let plan = Plan(videoId: Kennung(), abschnitte: [Abschnitt(titel: "Leer", farbe: 1, zielDauerMs: 0)])
        #expect(AufnahmeSpanne.anfang(plan: plan, tempo: nil, stand: FilmTakeStand()) == nil)
    }

    @Test func anfangIstDerErsteOffeneBereich() throws {
        let b = try Self.beispiel()
        let alle = Self.raster(b).bereiche
        let leer = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand()))
        #expect(leer.bereiche == [alle[0]])
        #expect(leer.vonSelbst)
        // Alles vor Abschnitt b gedreht → die Spanne beginnt bei b.
        let bisB = try #require(alle.firstIndex(of: b.abschnittB.id))
        let stand = FilmTakeStand(gedreht: Set(alle[..<bisB]))
        let spanne = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: stand))
        #expect(spanne.bereiche == [b.abschnittB.id])
    }

    @Test func anfangAllesGedrehtIstDerErsteBereich() throws {
        let b = try Self.beispiel()
        let alle = Self.raster(b).bereiche
        let spanne = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand(gedreht: Set(alle))))
        #expect(spanne.bereiche == [alle[0]])
    }

    // MARK: Aufnahme-Spanne: Gesten

    @Test func antippenErsetztDieSpanneDerApp() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand()))
        spanne.antippen(b.szene23.id)
        #expect(spanne.bereiche == [b.szene23.id])
        #expect(spanne.vonSelbst == false)
    }

    @Test func dieEbeneBestimmtDieGroesse() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        var spanne = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand()))
        spanne.antippen(b.abschnittB.id)
        #expect(spanne.bereiche == [b.abschnittB.id])
        var szene = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand()))
        szene.antippen(b.szene21.id)
        #expect(szene.bereiche == [b.abschnittA.id, b.abschnittB.id, b.abschnittC.id])
        var kapitel = try #require(AufnahmeSpanne.anfang(plan: b.plan, tempo: nil, stand: FilmTakeStand()))
        kapitel.antippen(b.kapitel2.id)
        let imKapitel = SpannenRaster.ohneDoppelte(r.einheiten.filter { $0.kapitelId == b.kapitel2.id }.map { $0.bereichId })
        #expect(kapitel.bereiche == imKapitel)
    }

    @Test func weitereAntippenLaesstDieSpanneWachsen() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittB.id, raster: Self.raster(b)))
        spanne.antippen(b.szene22.id)
        #expect(spanne.bereiche == [b.abschnittB.id, b.abschnittC.id, b.szene22.id])
        // Auch nach vorn, mit allem dazwischen.
        spanne.antippen(b.abschnittA.id)
        #expect(spanne.bereiche == [b.abschnittA.id, b.abschnittB.id, b.abschnittC.id, b.szene22.id])
    }

    @Test func inDieSpanneTippenMachtSieKlein() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.ueber(b.kapitel2.id, raster: Self.raster(b)))
        spanne.antippen(b.abschnittC.id)
        #expect(spanne.bereiche == [b.abschnittC.id])
    }

    @Test func unbekanntesElementAendertNichts() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittB.id, raster: Self.raster(b)))
        let vorher = spanne
        spanne.antippen(Kennung())
        #expect(spanne == vorher)
    }

    @Test func strichRastetAmSatzEin() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        var spanne = try #require(AufnahmeSpanne.ueber(b.szene21.id, raster: r))
        let satz4 = try Self.einheit(r, szene: b.szene21, satz: 4)
        spanne.strichZiehen(.bis, zuMs: satz4.bisMs + 40)
        #expect(spanne.bisMs == satz4.bisMs)
        #expect(spanne.start == SpannenStart(bereichId: b.abschnittA.id, bisBereichId: b.abschnittB.id, bisSatz: 4))
        #expect(spanne.bisHier == SatzStelle(szeneId: b.szene21.id, nachSatz: 4))
        let satz1 = try Self.einheit(r, szene: b.szene21, satz: 1)
        spanne.strichZiehen(.von, zuMs: satz1.vonMs - 40)
        #expect(spanne.vonMs == satz1.vonMs)
        #expect(spanne.start == SpannenStart(bereichId: b.abschnittA.id, bisBereichId: b.abschnittB.id, vonSatz: 1, bisSatz: 4))
    }

    @Test func strichRastetAnDerBereichsgrenzeEin() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittA.id, raster: r))
        let satz5 = try Self.einheit(r, szene: b.szene21, satz: 5)
        spanne.strichZiehen(.bis, zuMs: satz5.bisMs)
        // Ende von b = Ende des Bereichs: kein bis_satz.
        #expect(spanne.start == SpannenStart(bereichId: b.abschnittA.id, bisBereichId: b.abschnittB.id))
        #expect(spanne.bisHier == SatzStelle(szeneId: b.szene21.id, nachSatz: 5))
    }

    @Test func strichUeberholtDenAnderenNie() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittB.id, raster: r))
        let vonVorher = spanne.vonMs
        spanne.strichZiehen(.bis, zuMs: 0)
        #expect(spanne.einheiten.count == 1)
        #expect(spanne.vonMs == vonVorher)
        var zwei = try #require(AufnahmeSpanne.ueber(b.abschnittB.id, raster: r))
        let bisVorher = zwei.bisMs
        zwei.strichZiehen(.von, zuMs: Int.max / 2)
        #expect(zwei.einheiten.count == 1)
        #expect(zwei.bisMs == bisVorher)
    }

    @Test func spanneEndetOhneTextOhneLinie() throws {
        let b = try Self.beispiel()
        let spanne = try #require(AufnahmeSpanne.ueber(b.szene22.id, raster: Self.raster(b)))
        #expect(spanne.bisHier == nil)
        #expect(spanne.start == SpannenStart(bereichId: b.szene22.id))
    }

    @Test func nachStoppRuecktZumNaechstenOffenen() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittB.id, raster: Self.raster(b)))
        spanne.nachStopp(stand: FilmTakeStand(gedreht: [b.abschnittB.id]))
        #expect(spanne.bereiche == [b.abschnittC.id])
        #expect(spanne.vonSelbst)
        // Der nächste Tipp ersetzt die Spanne, die die App gesetzt hat.
        spanne.antippen(b.szene23.id)
        #expect(spanne.bereiche == [b.szene23.id])
    }

    @Test func nachStoppBleibtWennEtwasFehlt() throws {
        let b = try Self.beispiel()
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittB.id, raster: Self.raster(b)))
        let vorher = spanne
        spanne.nachStopp(stand: FilmTakeStand(hoechsterTake: [b.abschnittB.id: 1]))
        #expect(spanne == vorher)
    }

    @Test func nachStoppAmEndeZumErstenOffenenImPlan() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        let alle = r.bereiche
        let letzter = try #require(alle.last)
        var spanne = try #require(AufnahmeSpanne.ueber(letzter, raster: r))
        spanne.nachStopp(stand: FilmTakeStand(gedreht: [letzter]))
        #expect(spanne.bereiche == [alle[0]])
    }

    @Test func ersterOffenerDerSpanne() throws {
        let b = try Self.beispiel()
        let spanne = try #require(AufnahmeSpanne.ueber(b.szene21.id, raster: Self.raster(b)))
        #expect(spanne.ersterOffener(stand: FilmTakeStand()) == b.abschnittA.id)
        #expect(spanne.ersterOffener(stand: FilmTakeStand(gedreht: [b.abschnittA.id])) == b.abschnittB.id)
        let alle: Set<Kennung> = [b.abschnittA.id, b.abschnittB.id, b.abschnittC.id]
        #expect(spanne.ersterOffener(stand: FilmTakeStand(gedreht: alle)) == nil)
    }

    @Test func takeStandAusDerUebersicht() throws {
        let b = try Self.beispiel()
        let leer = GeltendeTakes.uebersicht(plan: b.plan, tempo: nil, drehs: [])
        let stand = FilmTakeStand.aus(leer)
        #expect(stand.gedreht.isEmpty)
        #expect(stand.naechsterTake(b.abschnittB.id) == 1)
        let zwei = FilmTakeStand(hoechsterTake: [b.abschnittB.id: 2])
        #expect(zwei.naechsterTake(b.abschnittB.id) == 3)
        #expect(zwei.hatTake(b.abschnittB.id))
        #expect(zwei.hatTake(b.abschnittA.id) == false)
    }

    // MARK: Aufnahme-Spanne im Ereignis

    @Test func spanneStehtImEreignis() throws {
        let b = try Self.beispiel()
        let r = Self.raster(b)
        var spanne = try #require(AufnahmeSpanne.ueber(b.abschnittA.id, raster: r))
        spanne.antippen(b.abschnittB.id)
        let satz1 = try Self.einheit(r, szene: b.szene21, satz: 1)
        let satz4 = try Self.einheit(r, szene: b.szene21, satz: 4)
        spanne.strichZiehen(.von, zuMs: satz1.vonMs)
        spanne.strichZiehen(.bis, zuMs: satz4.bisMs)
        let s = spanne.start
        var ablauf = KleinerDreh.ablauf(b.plan, art: .dynamisch, teile: [])
        let neu = try ablauf.aufnahmeStarten(bereichId: s.bereichId, erkennung: true, abHier: false, zeitMs: 0,
                                             bisBereichId: s.bisBereichId, vonSatz: s.vonSatz, bisSatz: s.bisSatz)
        let e = try #require(neu.first)
        #expect(e.art == .aufnahmeStart)
        #expect(e.aufnahmeBereichId == b.abschnittA.id)
        #expect(e.aufnahmeBisBereichId == b.abschnittB.id)
        #expect(e.aufnahmeVonSatz == 1)
        #expect(e.aufnahmeBisSatz == 4)
        #expect(e.daten["bis_bereich_id"] == .text(b.abschnittB.id.text))
        #expect(e.daten["von_satz"] == .ganzzahl(1))
        #expect(e.daten["bis_satz"] == .ganzzahl(4))
    }

    @Test func ohneSpanneBleibtDasEreignisWieVorher() throws {
        let b = try Self.beispiel()
        var ablauf = KleinerDreh.ablauf(b.plan, art: .dynamisch, teile: [])
        let neu = try ablauf.aufnahmeStarten(bereichId: b.abschnittB.id, erkennung: true, abHier: false, zeitMs: 0)
        let e = try #require(neu.first)
        #expect(e.daten["bis_bereich_id"] == nil)
        #expect(e.daten["von_satz"] == nil)
        #expect(e.daten["bis_satz"] == nil)
    }

    /// Stopp ist `pause` (FS1): Danach geht die nächste Aufnahme wieder, mit neuer Spanne.
    @Test func nachStoppGehtDieNaechsteAufnahme() throws {
        let b = try Self.beispiel()
        var ablauf = KleinerDreh.ablauf(b.plan, art: .dynamisch, teile: [])
        try ablauf.aufnahmeStarten(bereichId: b.abschnittA.id, erkennung: true, abHier: false, zeitMs: 0)
        let stopp = try ablauf.eingabe(.pause, zeitMs: 5_000)
        #expect(stopp.contains { $0.art == .aufnahmeEnde })
        let zweite = try ablauf.aufnahmeStarten(bereichId: b.abschnittB.id, erkennung: true, abHier: false, zeitMs: 9_000,
                                                bisBereichId: b.abschnittC.id)
        #expect(zweite.first?.aufnahmeBisBereichId == b.abschnittC.id)
    }

    @Test func steuerungGibtDieSpanneWeiter() async throws {
        let b = try Self.beispiel()
        let lauf = DA10Lauf(erkennung: false, plan: b.plan)
        let start = SpannenStart(bereichId: b.abschnittB.id, bisBereichId: b.abschnittC.id, bisSatz: 7)
        await lauf.steuerung.spanneSetzen(start)
        try await lauf.aufnahmeBeginnen()
        let e = try #require(await lauf.alle().first { $0.art == .aufnahmeStart })
        #expect(e.aufnahmeBereichId == b.abschnittB.id)
        #expect(e.aufnahmeBisBereichId == b.abschnittC.id)
        #expect(e.aufnahmeBisSatz == 7)
        #expect(e.aufnahmeVonSatz == nil)
        #expect(e.aufnahmeAbHier)
    }

    // MARK: Leiste (Konzept 13, 3.3, als Tabelle)

    struct LeistenFall {
        var modus: FilmModus
        var phase: SteuerungsPhase?
        var film: Bool
        var spielt: Bool
        var leiste: FilmLeiste
    }

    static let leistenTabelle: [LeistenFall] = [
        LeistenFall(modus: .dreh, phase: nil, film: false, spielt: false, leiste: FilmLeiste(mitte: [.aufnahme])),
        LeistenFall(modus: .dreh, phase: .bereit, film: false, spielt: false, leiste: FilmLeiste(mitte: [.aufnahme])),
        LeistenFall(modus: .dreh, phase: .bereit, film: true, spielt: false, leiste: FilmLeiste(links: .abspielen, mitte: [.aufnahme])),
        LeistenFall(modus: .dreh, phase: .bereit, film: true, spielt: true, leiste: FilmLeiste(links: .anhalten, mitte: [.aufnahme])),
        // Nach Stopp (Pause): Abspielen und Aufnahme.
        LeistenFall(modus: .dreh, phase: .pause, film: true, spielt: false, leiste: FilmLeiste(links: .abspielen, mitte: [.aufnahme])),
        LeistenFall(modus: .dreh, phase: .pause, film: false, spielt: false, leiste: FilmLeiste(mitte: [.aufnahme])),
        LeistenFall(modus: .dreh, phase: .countdown, film: true, spielt: false, leiste: FilmLeiste(mitte: [.stopp])),
        LeistenFall(modus: .dreh, phase: .aufnahme, film: true, spielt: false,
                    leiste: FilmLeiste(links: .nochmal, mitte: [.stopp], rechts: .weiter)),
        LeistenFall(modus: .dreh, phase: .nachlauf, film: false, spielt: false,
                    leiste: FilmLeiste(links: .nochmal, mitte: [.stopp], rechts: .weiter)),
        LeistenFall(modus: .dreh, phase: .fertig, film: true, spielt: false, leiste: FilmLeiste(links: .abspielen, mitte: [.aufnahme])),
        LeistenFall(modus: .schnitt, phase: .bereit, film: true, spielt: false,
                    leiste: FilmLeiste(links: .abspielen, mitte: [.take, .uebergang, .bRoll, .tempo])),
        LeistenFall(modus: .schnitt, phase: nil, film: false, spielt: true,
                    leiste: FilmLeiste(links: .anhalten, mitte: [.take, .uebergang, .bRoll, .tempo])),
    ]

    @Test func leisteAlsTabelle() {
        for fall in Self.leistenTabelle {
            let leiste = FilmLeiste.fuer(modus: fall.modus, phase: fall.phase, filmAmZeiger: fall.film, spielt: fall.spielt)
            #expect(leiste == fall.leiste, "\(fall.modus) \(String(describing: fall.phase)) Film \(fall.film)")
        }
    }

    static var allePhasen: [SteuerungsPhase?] { [nil] + SteuerungsPhase.allCases.map { Optional($0) } }

    @Test func stoppImmerUntenInDerMitte() {
        for phase in Self.allePhasen {
            for film in [false, true] {
                let leiste = FilmLeiste.fuer(modus: .dreh, phase: phase, filmAmZeiger: film, spielt: false)
                if FilmLeiste.laeuft(phase) {
                    #expect(leiste.mitte == [.stopp])
                    #expect(leiste.links != .stopp && leiste.rechts != .stopp)
                } else {
                    #expect(leiste.knoepfe.contains(.stopp) == false)
                }
            }
        }
    }

    @Test func weiterErsetztStoppNie() {
        for phase in Self.allePhasen {
            let leiste = FilmLeiste.fuer(modus: .dreh, phase: phase, filmAmZeiger: true, spielt: false)
            if leiste.knoepfe.contains(.weiter) {
                #expect(leiste.mitte == [.stopp])
                #expect(leiste.rechts == .weiter)
            }
        }
    }

    @Test func befehleAlsTabelle() {
        let tabelle: [(FilmKnopf, SteuerungsPhase?, FilmBefehl)] = [
            (.aufnahme, nil, .steuerung(.neuerDreh)),
            (.aufnahme, .bereit, .steuerung(.starten)),
            (.aufnahme, .pause, .steuerung(.starten)),
            (.aufnahme, .fertig, .steuerung(.neuerDreh)),
            (.aufnahme, .alleBestaetigen, .steuerung(.neuerDreh)),
            (.stopp, .aufnahme, .steuerung(.pause)),
            (.stopp, .countdown, .steuerung(.countdownAbbrechen)),
            (.stopp, .nachlauf, .nachlaufBeenden),
            (.nochmal, .aufnahme, .steuerung(.nochmal)),
            (.weiter, .aufnahme, .steuerung(.weiter)),
            (.abspielen, .pause, .abspielen),
            (.anhalten, .bereit, .anhalten),
            (.take, nil, .werkzeug(.take)),
            (.tempo, .bereit, .werkzeug(.tempo)),
        ]
        for (knopf, phase, befehl) in tabelle {
            #expect(FilmLeiste.befehl(knopf, phase: phase) == befehl, "\(knopf) \(String(describing: phase))")
        }
    }

    /// Kein Knopf ohne Wirkung: Jeder Knopf, der in der Leiste steht, löst etwas aus.
    @Test func jederKnopfInDerLeisteWirkt() {
        for modus in FilmModus.allCases {
            for phase in Self.allePhasen {
                for film in [false, true] {
                    let leiste = FilmLeiste.fuer(modus: modus, phase: phase, filmAmZeiger: film, spielt: false)
                    for knopf in leiste.knoepfe {
                        let befehl = FilmLeiste.befehl(knopf, phase: phase)
                        #expect(befehl != .keiner && befehl != .steuerung(.keiner), "\(modus) \(String(describing: phase)) \(knopf)")
                    }
                }
            }
        }
    }

    // MARK: Bild-Zustände

    @Test func bildZustaende() {
        #expect(FilmBild.bestimmen(phase: .aufnahme, siehtFilm: true, takeAmZeiger: true, kamera: nil, filmDa: []) == .kamera)
        #expect(FilmBild.bestimmen(phase: .countdown, siehtFilm: true, takeAmZeiger: true, kamera: nil, filmDa: []) == .kamera)
        // Nach Stopp bleibt das Bild die Kamera, bis man den Zeiger zieht.
        #expect(FilmBild.bestimmen(phase: .pause, siehtFilm: false, takeAmZeiger: true, kamera: nil, filmDa: [.a]) == .kamera)
        #expect(FilmBild.bestimmen(phase: .pause, siehtFilm: true, takeAmZeiger: false, kamera: .a, filmDa: []) == .titelkarte)
        #expect(FilmBild.bestimmen(phase: .bereit, siehtFilm: true, takeAmZeiger: true, kamera: .b, filmDa: [.a]) == .filmFehlt(.b))
        #expect(FilmBild.bestimmen(phase: .bereit, siehtFilm: true, takeAmZeiger: true, kamera: .a, filmDa: [.a]) == .film)
        #expect(FilmBild.bestimmen(phase: nil, siehtFilm: true, takeAmZeiger: true, kamera: nil, filmDa: []) == .film)
    }

    @Test func satzNurWennDerFilmFehlt() {
        #expect(FilmBild.filmFehlt(.b).satz == "Film von Kamera B kommt noch")
        #expect(FilmBild.film.satz == nil)
        #expect(FilmBild.kamera.satz == nil)
        #expect(FilmBild.titelkarte.satz == nil)
    }

    // MARK: Titelkarte

    @Test func motivAusArtUndOrt() {
        #expect(Titelkarte.motiv(art: .sprechen, draussen: nil) == .person)
        #expect(Titelkarte.motiv(art: .sprechen, draussen: true) == .person)
        #expect(Titelkarte.motiv(art: .bildschirm, draussen: true) == .bildschirm)
        #expect(Titelkarte.motiv(art: .bRoll, draussen: true) == .strasse)
        #expect(Titelkarte.motiv(art: .bRoll, draussen: false) == .zimmer)
        #expect(Titelkarte.motiv(art: .bRoll, draussen: nil) == .zimmer)
        #expect(Titelkarte.motiv(art: .handlung, draussen: true) == .strasse)
        #expect(Titelkarte.motiv(art: .handlung, draussen: nil) == .zimmer)
        #expect(Titelkarte.motiv(art: nil, draussen: nil) == .zimmer)
    }

    @Test func motivHaendeEntfaellt() {
        #expect(TitelkartenMotiv.allCases == [.person, .bildschirm, .strasse, .zimmer])
        #expect(TitelkartenMotiv(rawValue: "haende") == nil)
    }

    @Test func titelkarteDerRiss() throws {
        let b = try Self.beispiel()
        let karte = try #require(Titelkarte.bauen(plan: b.plan, tempo: nil, bereichId: b.szene22.id))
        let g = PlanGliederung.bauen(plan: b.plan, tempo: nil)
        let knoten = try #require(g.szene(b.szene22.id))
        #expect(karte.nummer == "2.2")
        #expect(karte.titel == "Der Riss")
        #expect(karte.zeile == "Handlung · etwa " + DauerText.uhr(ms: knoten.dauerMs) + " · noch nicht gedreht")
        #expect(karte.motiv == .zimmer)
    }

    @Test func titelkarteEinesAbschnitts() throws {
        let b = try Self.beispiel()
        let karte = try #require(Titelkarte.bauen(plan: b.plan, tempo: nil, bereichId: b.abschnittB.id))
        #expect(karte.nummer == "2.1 b")
        #expect(karte.titel == "Wo stehen wir")
        #expect(karte.motiv == .person)
        #expect(Titelkarte.bauen(plan: b.plan, tempo: nil, bereichId: Kennung()) == nil)
    }

    // MARK: Info-Zone

    static func zone(_ b: Beispiel, _ bereich: Kennung?, stand: FilmTakeStand = FilmTakeStand(),
                     lage: InfoZonenLage = .bereit, form: InfoZonenForm = .voll) -> InfoZone {
        InfoZone.bauen(plan: b.plan, video: b.video, tempo: nil, stand: stand, bereichId: bereich, lage: lage, form: form, orte: b.orte)
    }

    static func standDesBeispiels(_ b: Beispiel) -> FilmTakeStand {
        FilmTakeStand(gedreht: [b.abschnittA.id], hoechsterTake: [b.abschnittA.id: 1, b.abschnittB.id: 2])
    }

    /// Das Beispiel des Auftrags: Zeiger in 2.1 b, zwei Takes da, Take 3 ist dran. Name zuerst, darunter die Details;
    /// Kamera B steht nur, weil sie anders ist als im Kapitel; der Ort (Werkbank, vom Kapitel geerbt) nicht (Auftrag FP).
    @Test func beispielDesAuftrags() throws {
        let b = try Self.beispiel()
        let zone = Self.zone(b, b.abschnittB.id, stand: Self.standDesBeispiels(b))
        let g = PlanGliederung.bauen(plan: b.plan, tempo: nil)
        let knotenB = try #require(g.abschnitte.first { $0.szeneId == b.szene21.id && $0.nummer == 2 })
        #expect(zone.name == "Wo stehen wir")
        #expect(zone.ebene == .szene)
        #expect(zone.nummer == "2.1")
        #expect(zone.ueber == "Der Stand")
        #expect(zone.ueberNummer == "2")
        #expect(zone.abschnitt == "b")
        #expect(zone.abschnittAnzahl == 3)
        #expect(zone.take.text == "Take 3")
        #expect(zone.take.vorhandene == 2)
        #expect(zone.neu == [InfoNeu(art: .kamera, text: "Kamera B")])
        let texte = zone.details.map { $0.text }
        let naechster = InfoTake.naechsterVor + "Take 3"
        #expect(texte == ["Abschnitt b von 3", "Sprechen", DauerText.uhr(ms: knotenB.dauerMs), naechster, "Kamera B"])
        #expect(texte.contains("Werkbank") == false)
        #expect(zone.kreise.map { $0.buchstabe } == ["a", "b", "c"])
        #expect(zone.kreise.map { $0.gedreht } == [true, false, false])
        #expect(zone.kreise.map { $0.istDran } == [false, true, false])
        #expect(zone.ohneText == false)
        #expect(zone.hatNeuPlatz)
    }

    @Test func nameIstEineZeile() throws {
        var b = try Self.beispiel()
        b.plan.abschnitte[1].teile[0].titel = "Wo\n stehen   wir "
        #expect(Self.zone(b, b.abschnittB.id).name == "Wo stehen wir")
        #expect(InfoZone.eineZeile(" a \n\n b\tc ") == "a b c")
    }

    /// Auftrag FP: Die Info-Zone zeigt nur, was sich gegenüber dem Kapitel darüber ändert. Am Anfang des Kapitels (2.1 a: Ort und
    /// Kamera wie im Kapitel) und am ersten Bereich (1.1) steht nichts; die Art ist ein eigenes Feld, nie „neu“.
    @Test func neuNurGegenueberDemKapitel() throws {
        let b = try Self.beispiel()
        #expect(Self.zone(b, b.abschnittA.id).neu.isEmpty)
        let erste = try #require(Erkennung.bereiche(plan: b.plan).first?.teilId)
        #expect(Self.zone(b, erste).neu.isEmpty)
        #expect(InfoNeuArt.allCases.contains(.art))
    }

    @Test func ortDerSzeneAndersAlsImKapitel() throws {
        var b = try Self.beispiel()
        let garten = Ort(name: "Garten")
        let orte = [Self.werkbank, garten]
        b.plan.abschnitte[1].teile[1].ortId = garten.id
        // 2.2 im Garten, das Kapitel an der Werkbank: der Ort steht da.
        #expect(InfoZone.neu(plan: b.plan, bereichId: b.szene22.id, orte: orte).contains(InfoNeu(art: .ort, text: "Garten")))
        // Gleicher Ort wie im Kapitel: nicht.
        b.plan.abschnitte[1].teile[1].ortId = Self.werkbank.id
        #expect(InfoZone.neu(plan: b.plan, bereichId: b.szene22.id, orte: orte).contains { $0.art == .ort } == false)
    }

    @Test func neuGleichWieImKapitelBleibtLeer() throws {
        let b = try Self.beispiel()
        // 2.1 c: wieder Kamera D wie im Kapitel → nichts.
        #expect(Self.zone(b, b.abschnittC.id).neu.isEmpty)
        // 1.2: alles wie im Kapitel → leer, der Platz bleibt.
        let zweite = b.kapitel1.teile[1].id
        let zone = Self.zone(b, zweite)
        #expect(zone.neu.isEmpty)
        #expect(zone.hatNeuPlatz)
    }

    @Test func unbekannterOrtWirdNichtGenannt() throws {
        var b = try Self.beispiel()
        b.plan.abschnitte[1].teile[0].ortId = Kennung()
        let zone = Self.zone(b, b.abschnittA.id)
        #expect(zone.neu.contains { $0.art == .ort } == false)
    }

    @Test func abschnittOhneText() throws {
        let b = try Self.beispiel()
        let zone = Self.zone(b, b.szene22.id)
        #expect(zone.name == "Der Riss")
        #expect(zone.nummer == "2.2")
        #expect(zone.ohneText)
        #expect(zone.kreise.isEmpty)
        #expect(zone.abschnitt == nil)
        #expect(zone.art == "Handlung")
        #expect(zone.neu == [InfoNeu(art: .kamera, text: "Kamera B")])
    }

    @Test func aufnahmeLaeuft() throws {
        let b = try Self.beispiel()
        let stand = Self.standDesBeispiels(b)
        let bereit = Self.zone(b, b.abschnittB.id, stand: stand)
        let laeuft = Self.zone(b, b.abschnittB.id, stand: stand, lage: .aufnahme(gelaufenMs: 4_000))
        let g = PlanGliederung.bauen(plan: b.plan, tempo: nil)
        let knotenB = try #require(g.abschnitte.first { $0.szeneId == b.szene21.id && $0.nummer == 2 })
        #expect(laeuft.dauer == DauerText.uhr(ms: 4_000) + " / " + DauerText.uhr(ms: knotenB.dauerMs))
        #expect(laeuft.take.aufnahme)
        #expect(laeuft.take.nummer == bereit.take.nummer)
        // Nur die Zeit und der rote Punkt ändern sich.
        #expect(laeuft.name == bereit.name)
        #expect(laeuft.kreise == bereit.kreise)
        #expect(laeuft.neu == bereit.neu)
        // Länger als geplant: nichts wird zur Warnung.
        let lang = Self.zone(b, b.abschnittB.id, stand: stand, lage: .aufnahme(gelaufenMs: 600_000))
        #expect(lang.dauer == DauerText.uhr(ms: 600_000) + " / " + DauerText.uhr(ms: knotenB.dauerMs))
    }

    @Test func wiedergabeNenntDenTakeImBild() throws {
        let b = try Self.beispiel()
        let zone = Self.zone(b, b.abschnittB.id, stand: Self.standDesBeispiels(b), lage: .wiedergabe(take: 2))
        #expect(zone.take.text == "Take 2")
        #expect(zone.take.imBild)
        #expect(zone.take.aufnahme == false)
    }

    @Test func ohnePlan() throws {
        let b = try Self.beispiel()
        let stand = FilmTakeStand(hoechsterTake: [b.video.id: 4])
        let zone = InfoZone.bauen(plan: nil, video: b.video, tempo: nil, stand: stand, bereichId: nil)
        #expect(zone.ebene == .video)
        #expect(zone.name == InfoZone.eineZeile(b.video.titel))
        #expect(zone.nummer == nil)
        #expect(zone.ueber == nil)
        #expect(zone.kreise.isEmpty)
        #expect(zone.details.map { $0.text } == [InfoTake.naechsterVor + "Take 5"])
    }

    @Test func kapitelOhneSzenen() throws {
        var b = try Self.beispiel()
        let abspann = Abschnitt(titel: "Abspann", farbe: 2, zielDauerMs: 5_000)
        b.plan.abschnitte.append(abspann)
        let zone = Self.zone(b, abspann.id)
        #expect(zone.ebene == .kapitel)
        #expect(zone.name == "Abspann")
        #expect(zone.nummer == String(b.plan.abschnitte.count))
        #expect(zone.ueber == InfoZone.eineZeile(b.video.titel))
        #expect(zone.kreise.isEmpty)
        #expect(zone.neu.isEmpty)
    }

    @Test func allesGedreht() throws {
        let b = try Self.beispiel()
        let stand = FilmTakeStand(gedreht: [b.abschnittA.id, b.abschnittB.id, b.abschnittC.id],
                                  hoechsterTake: [b.abschnittA.id: 1, b.abschnittB.id: 3, b.abschnittC.id: 1])
        let zone = Self.zone(b, b.abschnittB.id, stand: stand)
        #expect(zone.kreise.allSatisfy { $0.gedreht })
        #expect(zone.take.text == "Take 4")
    }

    @Test func querIstEineZeile() throws {
        let b = try Self.beispiel()
        let zone = Self.zone(b, b.abschnittB.id, stand: Self.standDesBeispiels(b), form: .zeile)
        #expect(zone.name == "Wo stehen wir")
        #expect(zone.ueber == nil)
        #expect(zone.art == nil)
        #expect(zone.dauer == nil)
        #expect(zone.neu.isEmpty)
        #expect(zone.hatNeuPlatz == false)
        #expect(zone.kreise.count == 3)
        #expect(zone.details.map { $0.text } == ["Abschnitt b von 3", InfoTake.naechsterVor + "Take 3"])
    }

    @Test func mehrAlsSechsKreiseImFenster() throws {
        var b = try Self.beispiel()
        b.plan.abschnitte[1].teile[0].abschnitte = (0..<9).map { TeilAbschnitt(abSatz: $0) }
        let abschnitte = PlanGliederung.gueltigeAbschnitte(von: b.plan.abschnitte[1].teile[0])
        let mitte = Self.zone(b, abschnitte[5].id)
        #expect(mitte.kreise.map { $0.buchstabe } == ["d", "e", "f", "g", "h"])
        #expect(mitte.weitereDavor)
        #expect(mitte.weitereDanach)
        let vorn = Self.zone(b, abschnitte[0].id)
        #expect(vorn.kreise.map { $0.buchstabe } == ["a", "b", "c"])
        #expect(vorn.weitereDavor == false)
        #expect(vorn.weitereDanach)
        #expect(vorn.abschnittAnzahl == 9)
    }

    @Test func einAbschnittOhneKreise() throws {
        var b = try Self.beispiel()
        b.plan.abschnitte[1].teile[0].abschnitte = [TeilAbschnitt(abSatz: 0)]
        let id = b.plan.abschnitte[1].teile[0].abschnitte![0].id
        let zone = Self.zone(b, id)
        #expect(zone.kreise.isEmpty)
        #expect(zone.abschnitt == nil)
        #expect(zone.details.contains { $0.art == .abschnitt } == false)
    }

    @Test func wemSieFolgt() throws {
        let b = try Self.beispiel()
        let spanne = try #require(AufnahmeSpanne.ueber(b.szene21.id, raster: Self.raster(b)))
        let stand = Self.standDesBeispiels(b)
        let zeiger = b.szene23.id
        // Läuft die Aufnahme: ihr Bereich.
        #expect(InfoZone.folgt(aufnahmeBereich: b.abschnittC.id, bild: .kamera, spanne: spanne, zeiger: zeiger, stand: stand)
            == b.abschnittC.id)
        // Bild = Kamera: der erste Bereich der Spanne, dem noch ein Take fehlt.
        #expect(InfoZone.folgt(aufnahmeBereich: nil, bild: .kamera, spanne: spanne, zeiger: zeiger, stand: stand) == b.abschnittB.id)
        let alles = FilmTakeStand(gedreht: [b.abschnittA.id, b.abschnittB.id, b.abschnittC.id])
        #expect(InfoZone.folgt(aufnahmeBereich: nil, bild: .kamera, spanne: spanne, zeiger: zeiger, stand: alles) == b.abschnittA.id)
        // Bild = Film oder Titelkarte: der Zeiger.
        #expect(InfoZone.folgt(aufnahmeBereich: nil, bild: .film, spanne: spanne, zeiger: zeiger, stand: stand) == zeiger)
        #expect(InfoZone.folgt(aufnahmeBereich: nil, bild: .titelkarte, spanne: spanne, zeiger: zeiger, stand: stand) == zeiger)
        // Ohne Spanne (ohne Plan): der Zeiger.
        #expect(InfoZone.folgt(aufnahmeBereich: nil, bild: .kamera, spanne: nil, zeiger: nil, stand: stand) == nil)
    }

    /// Regel 9: kein Format, kein Datum, keine Ziellänge, keine Hinweis-Sätze.
    @Test func wasNichtInIhrSteht() throws {
        let b = try Self.beispiel()
        let day13 = try Day13.laden()
        let zone = Self.zone(b, b.abschnittB.id, stand: Self.standDesBeispiels(b))
        for text in zone.alleTexte {
            for format in day13.formate { #expect(text.contains(format.name) == false, "\(text)") }
            #expect(text.contains("Ziel") == false, "\(text)")
            #expect(text.contains("%") == false, "\(text)")
        }
        // Eine Uhrzeit steht nur in der Dauer.
        let mitUhr = zone.details.filter { $0.text.contains(":") }
        #expect(mitUhr.map { $0.art } == [.dauer])
    }
}
