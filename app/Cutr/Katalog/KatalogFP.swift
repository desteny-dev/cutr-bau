import SwiftUI
import DrehKern

/// Katalog-Einträge zu Auftrag FP: die Film-Seite (Dreh | Schnitt), nur dunkel. Die Bilder zeichnen dieselbe Ansicht wie die App
/// (`FilmSeitenAnsicht`); was sie zeigt, rechnet der Kern aus einer erfundenen Eingabe (`FilmSeite.bauen`). Es gibt im Katalog keine
/// Kamera: Das Bild ist der Platzhalter. Der Plan ist der kleine Beispiel-Plan (`KatalogFP.Beispiel`), das erste Stück ist gedreht.
enum KatalogFP {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("film_vor", zustand: "Vor dem Dreh, so wie man sie normal sieht: oben die Bild-Box, darunter die Karte mit Timeline (das erste Stück gedreht, der Zeiger auf dem ersten ungedrehten), Info-Zone mit Take-Feld und dem Text, unten die Leiste mit dem Aufnahme-Knopf") {
                ansicht(eingabe(vor()))
            },
            eintrag("film_kamera_startet", zustand: "Die Kamera startet noch und Aufnahme ist schon getippt: Der Knopf zeigt, dass die Aufnahme gleich von selbst beginnt (kein Knopf ist tot)") {
                ansicht(eingabe(vorgemerkt(), kamera: .startet))
            },
            eintrag("film_aufnahme", zustand: "Während der Aufnahme: rote Zeit im Bild, die Seite ist zum Ablesen da (Timeline schmal, Text groß), der Satz der Stimme hell, unten Nochmal, Stopp an der Stelle des Aufnahme-Knopfs, Weiter") {
                ansicht(eingabe(aufnahme(), phase: .aufnahme,
                                live: FilmLive(bereichId: Beispiel.raketen, satz: 0, gelaufenMs: 4_000)))
            },
            eintrag("film_danach", zustand: "Nach dem Stopp: das Gedrehte ist abgehakt, der Zeiger steht auf dem nächsten ungedrehten Stück; unten Abspielen und Aufnahme") {
                ansicht(eingabe(danach(), stand: zweiGedreht, phase: .pause))
            },
            eintrag("film_ansehen", zustand: "Ansehen: Das erste Stück ist angetippt und spielt (im Bild der Film, die Kamera klein), der Knopf Anhalten") {
                ansicht(eingabe(ansehen(), stand: zweiGedreht, phase: .pause, spielt: true))
            },
            eintrag("film_fehler", zustand: "Die Kamera kam nicht: ein kurzer Satz und der Knopf, der es behebt") {
                ansicht(eingabe(vor(), kamera: .fehlt, problem: FilmProblem.kameraKommtNicht))
            },
            eintrag("film_wiederaufgenommen", zustand: "Nach dem Neustart: Die App wurde beim Drehen beendet, was aufgenommen war, ist behalten, und das steht da") {
                ansicht(eingabe(danach(), stand: zweiGedreht, phase: .pause, problem: FilmProblem.wiederaufgenommen))
            },
            eintrag("film_ohne_plan", zustand: "Ohne Plan (losfilmen): der Name des Videos, wie viele Stücke es gibt, das nächste Stück im Feld rechts, die Reihe der Stücke und die Stichworte zum Tippen; unten Abspielen und Aufnahme") {
                ansicht(ohnePlan(), mitPlan: false, stichworte: stichworte)
            },
            eintrag("film_zwei_iphones", zustand: "Dreh mit zwei iPhones während der Aufnahme: oben die Wahl A und B (A ist dieses iPhone, sein Bild ist gewählt), sonst wie allein") {
                ansicht(eingabe(aufnahme(), phase: .aufnahme, geraete: kameras(),
                                live: FilmLive(bereichId: Beispiel.raketen, satz: 0, gelaufenMs: 4_000)))
            },
            eintrag("film_takes", zustand: "Das Take-Feld ist angetippt: Statt des Textes stehen die Takes am Zeiger da, der Haken zeigt den im Film; wischen löscht") {
                ansicht(eingabe(ansehen(), stand: zweiGedreht, phase: .pause), takes: takeZeilen, takesOffen: true)
            },
            eintrag("film_kamera_blatt", zustand: "Der Knopf mit den Werten öffnet das Kamera-Blatt; unter „Mehr“ stehen Codec und Farbe") {
                ansicht(eingabe(vor()), kameraBlatt: kameraBlatt(), kameraZeile: .codec)
            },
            eintrag("film_schliessen_frage", zustand: "Lange auf die rote Zeit gedrückt: die kurze Frage, ob die Aufnahme behalten und geschlossen werden soll") {
                ansicht(eingabe(aufnahme(), phase: .aufnahme,
                                live: FilmLive(bereichId: Beispiel.raketen, satz: 0, gelaufenMs: 4_000)),
                        schliessenFrage: true)
            },
            eintrag("film_stueck_gewaehlt", zustand: "Losfilmen, das zweite Stück ist angetippt: ein Rahmen um das Stück, rechts Stück 2 (seine Takes liegen hinter dem Feld)") {
                ansicht(ohnePlan(gewaehlt: Beispiel.kennung(52)), mitPlan: false, stichworte: stichworte)
            },
            eintrag("film_stueck_ziehen", zustand: "Losfilmen, das erste Stück wird nach langem Drücken gezogen: es hebt sich ab und liegt schon hinter dem zweiten (Auftrag FP2)") {
                ansicht(ohnePlan(gewaehlt: Beispiel.kennung(51)), mitPlan: false, stichworte: stichworte,
                        zug: StueckZug(id: Beispiel.kennung(51), um: 120))
            },
            eintrag("film_timeline_gross", zustand: "Die Timeline mit zwei Fingern vergrößert: dieselben Stücke breiter, die Namen ganz lesbar, Bilder in den gedrehten Stücken; derselbe Maßstab gilt im Schnitt (Auftrag FP2)") {
                ansicht(eingabe(danach(), stand: zweiGedreht, phase: .pause), massstab: SchnittMassstab(punkteJeSekunde: 120))
            },
            eintrag("film_schnitt", zustand: "Umgeschaltet auf Schnitt: derselbe Bildschirm, der Film steht oben, darunter die Schnitt-Fläche ohne Info-Zone") {
                ansicht(eingabe(schnitt(), stand: zweiGedreht, phase: .pause), schnitt: AnyView(schnittSeite()),
                        sicherer: FilmSicherer(aktiv: true))
            },
            eintrag("film_schnitt_sichern_laeuft", zustand: "SI: Film sichern läuft: oben rechts neben Dreh | Schnitt der Ring mit dem Fortschritt (40 %) um das Stopp-Zeichen, darunter „Lass Cutr offen, bis der Film fertig ist.“ und Abbrechen") {
                ansicht(eingabe(schnitt(), stand: zweiGedreht, phase: .pause), schnitt: AnyView(schnittSeite()),
                        sicherer: FilmSicherer(still: .baut, fortschritt: 0.4))
            },
            eintrag("film_schnitt_sichern_fertig", zustand: "SI: Film gesichert: oben rechts ein Haken, darunter ganz zu sehen „Der Film liegt in Fotos.“, In Fotos ansehen und ✕") {
                ansicht(eingabe(schnitt(), stand: zweiGedreht, phase: .pause), schnitt: AnyView(schnittSeite()),
                        sicherer: FilmSicherer(still: .fertig, aktiv: true, gesichertMs: 12_000, gesichertFilmMs: 12_000))
            },
            eintrag("film_schnitt_sichern_fehler", zustand: "SI: Film sichern ging nicht: oben rechts ein Ausrufezeichen, darunter ganz zu sehen der deutsche Satz, Nochmal versuchen und ✕") {
                ansicht(eingabe(schnitt(), stand: zweiGedreht, phase: .pause), schnitt: AnyView(schnittSeite()),
                        sicherer: FilmSicherer(still: .fehler(FilmSichernText.fotosGingNicht), aktiv: true))
            },
        ]
    }

    // MARK: - Beispiel (erfunden)

    private static var plan: Plan { Beispiel.plan }

    private static var video: Video {
        Video(id: plan.videoId, kanalId: Beispiel.kennung(9), titel: "Garagen-Firmen", angelegtAm: BeispielDaten.jetzt)
    }

    /// Das erste Stück ist gedreht (ein Take).
    private static var einGedreht: FilmTakeStand {
        FilmTakeStand(gedreht: [Beispiel.elon], hoechsterTake: [Beispiel.elon: 1])
    }

    /// Nach der Aufnahme: auch das zweite Stück ist gedreht.
    private static var zweiGedreht: FilmTakeStand {
        FilmTakeStand(gedreht: [Beispiel.elon, Beispiel.raketen],
                      hoechsterTake: [Beispiel.elon: 2, Beispiel.raketen: 1])
    }

    private static func vor() -> FilmSitzung { FilmSitzung(plan: plan, tempo: nil, stand: einGedreht) }

    private static func vorgemerkt() -> FilmSitzung {
        var s = vor()
        s.vormerken()
        return s
    }

    private static func aufnahme() -> FilmSitzung {
        var s = vor()
        s.aufnahmeBeginnt(stand: einGedreht)
        return s
    }

    private static func danach() -> FilmSitzung {
        var s = aufnahme()
        s.nachStopp(stand: zweiGedreht)
        return s
    }

    private static func ansehen() -> FilmSitzung {
        var s = danach()
        s.antippen(Beispiel.elon)
        s.abspielen(filmAmZeiger: true)
        return s
    }

    private static func schnitt() -> FilmSitzung {
        var s = danach()
        s.modusWechseln(.schnitt)
        return s
    }

    private static func eingabe(_ sitzung: FilmSitzung, stand: FilmTakeStand? = nil, phase: SteuerungsPhase? = .bereit,
                                kamera: FilmKameraLage = .bereit, problem: FilmProblem? = nil, geraete: [AufnahmeGeraet]? = nil,
                                live: FilmLive? = nil, spielt: Bool = false) -> FilmSeitenEingabe {
        let punkte = geraete ?? [einIPhone(nimmtAuf: phase == .aufnahme)]
        return FilmSeitenEingabe(
            plan: plan, video: video, tempo: nil, stand: stand ?? einGedreht, sitzung: sitzung, phase: phase, live: live, kamera: kamera,
            problem: problem, geraete: punkte, bildKamera: .a, filmDa: Set(punkte.map { $0.buchstabe }), spielt: spielt,
            textModus: .ablesen)
    }

    /// Ohne Plan: zwei Stücke sind gefilmt, die Kamera ist bereit für das nächste; mit `gewaehlt` ist dieses Stück angetippt.
    private static func ohnePlan(gewaehlt: Kennung? = nil) -> FilmSeitenEingabe {
        let stuecke = [
            FilmFreiStueck(id: Beispiel.kennung(51), dauerMs: 12_000),
            FilmFreiStueck(id: Beispiel.kennung(52), dauerMs: 7_500),
        ]
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        if let gewaehlt { sitzung.stueckWaehlen(gewaehlt) }
        return FilmSeitenEingabe(
            plan: nil, video: video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung,
            phase: .pause, geraete: [einIPhone(nimmtAuf: false)], freiStuecke: stuecke, freiStichworte: stichworte)
    }

    private static var stichworte: [String] { ["Begrüßung", "Werkstatt zeigen", "Frage an die Zuschauer"] }

    private static var takeZeilen: [DrehTakeZeile] {
        [
            DrehTakeZeile(id: "take_2", takeId: Beispiel.kennung(62), bereichId: Beispiel.elon, nummer: 2, titel: "Take 2",
                          dauer: DauerText.uhr(ms: 9_500), imFilm: true, hinweis: nil),
            DrehTakeZeile(id: "take_1", takeId: Beispiel.kennung(61), bereichId: Beispiel.elon, nummer: 1, titel: "Take 1",
                          dauer: DauerText.uhr(ms: 11_000), imFilm: false, hinweis: nil),
        ]
    }

    /// Dieses iPhone allein (für seine Warnungen; die Wahl der Kamera steht dann nicht da).
    static func einIPhone(nimmtAuf: Bool) -> AufnahmeGeraet {
        AufnahmeGeraet(buchstabe: .a, name: "Dieses iPhone", istRegie: true, stand: nimmtAuf ? .nimmtAuf : .bereit,
                       zustand: zustand(akku: 78, nimmtAuf: nimmtAuf), bildGewaehlt: true)
    }

    /// Zwei iPhones, A ist die Regie (dieses iPhone, sein Bild ist gewählt), B die zweite Kamera; beide nehmen auf.
    private static func kameras() -> [AufnahmeGeraet] {
        let a = AufnahmeGeraet(buchstabe: .a, name: "A", istRegie: true, stand: .nimmtAuf, zustand: zustand(akku: 78, nimmtAuf: true),
                               bildGewaehlt: true)
        let b = AufnahmeGeraet(buchstabe: .b, name: "B", istRegie: false, stand: .nimmtAuf, zustand: zustand(akku: 64, nimmtAuf: true))
        return [a, b]
    }

    private static func zustand(akku: Int, nimmtAuf: Bool) -> GeraetZustand {
        let messung = KameraZustand(
            akkuProzent: akku, laedt: false, speicherFreiBytes: 80_000_000_000, hitze: .normal, verloreneBilder: 0, nimmtAuf: nimmtAuf)
        return KameraWerte.geraetZustand(messung, lage: .quer, kameraBereit: true)
    }

    /// Die erfundene Kamera mit drei Linsen hinten, die als eine arbeiten (gerechnet nach der Regel des Kerns, `KameraBedienung.nachgebaut`).
    @MainActor
    static func kameraBlatt() -> KameraBlattDaten {
        let bedienung = KameraBedienung.nachgebaut(KameraBeispiel.verbundHinten, start: nil, laeuft: { false })
        return KameraBlattDaten(stand: KameraBlattStand(bedienung: bedienung), seite: .hinten, seiteWechseln: nil)
    }

    /// Der Schnitt aus dem Beispiel des Kerns (ohne Dateien: kein Spieler, Speichern tut nichts).
    @MainActor
    private static func schnittSeite() -> some View {
        let beispiel = SchnittBeispiel.bauen()
        let bearbeitung = SchnittBearbeitung(beispiel.stand)
        let arbeit = SchnittArbeit(
            bearbeitung: bearbeitung, spieler: FilmSpieler(still: bearbeitung.ansicht.film, positionMs: 0), filmOrdner: nil,
            speichern: { _, _ in }, uhr: { SchnittBeispiel.jetzt(0) }, sicherer: nil)
        return SchnittSeite(videoId: KatalogVideoSeite.teilsGedrehtesVideo(), arbeit: arbeit, sichernOben: false)
    }

    // MARK: - Hilfe

    @MainActor
    private static func ansicht(_ eingabe: FilmSeitenEingabe, mitPlan: Bool = true, stichworte: [String] = [],
                                takes: [DrehTakeZeile] = [], takesOffen: Bool = false, kameraBlatt: KameraBlattDaten? = nil,
                                kameraZeile: KameraFeld? = nil, schliessenFrage: Bool = false,
                                schnitt: AnyView? = nil, massstab: SchnittMassstab = SchnittMassstab(),
                                zug: StueckZug? = nil, sicherer: FilmSicherer? = nil) -> FilmSeitenAnsicht {
        FilmSeitenAnsicht(
            stand: FilmSeite.bauen(eingabe), mitPlan: mitPlan, kamera: AnyView(AufnahmeBildPlatzhalter()),
            film: AnyView(AufnahmeBildPlatzhalter()), stichworte: stichworte, takes: takes,
            laufMs: { eingabe.live?.gelaufenMs ?? 0 }, kameraBlatt: kameraBlatt, schnitt: schnitt, massstab: massstab,
            sicherer: sicherer, aktionen: FilmSeitenAktionen(wenden: {}), takesOffenVorgabe: takesOffen, kameraBlattVorgabe: kameraZeile,
            schliessenFrageVorgabe: schliessenFrage, zugVorgabe: zug)
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Film-Seite", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }

    // MARK: - Beispiel-Plan (erfunden)

    /// Ein kleiner Plan mit festen Kennungen, damit die Bilder jedes Mal gleich aussehen (früher auch auf der Aufnahme-Seite).
    enum Beispiel {
        static func kennung(_ nummer: Int) -> Kennung {
            let ende = (nummer < 10 ? "0" : "") + String(nummer)
            return Kennung(text: "e7a0b1c2-0000-4000-8000-0000000000" + ende) ?? Kennung()
        }

        static let elon = kennung(11)
        static let raketen = kennung(12)
        /// Der kürzeste Teil (D7): 2,5 Sekunden, der Name ist länger, als der Balken breit ist.
        static let kurz = kennung(13)
        static let bill = kennung(21)
        static let windows = kennung(22)

        static var plan: Plan {
            Plan(
                id: kennung(1), videoId: kennung(2),
                abschnitte: [
                    Abschnitt(
                        id: kennung(3), titel: "SpaceX", farbe: 0, zielDauerMs: 60_000,
                        teile: [
                            Teil(
                                id: elon, titel: "Elon", art: .sprechen,
                                text: [
                                    "Elon Musk gründete SpaceX im Jahr zweitausendzwei.",
                                    "Die ersten Raketen explodierten, bevor sie die Erde verließen.",
                                ],
                                abschnitte: [
                                    TeilAbschnitt(id: kennung(31), titel: "Die Gründung", abSatz: 0),
                                    TeilAbschnitt(id: kennung(32), titel: nil, abSatz: 1),
                                ]),
                            Teil(
                                id: raketen, titel: "Raketen", art: .sprechen,
                                text: ["Heute landen Raketen wieder auf der Erde und fliegen gleich noch einmal."]),
                            Teil(id: kurz, titel: "Landung der ersten Rakete", art: .bRoll, festeDauerMs: 2_500),
                        ]),
                    Abschnitt(
                        id: kennung(4), titel: "Microsoft", farbe: 1, zielDauerMs: 40_000,
                        teile: [
                            Teil(
                                id: bill, titel: "Bill", art: .sprechen,
                                text: ["Bill Gates gründete Microsoft in einer Garage in Albuquerque."]),
                            Teil(
                                id: windows, titel: "Windows", art: .sprechen,
                                text: ["Mit Windows kam der Computer in fast jedes Wohnzimmer."]),
                        ]),
                ])
        }
    }
}
