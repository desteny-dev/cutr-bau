import SwiftUI
import DrehKern

/// Katalog-Einträge der Dreh-Seite (Auftrag E04): die Aufnahme-Seite am Dreh eines Videos mit einem iPhone. Die Bilder zeichnen
/// dieselbe Ansicht wie die App (`DrehSeitenAnsicht`), nur ohne laufende Steuerung: Der Stand (`DrehSeitenStand`) ist erfunden,
/// alles andere (Zeilen, Knöpfe, Zeiger, Meldung) baut der Kern. Es gibt im Katalog keine Kamera: Das Bild ist der Platzhalter.
/// Ab E07 auch der Dreh mit zwei gekoppelten iPhones (`drehen_kameras*`, Punkte erfunden).
enum KatalogE04 {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("drehen_vor", zustand: "Dreh-Seite vor dem Start, so wie man sie normal sieht: Kamera-Bild groß mit „Optionen“, darunter die Timeline des Videos mit den Takes an den Pillen, die Pille „Alles am Stück“ und der Knopf Start") {
                ansicht(DrehSeitenEingabe(plan: plan, takes: takes, timeline: vorStart, erkennungAn: true, erkennungSichtbar: true))
            },
            eintrag("drehen_laeuft", zustand: "Während des Takes (Ablesen): rote Zeit, der Satz, der dran ist, groß; Knöpfe Pause, Nochmal, Weiter und Merken") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, timeline: mitErkennung(),
                                          erkennungAn: true, erkennungSichtbar: true))
            },
            eintrag("drehen_frei", zustand: "Während des Takes, Frei sprechen: keine Sätze zum Ablesen, nur Stichworte (der Beispiel-Teil hat keine), die Timeline ohne Erkennung (aus bei Frei) und die Knöpfe") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.frei), plan: plan, takes: takes, textModus: .frei,
                                          timeline: ohneErkennung(), erkennungAn: false, erkennungSichtbar: true))
            },
            // Auftrag DA12: Erkennung der Takes in der Dreh-Seite und die freie Timeline.
            eintrag("drehen_erkennung_an", zustand: "Takes von selbst erkennen ist an: Zwei Takes stehen fest, der dritte läuft noch (vorläufig, gestrichelt); an den Pillen steht, wie viele Takes sie haben") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, timeline: mitErkennung(),
                                          erkennungAn: true, erkennungSichtbar: true))
            },
            eintrag("drehen_erkennung_aus", zustand: "Takes von selbst erkennen ist aus: Die Timeline zeigt nur die Pillen und den Zeiger, die Takes entstehen erst aus den Tipps auf Nochmal, Weiter und Merken") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, timeline: ohneErkennung(),
                                          erkennungAn: false, erkennungSichtbar: true))
            },
            eintrag("drehen_erkennung_menue", zustand: "Menü „Optionen“ mit dem Schalter „Takes von selbst erkennen“ (Aus/An) neben Kamera, Ablesen/Frei und Text") {
                ansicht(DrehSeitenEingabe(plan: plan, takes: takes, timeline: vorStart, erkennungAn: true, erkennungSichtbar: true),
                        menueOffen: true)
            },
            eintrag("drehen_zoom_nah", zustand: "Timeline herangezoomt (zwei Finger auseinander, um die Stelle zwischen den Fingern): wenige Pillen, dafür breit, mit dem Text des Takes; waagrecht wischen verschiebt, der Zeiger läuft mit") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, timeline: mitErkennung(),
                                          erkennungAn: true, erkennungSichtbar: true, zoomPunkte: 60, zoomUmMs: 9_000))
            },
            eintrag("drehen_zoom_raus", zustand: "Timeline ganz herausgezoomt (so beginnt sie): das ganze Video auf einen Blick, die Pillen schmal") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, timeline: mitErkennung(),
                                          erkennungAn: true, erkennungSichtbar: true))
            },
            eintrag("drehen_pause_neustart", zustand: "Nach einem Absturz oder Neustart: Der Dreh steht auf Pause beim zweiten Teil, darüber der Satz „App neu gestartet …“, Weiterdrehen mit Start") {
                ansicht(DrehSeitenEingabe(stand: neustart, plan: plan, takes: takes, meldung: DrehKern.DrehSeite.meldung(fehler: nil, stand: neustart)))
            },
            eintrag("drehen_optionen", zustand: "Menü „Optionen“ vor dem Start: Kamera Vorne/Hinten, Ablesen/Frei sprechen, Takes von selbst erkennen, Text klein/mittel/groß und Dreh beenden – nur was wirkt") {
                ansicht(DrehSeitenEingabe(plan: plan, takes: takes, timeline: vorStart, erkennungAn: true, erkennungSichtbar: true),
                        menueOffen: true)
            },
            eintrag("drehen_optionen_im_dreh", zustand: "Menü „Optionen“ während des Takes: ohne Kamera-Wechsel (geht nur vor dem Start), mit dem Schalter für die Erkennung (gilt ab der nächsten Aufnahme), Text und Dreh beenden") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, timeline: mitErkennung(),
                                          erkennungAn: true, erkennungSichtbar: true), menueOffen: true)
            },
            eintrag("drehen_durchlauf", zustand: "Nach dem letzten Weiter: die Bilanz des Drehs, die Teile mit ihren Takes, Knöpfe Von vorn, Nochmal (schlechte Teile) und Weiter (schließt die Seite)") {
                ansicht(DrehSeitenEingabe(stand: fertig, plan: plan, takes: takes))
            },
            // Auftrag E07: der Dreh mit den gekoppelten Kameras (die Punkte kommen in der App aus der Kopplung).
            eintrag("drehen_kameras", zustand: "Dreh mit zwei iPhones während des Takes: oben A (dieses iPhone, sein Bild) und B (die zweite Kamera, ruhige Fläche mit Buchstabe), beide nehmen auf; darunter Satz, Timeline und Knöpfe wie beim Dreh allein") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, geraete: kameras(bWeg: false, nimmtAuf: true)))
            },
            eintrag("drehen_kameras_weg", zustand: "Kamera B fällt mitten im Take aus: ihr Punkt zeigt „!“ (nicht erreichbar, nimmt weiter auf), der Take der Regie läuft weiter; kommt B wieder, holt die Regie ihre Clips nach") {
                ansicht(DrehSeitenEingabe(stand: laeuft(.ablesen), plan: plan, takes: takes, geraete: kameras(bWeg: true, nimmtAuf: true)))
            },
            eintrag("drehen_kameras_fehlt", zustand: "Vor dem Start fehlt Kamera B: Der Dreh wartet nicht länger, über dem Knopf Start steht „B nicht erreichbar“; Start dreht trotzdem, B macht mit, sobald sie wieder da ist") {
                ansicht(DrehSeitenEingabe(stand: bFehlt, plan: plan, takes: takes, meldung: DrehKern.DrehSeite.meldung(fehler: nil, stand: bFehlt),
                                          geraete: kameras(bWeg: true, nimmtAuf: false)))
            },
        ]
    }

    // MARK: - Beispiel (erfunden)

    private static var plan: Plan { KatalogAufnahme.Beispiel.plan }
    private static var takes: [Kennung: [AufnahmeTakeEingabe]] { KatalogAufnahme.Beispiel.takes }

    /// DA12: Die freie Timeline, gebaut vom Kern auf demselben Weg wie in der App (`DrehSeite.timelineStand`), mit erfundenen Takes.
    private static var vorStart: DrehTimelineStand {
        DrehKern.DrehSeite.beispielTimeline(plan: plan, tempo: nil, fest: [KatalogAufnahme.Beispiel.elon], vorlaeufig: nil, laeuft: false)
    }

    /// Zwei feste Takes (Elon, Raketen), ein vorläufiger (Raketen), der Zeiger steht dort.
    private static func mitErkennung() -> DrehTimelineStand {
        DrehKern.DrehSeite.beispielTimeline(
            plan: plan, tempo: nil, fest: [KatalogAufnahme.Beispiel.elon, KatalogAufnahme.Beispiel.raketen],
            vorlaeufig: KatalogAufnahme.Beispiel.raketen)
    }

    /// Ohne Erkennung: keine Chips, der Zeiger steht beim Teil „Elon“.
    private static func ohneErkennung() -> DrehTimelineStand {
        DrehKern.DrehSeite.beispielTimeline(
            plan: plan, tempo: nil, fest: [KatalogAufnahme.Beispiel.elon], vorlaeufig: nil, erkennung: false,
            zeigerBereich: KatalogAufnahme.Beispiel.elon)
    }

    /// Take 3 des ersten Teils, zweiter Satz.
    private static func laeuft(_ modus: DrehTextModus) -> DrehSeitenStand {
        DrehSeitenStand(
            phase: .aufnahme, teilId: KatalogAufnahme.Beispiel.elon, teilNummer: 1, satz: 1, takeNummer: 3,
            zeitText: DauerText.uhr(ms: 7_000), textModus: modus)
    }

    /// Nach einem Neustart der App: Pause vor Take 2 des zweiten Teils, mit dem Satz der Steuerung.
    private static var neustart: DrehSeitenStand {
        DrehSeitenStand(
            phase: .pause, teilId: KatalogAufnahme.Beispiel.raketen, teilNummer: 2, satz: 0, takeNummer: 2,
            hinweis: SteuerungsSaetze.neuGestartet)
    }

    /// Auftrag E07: zwei iPhones, A ist die Regie (dieses iPhone, sein Bild ist gewählt), B die zweite Kamera. Die Zustände
    /// rechnet der Kern (`KameraWerte`); `bWeg`: B ist nicht erreichbar.
    private static func kameras(bWeg: Bool, nimmtAuf: Bool) -> [AufnahmeGeraet] {
        let laeuft: AufnahmeKameraStand = nimmtAuf ? .nimmtAuf : .bereit
        let a = AufnahmeGeraet(buchstabe: .a, name: "A", istRegie: true, stand: laeuft, zustand: zustand(akku: 78, nimmtAuf: nimmtAuf),
                               bildGewaehlt: true)
        let b = AufnahmeGeraet(buchstabe: .b, name: "B", istRegie: false, stand: bWeg ? .weg : laeuft,
                               zustand: zustand(akku: 64, nimmtAuf: nimmtAuf))
        return [a, b]
    }

    private static func zustand(akku: Int, nimmtAuf: Bool) -> GeraetZustand {
        let messung = KameraZustand(
            akkuProzent: akku, laedt: false, speicherFreiBytes: 80_000_000_000, hitze: .normal, verloreneBilder: 0, nimmtAuf: nimmtAuf)
        return KameraWerte.geraetZustand(messung, lage: .quer, kameraBereit: true)
    }

    /// Vor dem Start, B fehlt: der Satz der Kopplung (Kern: `RegieAblauf.wegText`).
    private static var bFehlt: DrehSeitenStand {
        DrehSeitenStand(
            phase: .bereit, teilId: KatalogAufnahme.Beispiel.elon, teilNummer: 1, satz: 0, takeNummer: 1,
            hinweis: RegieAblauf.wegText(.b, nimmtAuf: false))
    }

    private static var fertig: DrehSeitenStand {
        DrehSeitenStand(phase: .fertig, bilanzText: "0:42 aufgenommen · 4 Takes in 3 Teilen")
    }

    // MARK: - Hilfe

    @MainActor
    private static func ansicht(_ eingabe: DrehSeitenEingabe, menueOffen: Bool = false) -> DrehSeitenAnsicht {
        DrehSeitenAnsicht(eingabe: eingabe, bild: AnyView(AufnahmeBildPlatzhalter()), aktionen: DrehSeitenAktionen(),
                          menueOffen: menueOffen)
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Dreh-Seite", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
