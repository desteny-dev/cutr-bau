import SwiftUI
import DrehKern

/// Katalog-Einträge zu Auftrag FP: die Film-Seite (Dreh | Schnitt), nur dunkel. Die Bilder zeichnen dieselbe Ansicht wie die App
/// (`FilmSeitenAnsicht`); was sie zeigt, rechnet der Kern aus einer erfundenen Eingabe (`FilmSeite.bauen`). Es gibt im Katalog keine
/// Kamera: Das Bild ist der Platzhalter. Der Plan ist der kleine Beispiel-Plan (`KatalogAufnahme.Beispiel`), das erste Stück ist gedreht.
enum KatalogFP {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("film_vor", zustand: "Vor dem Dreh, so wie man sie normal sieht: Info-Zeile, großes Kamerabild, der Text am Objektiv, die Timeline mit dem ersten Stück gedreht und dem Zeiger auf dem ersten ungedrehten, unten der große Aufnahme-Knopf") {
                ansicht(eingabe(vor()))
            },
            eintrag("film_kamera_startet", zustand: "Die Kamera startet noch und Aufnahme ist schon getippt: Der Knopf zeigt, dass die Aufnahme gleich von selbst beginnt (kein Knopf ist tot)") {
                ansicht(eingabe(vorgemerkt(), kamera: .startet))
            },
            eintrag("film_aufnahme", zustand: "Während der Aufnahme: rote Zeit in der Info-Zeile, der Satz der Stimme mit der roten gestrichelten Linie, die Spanne in der Timeline, der Stopp-Knopf an der Stelle des Aufnahme-Knopfs") {
                ansicht(eingabe(aufnahme(), phase: .aufnahme,
                                live: FilmLive(bereichId: KatalogAufnahme.Beispiel.raketen, satz: 0, gelaufenMs: 4_000)))
            },
            eintrag("film_danach", zustand: "Nach dem Stopp: das Gedrehte ist gefüllt, der Zeiger steht auf dem nächsten ungedrehten Stück; daneben Abspielen und Nochmal, Weiter als eigener Knopf") {
                ansicht(eingabe(danach(), stand: zweiGedreht, phase: .pause))
            },
            eintrag("film_ansehen", zustand: "Ansehen: Das erste Stück ist angetippt und spielt (statt der Kamera der Film; im Katalog die ruhige Fläche), der Knopf Anhalten") {
                ansicht(eingabe(ansehen(), stand: zweiGedreht, phase: .pause, spielt: true))
            },
            eintrag("film_fehler", zustand: "Die Kamera kam nicht: ein kurzer Satz und der Knopf, der es behebt") {
                ansicht(eingabe(vor(), kamera: .fehlt, problem: FilmProblem.kameraKommtNicht))
            },
            eintrag("film_wiederaufgenommen", zustand: "Nach dem Neustart: Die App wurde beim Drehen beendet, was aufgenommen war, ist behalten, und das steht da") {
                ansicht(eingabe(danach(), stand: zweiGedreht, phase: .pause, problem: FilmProblem.wiederaufgenommen))
            },
            eintrag("film_ohne_plan", zustand: "Ohne Plan (losfilmen): großes Bild, darunter die Reihe der Stücke mit „Neu“, der Stift für Stichworte; Abspielen und Nochmal, weil es schon Stücke gibt") {
                ansicht(ohnePlan(), mitPlan: false, stichworte: stichworte)
            },
            eintrag("film_zwei_iphones", zustand: "Dreh mit zwei iPhones während der Aufnahme: oben die Wahl A und B (A ist dieses iPhone, sein Bild ist gewählt), sonst wie allein") {
                ansicht(eingabe(aufnahme(), phase: .aufnahme, geraete: kameras(),
                                live: FilmLive(bereichId: KatalogAufnahme.Beispiel.raketen, satz: 0, gelaufenMs: 4_000)))
            },
            eintrag("film_takes", zustand: "Das Blatt „Takes“ (Liste | Raster) mit den Takes am Zeiger; während des Drehs gibt es kein Takes-Fenster") {
                ansicht(eingabe(ansehen(), stand: zweiGedreht, phase: .pause), takes: takeZeilen, blatt: .takes)
            },
            eintrag("film_kamera_blatt", zustand: "Das Kamera-Zeichen öffnet das Kamera-Blatt (Auftrag KE): Auflösung, Bilder/s, Codec, Farbe; vorn/hinten ist ein eigener Tipp") {
                ansicht(eingabe(vor()), kameraBlatt: kameraBlatt(), kameraGruppe: .bild)
            },
            eintrag("film_schliessen_frage", zustand: "✕ während der Aufnahme: die kurze Frage, ob die Aufnahme behalten und geschlossen werden soll") {
                ansicht(eingabe(aufnahme(), phase: .aufnahme,
                                live: FilmLive(bereichId: KatalogAufnahme.Beispiel.raketen, satz: 0, gelaufenMs: 4_000)),
                        schliessenFrage: true)
            },
            eintrag("film_schnitt", zustand: "Umgeschaltet auf Schnitt: derselbe Bildschirm, der Film steht an derselben Stelle, darunter die Schnitt-Fläche") {
                ansicht(eingabe(schnitt(), stand: zweiGedreht, phase: .pause), schnitt: AnyView(schnittSeite()))
            },
        ]
    }

    // MARK: - Beispiel (erfunden)

    private static var plan: Plan { KatalogAufnahme.Beispiel.plan }

    private static var video: Video {
        Video(id: plan.videoId, kanalId: KatalogAufnahme.Beispiel.kennung(9), titel: "Garagen-Firmen", angelegtAm: BeispielDaten.jetzt)
    }

    /// Das erste Stück ist gedreht (ein Take).
    private static var einGedreht: FilmTakeStand {
        FilmTakeStand(gedreht: [KatalogAufnahme.Beispiel.elon], hoechsterTake: [KatalogAufnahme.Beispiel.elon: 1])
    }

    /// Nach der Aufnahme: auch das zweite Stück ist gedreht.
    private static var zweiGedreht: FilmTakeStand {
        FilmTakeStand(gedreht: [KatalogAufnahme.Beispiel.elon, KatalogAufnahme.Beispiel.raketen],
                      hoechsterTake: [KatalogAufnahme.Beispiel.elon: 2, KatalogAufnahme.Beispiel.raketen: 1])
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
        s.antippen(KatalogAufnahme.Beispiel.elon)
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

    /// Ohne Plan: zwei Stücke sind gefilmt, die Kamera ist bereit für das nächste.
    private static func ohnePlan() -> FilmSeitenEingabe {
        let stuecke = [
            FilmFreiStueck(id: KatalogAufnahme.Beispiel.kennung(51), dauerMs: 12_000),
            FilmFreiStueck(id: KatalogAufnahme.Beispiel.kennung(52), dauerMs: 7_500),
        ]
        return FilmSeitenEingabe(
            plan: nil, video: video, tempo: nil, stand: FilmTakeStand(), sitzung: FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand()),
            phase: .pause, geraete: [einIPhone(nimmtAuf: false)], freiStuecke: stuecke, freiStichworte: stichworte)
    }

    private static var stichworte: [String] { ["Begrüßung", "Werkstatt zeigen", "Frage an die Zuschauer"] }

    private static var takeZeilen: [FilmTakeZeile] {
        [
            FilmTakeZeile(id: "t1", titel: "Take 1", dauer: DauerText.uhr(ms: 11_000), gut: false),
            FilmTakeZeile(id: "t2", titel: "Take 2", dauer: DauerText.uhr(ms: 9_500), gut: true),
        ]
    }

    /// Dieses iPhone allein (für seine Warnungen; die Wahl der Kamera steht dann nicht da).
    private static func einIPhone(nimmtAuf: Bool) -> AufnahmeGeraet {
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

    /// Die erfundene Kamera mit drei Linsen hinten (gerechnet nach der Regel des Kerns, `KameraBedienung.nachgebaut`).
    @MainActor
    private static func kameraBlatt() -> KameraBlattDaten {
        let bedienung = KameraBedienung.nachgebaut(KameraBeispiel.dreiHinten, start: nil, laeuft: { false })
        return KameraBlattDaten(stand: KameraBlattStand(bedienung: bedienung), seite: .hinten, seiteWechseln: { _ in })
    }

    /// Der Schnitt aus dem Beispiel des Kerns (ohne Dateien: kein Spieler, Speichern tut nichts).
    @MainActor
    private static func schnittSeite() -> some View {
        let beispiel = SchnittBeispiel.bauen()
        let bearbeitung = SchnittBearbeitung(beispiel.stand)
        let arbeit = SchnittArbeit(
            bearbeitung: bearbeitung, spieler: FilmSpieler(still: bearbeitung.ansicht.film, positionMs: 0), filmOrdner: nil,
            speichern: { _, _ in }, uhr: { SchnittBeispiel.jetzt(0) }, sicherer: nil)
        return SchnittSeite(videoId: KatalogVideoSeite.teilsGedrehtesVideo(), arbeit: arbeit)
    }

    // MARK: - Hilfe

    @MainActor
    private static func ansicht(_ eingabe: FilmSeitenEingabe, mitPlan: Bool = true, stichworte: [String] = [],
                                takes: [FilmTakeZeile] = [], blatt: FilmBlatt? = nil, kameraBlatt: KameraBlattDaten? = nil,
                                kameraGruppe: KameraGruppe? = nil, schliessenFrage: Bool = false,
                                schnitt: AnyView? = nil) -> FilmSeitenAnsicht {
        FilmSeitenAnsicht(
            stand: FilmSeite.bauen(eingabe), mitPlan: mitPlan, kamera: AnyView(AufnahmeBildPlatzhalter()), stichworte: stichworte,
            takes: takes, kameraBlatt: kameraBlatt, schnitt: schnitt, aktionen: FilmSeitenAktionen(), blattVorgabe: blatt,
            kameraBlattVorgabe: kameraGruppe, schliessenFrageVorgabe: schliessenFrage)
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
}
