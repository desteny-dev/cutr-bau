import SwiftUI
import DrehKern

/// Katalog-Einträge der Aufnahme-Seite (Auftrag D6, Punkt 8; D8, Punkt 7): die Seite „wie DaVinci mitten im Dreh“ mit den drei Bereichen
/// Kameras, Timeline und Text – je einer groß –, dazu das Pop-up zum Take, die Wiedergabe, das Kamera-Menü „A ▾“ und die Probe-Seite.
/// Es gibt im Katalog keine Kamera: Das Bild ist der Platzhalter. Alle Werte (Zeilen, Knöpfe, Warnungen, Info-Texte, Timeline,
/// Durchlauf) baut der Kern aus erfundenen Beispiel-Werten; hier steht keine Regel.
enum KatalogAufnahme {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        var alle: [KatalogEintrag] = seite
        alle.append(contentsOf: probe)
        return alle
    }

    @MainActor
    private static var seite: [KatalogEintrag] {
        [
            eintrag("aufnahme_vor", zustand: "Vor dem Take, so wie man sie normal sieht: Kameras groß, Timeline und Text klein, oben links „Kapitel 1 · Szene 1 · Abschnitt 1 · Take 2“, oben rechts „A ▾“, über dem Start die Pille „Alles am Stück“") {
                AufnahmeSeite(daten: daten(.vor, start: AufnahmeStart(zeigerMs: 4_000), takeNummer: 2))
            },
            eintrag("aufnahme_klein", zustand: "Alles klein, während des Takes: dünne Pillen je Ebene mit Zeiger, der Text mit der aktuellen Zeile groß und den Nachbarn klein und grau; drei Kameras als 2 + 1, B mit „!“") {
                AufnahmeSeite(
                    daten: daten(
                        .waehrend, start: AufnahmeStart(gross: .kameras, zeigerMs: elonZweiterSatzMs(), kameras: [.a, .b, .c]),
                        takeNummer: 2))
            },
            eintrag("aufnahme_timeline_gross", zustand: "Timeline groß: Pillen mit Namen (Kapitel, Szenen, Abschnitte), Füllung = Farbe des Kapitels, Rand = Stand (grün fertig, orange in Arbeit, grau offen, weiß aktiv), darunter Takes, Bewertung und die Wahl „Ab hier“; fünf Szenen verschieden lang") {
                AufnahmeSeite(
                    daten: daten(
                        .vor,
                        start: AufnahmeStart(gross: .timeline, zeigerMs: raketenMs(), auswahl: .abHier(Beispiel.raketen)),
                        takeNummer: 2))
            },
            eintrag("aufnahme_takes_offen", zustand: "Pop-up zum Take über der großen Timeline: Von und Bis, Mehr und Weniger Zeit, Fixieren, Fertig – alle Felder gleich groß, mit 5 Sekunden mehr Zeit für die Szene") {
                AufnahmeSeite(
                    daten: daten(
                        .vor,
                        start: AufnahmeStart(
                            gross: .timeline, zeigerMs: 4_000, takesOffen: true, zugaben: [Beispiel.elon: 5_000]),
                        takeNummer: 2))
            },
            eintrag("aufnahme_wiedergabe", zustand: "Zurückgescrollt auf eine gedrehte Stelle: „Wiedergabe Take 2“ mit Zeit, kein roter Punkt, der Knopf „Live“, das Bild ist gedimmt mit Abspiel-Zeichen") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(gross: .kameras, zeigerMs: elonZweiterSatzMs(), zurueckgescrollt: true),
                        takeNummer: 2))
            },
            eintrag("aufnahme_text_gross", zustand: "Text groß, während des Takes: mehr Zeilen, die aktuelle deutlich größer, Zeitstempel dezent, ferne Zeilen blenden aus") {
                AufnahmeSeite(
                    daten: daten(.waehrend, start: AufnahmeStart(gross: .text, zeigerMs: elonZweiterSatzMs()), takeNummer: 2))
            },
            eintrag("aufnahme_kamera_menue", zustand: "Menü „A ▾“: Kamera wählen mit Vorschau, Anzeige A · A + B · Alle, Kamera-Daten (Akku, Speicher, Wärme, Verbindung) und die Bildhilfen Schärfe, Zebra, Gitter; Gitter ist an") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(zeigerMs: 4_000, kameraMenueOffen: true, bildHilfen: [.gitter]),
                        takeNummer: 2))
            },
        ]
    }

    @MainActor
    private static var probe: [KatalogEintrag] {
        [
            eintrag("probe_seite", zustand: "Probe-Seite auf der Aufnahme-Seite (ohne Plan, ohne Timeline): Weg und Schrift vor dem Start") {
                ProbeSeite(ablauf: probeAblauf())
            },
        ]
    }

    // MARK: - Beispiel-Werte (erfunden)

    /// Die Sätze des Teils, der gerade dran ist.
    private static let saetze: [String] = [
        "Heute zeige ich dir, wie ich ein Video in einem Rutsch drehe.",
        "Zuerst kommt der Einstieg, kurz und klar.",
        "Dann erkläre ich den Plan in drei Schritten.",
        "Der erste Schritt ist der wichtigste.",
        "Zum Schluss gibt es eine kleine Aufgabe.",
    ]

    /// Drei Kameras: A ist die Regie, B hat einen schwachen Akku (ein „!“ am Punkt und am Info-Knopf), C ist warm.
    private static func geraete() -> [AufnahmeGeraet] {
        let regie = geraetZustand(akku: 82, laedt: true, freiGB: 90, hitze: .normal)
        let nah = geraetZustand(akku: 14, laedt: false, freiGB: 41, hitze: .normal)
        let weit = geraetZustand(akku: 61, laedt: false, freiGB: 64, hitze: .warm)
        return [
            AufnahmeGeraet(buchstabe: .a, name: "A Regie", istRegie: true, stand: .bereit, zustand: regie, bildGewaehlt: true),
            AufnahmeGeraet(buchstabe: .b, name: "B nah", istRegie: false, stand: .bereit, zustand: nah),
            AufnahmeGeraet(buchstabe: .c, name: "C weit", istRegie: false, stand: .bereit, zustand: weit),
        ]
    }

    /// Der Zustand eines Geräts, vom Kern gerechnet (die Minuten, die in den Speicher passen, rechnet `KameraWerte`).
    private static func geraetZustand(akku: Int, laedt: Bool, freiGB: Int, hitze: Hitze) -> GeraetZustand {
        let messung = KameraZustand(
            akkuProzent: akku, laedt: laedt, speicherFreiBytes: freiGB * 1_000_000_000, hitze: hitze,
            verloreneBilder: 0, nimmtAuf: false)
        return KameraWerte.geraetZustand(messung, lage: .quer, kameraBereit: true)
    }

    /// Die Ansicht in einem Zustand; die Kameras nehmen während des Takes auf.
    private static func ansicht(_ zustand: AufnahmeZustand) -> AufnahmeAnsicht {
        var kameras = geraete()
        let phase: SteuerungsPhase
        var satz: Int?
        var zeit = "0:00"
        switch zustand {
        case .vor:
            phase = .bereit
        case .waehrend:
            phase = .aufnahme
            satz = 2
            zeit = "0:42"
            for stelle in kameras.indices { kameras[stelle].stand = .nimmtAuf }
        case .nach:
            phase = .nachlauf
        }
        return AufnahmeAnsicht.bauen(
            phase: phase, teilNummer: 2, takeNummer: 3, zeitText: zeit, countdownRestMs: nil, satz: satz, saetze: saetze,
            vonVornMoeglich: false, bilanzText: "1:30 aufgenommen · 4 Takes in 3 Teilen", geraete: kameras, gewaehlt: nil)
    }

    private static func daten(_ zustand: AufnahmeZustand, start: AufnahmeStart, takeNummer: Int?) -> AufnahmeSeiteDaten {
        AufnahmeSeiteDaten(
            ansicht: ansicht(zustand), bild: AnyView(AufnahmeBildPlatzhalter()),
            plan: AufnahmePlanDaten(plan: Beispiel.plan, tempo: nil, takes: Beispiel.takes),
            takeNummer: takeNummer, start: start)
    }

    /// Wo die Teile im Beispiel-Plan beginnen (der Kern rechnet die Stellen).
    private static func raketenMs() -> Int {
        AufnahmeTimelineBau.anfangMs(teil: Beispiel.raketen, plan: Beispiel.plan, tempo: nil) ?? 0
    }

    /// Eine Stelle mitten im zweiten Satz des ersten Teils.
    private static func elonZweiterSatzMs() -> Int {
        let timeline = AufnahmeTimelineBau.bauen(plan: Beispiel.plan, tempo: nil, zeigerMs: 0)
        let saetze = timeline.ebenen.first { $0.art == .satz }?.stuecke ?? []
        guard saetze.count > 1 else { return 0 }
        return (saetze[1].vonMs + saetze[1].bisMs) / 2
    }

    /// Die Probe mit einer Test-Kamera (keine echte Kamera, kein Mikrofon).
    @MainActor
    private static func probeAblauf() -> ProbeAblauf {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-katalog-probe", isDirectory: true)
        let probeSaetze = ProbeText.saetze(ProbeText.laden())
        let ausruestung = ProbeAusruestung(
            kamera: TestKamera(ordner: ordner),
            neuerZuhoerer: { _ in TestZuhoerer(woerter: []) },
            ordnerSetzen: { _ in },
            bereitmachen: {},
            vorschau: .keine,
            dateiname: "clip.mp4",
            moeglichkeiten: { "" },
            piep: {},
            piepWartenMs: 0,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: ordner)
        return ProbeAblauf(ausruestung: ausruestung, saetze: probeSaetze)
    }

    // MARK: - Beispiel-Plan (erfunden)

    /// Ein kleiner Plan mit festen Kennungen, damit die Bilder jedes Mal gleich aussehen.
    private enum Beispiel {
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

        /// Elon: ein schlechter und ein guter Take; Raketen: teils gut; Bill: schlecht; Windows: noch keiner.
        static let takes: [Kennung: [AufnahmeTakeEingabe]] = [
            elon: [
                AufnahmeTakeEingabe(nummer: 1, dauerMs: 14_000, bewertung: .schlecht),
                AufnahmeTakeEingabe(nummer: 2, dauerMs: 15_000, bewertung: .gut),
            ],
            raketen: [AufnahmeTakeEingabe(nummer: 1, dauerMs: 7_000, bewertung: .teilsGut)],
            bill: [AufnahmeTakeEingabe(nummer: 1, dauerMs: 6_000, bewertung: .schlecht)],
        ]
    }

    // MARK: - Hilfe

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Aufnahme", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
