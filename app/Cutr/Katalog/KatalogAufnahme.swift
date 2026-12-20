import SwiftUI
import DrehKern

/// Katalog-Einträge der Aufnahme-Seite (Auftrag D6, Punkt 8; D8, Punkt 7): die Seite „wie DaVinci mitten im Dreh“ mit den drei Bereichen
/// Kameras, Timeline und Text – je einer groß –, dazu das Pop-up zum Take, die Wiedergabe, das Menü „Optionen“ und die Probe-Seite.
/// D9: Der Kopf steht als Kopf der Timeline unter dem Video, das „!“ auf der Ecke der Buchstaben-Pille. D10: Der Kopf sind drei
/// Bereich-Pillen (beide Fassungen der Farbstufen), zwischen den Bereichen liegen Griffe, das Menü heißt „Optionen“ (mit drei und
/// mit einer Kamera; im Menü schaltet Antippen eine Kamera an/ab, Eintrag mit nur B + C).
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
            eintrag("aufnahme_vor", zustand: "Vor dem Take, so wie man sie normal sieht: Kameras groß mit „Optionen“ oben rechts in der Ecke der Kamera-Box, darunter die Timeline mit drei Pillen Kapitel · Szene · Abschnitt in der Farbe des Kapitels und „Take 2“ klein daneben, zwischen den Bereichen je ein Griff, Text klein direkt darunter mit weichen Kanten, über dem Start die Pille „Alles am Stück“") {
                AufnahmeSeite(daten: daten(.vor, start: AufnahmeStart(zeigerMs: 4_000), takeNummer: 2))
            },
            eintrag("aufnahme_klein", zustand: "Alles klein, während des Takes: Kopf der Timeline und Zeit in einer Zeile, dünne Pillen je Ebene mit Zeiger, der Text mit der aktuellen Zeile groß und den Nachbarn klein und grau; drei Kameras als 2 + 1, B mit „!“ auf der Ecke der Buchstaben-Pille, „Optionen“ mit „!“ in der Ecke der Kamera-Box") {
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
            eintrag("aufnahme_wiedergabe_spieler", zustand: "Wiedergabe mit Spieler (E06): zurückgescrollt, in der Kamera-Box der Take mit Abspielen, Regler und Zeit; „Live“ oben rechts") {
                AufnahmeSeite(daten: daten(
                    .vor, start: AufnahmeStart(gross: .kameras, zeigerMs: elonZweiterSatzMs(), zurueckgescrollt: true), takeNummer: 2))
                    .environment(\.wiedergabeQuelle, beispielWiedergabe)
            },
            eintrag("aufnahme_text_gross", zustand: "Text groß, während des Takes: mehr Zeilen, die aktuelle (Fokus) deutlich größer, links so viel Abstand wie rechts, die Zeit dezent rechts neben jeder Zeile, oben und unten weiche Kanten, ferne Zeilen blenden aus") {
                AufnahmeSeite(
                    daten: daten(.waehrend, start: AufnahmeStart(gross: .text, zeigerMs: elonZweiterSatzMs()), takeNummer: 2))
            },
            eintrag("aufnahme_kopf_familie", zustand: "Timeline groß, Farbstufen „Familie“: Kopf mit drei gefüllten Pillen in der Farbe des Kapitels, kräftig (Kapitel) bis zart (Abschnitt), „Take 2“ klein daneben; die Pillen der drei Ebenen darunter in denselben Stufen") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(gross: .timeline, zeigerMs: 4_000, ebenenFassung: .familie), takeNummer: 2))
            },
            eintrag("aufnahme_kopf_klar", zustand: "Timeline groß, Farbstufen „Klar“: Kapitel gefüllt, Szene nur mit Rand in der Farbe, Abschnitt nur Text mit Farbpunkt; „Take 2“ klein daneben") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(gross: .timeline, zeigerMs: 4_000, ebenenFassung: .klar), takeNummer: 2))
            },
            eintrag("aufnahme_griffe", zustand: "Griffe gezogen: Video kleiner, Timeline etwas kleiner, der Text bekommt den Platz; zwischen den Bereichen nur die kleinen Griff-Striche, keine Lücke") {
                AufnahmeSeite(
                    daten: daten(
                        .waehrend,
                        start: AufnahmeStart(
                            zeigerMs: elonZweiterSatzMs(), gezogen: [.videoTimeline: -160, .timelineText: -200]),
                        takeNummer: 2))
            },
            eintrag("aufnahme_optionen", zustand: "Menü „Optionen“ mit drei Kameras: oben „Achtung“ (B nah: Akku knapp), dann Kameras mit Vorschau (A im Bild mit Haken), Bildhilfen Schärfe · Zebra · Gitter (Gitter an), Kamera-Daten als Raster, unten „Dreh beenden“") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(zeigerMs: 4_000, kameraMenueOffen: true, bildHilfen: [.gitter]),
                        takeNummer: 2))
            },
            eintrag("aufnahme_bildhilfen_testbild", zustand: "Bildhilfen auf dem Testbild (G1, A6/A7): ein queres Bild eingepasst in die Kamera-Box, schwarze Ränder oben und unten; Gitter, Zebra (schräge Streifen rechts oben auf der fast weißen Fläche) und Schärfe (leuchtende Zellen im Schachbrett in der Mitte) liegen nur auf dem Bild, nicht auf den Rändern; oben rechts die Marke mit Symbol und Wort für Schärfe und Zebra") {
                AufnahmeSeite(daten: testbildDaten())
            },
            eintrag("aufnahme_optionen_eine_kamera", zustand: "Menü „Optionen“ mit nur einer Kamera ohne Warnung: kein „Achtung“, keine Kamera-Wahl; nur Bildhilfen, Kamera-Daten und „Dreh beenden“") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(zeigerMs: 4_000, kameraMenueOffen: true), takeNummer: 2, nurRegie: true))
            },
            eintrag("aufnahme_kamera_menue", zustand: "Menü „Optionen“ nach dem Antippen von A, B und C: nur B + C im Bild (Haken und Rahmen), A ohne; hinter dem Menü zeigt die Kamera-Box B und C") {
                AufnahmeSeite(
                    daten: daten(
                        .vor, start: AufnahmeStart(zeigerMs: 4_000, kameras: [.b, .c], kameraMenueOffen: true),
                        takeNummer: 2))
            },
        ]
    }

    @MainActor
    private static var probe: [KatalogEintrag] {
        [
            eintrag("probe_seite", zustand: "Probe auf derselben Dreh-Seite wie der Dreh (G1): Probe-Text als Plan mit Timeline, Ablesen, Deutsch; über dem Text keine Einstellungen, über den Knöpfen der Satz, wozu die Seite da ist (G2)") {
                ProbeSeite(ablauf: probeAblauf())
            },
            eintrag("probe_seite_optionen", zustand: "Probe, Menü „Optionen“ offen: Bildhilfen, Text (Ablesen/Frei, Größe) und Probe (Sprache, woher der Ton kommt: Kamera/Mikrofon, die drei Schritte)") {
                ProbeSeite(ablauf: probeAblauf(), menueOffen: true)
            },
            eintrag("probe_seite_frei", zustand: "Probe, Frei (ohne Lese-Text), Deutsch: Timeline und Knöpfe, kein Text") {
                ProbeSeite(ablauf: probeAblauf(art: .frei))
            },
            eintrag("probe_seite_lang", zustand: "Probe, Frei 12 Min. am Stück, Englisch, Menü „Optionen“ offen: Dauer „12 Min. am Stück“ gewählt") {
                ProbeSeite(ablauf: probeAblauf(sprache: .englisch, art: .lang), menueOffen: true)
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

    /// Drei Kameras: A ist die Regie, B hat einen schwachen Akku (ein „!“ auf der Ecke ihrer Pille, am Knopf „Optionen“ und am Akku),
    /// C ist warm. `nurRegie`: nur A.
    private static func geraete(nurRegie: Bool = false) -> [AufnahmeGeraet] {
        let regie = geraetZustand(akku: 82, laedt: true, freiGB: 90, hitze: .normal)
        let nah = geraetZustand(akku: 14, laedt: false, freiGB: 41, hitze: .normal)
        let weit = geraetZustand(akku: 61, laedt: false, freiGB: 64, hitze: .warm)
        let a = AufnahmeGeraet(buchstabe: .a, name: "A Regie", istRegie: true, stand: .bereit, zustand: regie, bildGewaehlt: true)
        if nurRegie { return [a] }
        return [
            a,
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
    private static func ansicht(_ zustand: AufnahmeZustand, nurRegie: Bool = false) -> AufnahmeAnsicht {
        var kameras = geraete(nurRegie: nurRegie)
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

    /// Die Daten der Seite; „Dreh beenden“ hat im Bild einen Weg zurück (er tut nichts), damit der Teil im Menü steht.
    private static func daten(
        _ zustand: AufnahmeZustand, start: AufnahmeStart, takeNummer: Int?, nurRegie: Bool = false
    ) -> AufnahmeSeiteDaten {
        AufnahmeSeiteDaten(
            ansicht: ansicht(zustand, nurRegie: nurRegie), bild: AnyView(AufnahmeBildPlatzhalter()),
            plan: AufnahmePlanDaten(plan: Beispiel.plan, tempo: nil, takes: Beispiel.takes),
            takeNummer: takeNummer, start: start, beenden: {})
    }

    /// G1 (A7): die Seite mit dem Testbild des Kerns statt der Kamera; Zebra und Schärfe sind ausgewertet wie bei einem echten Bild.
    @MainActor
    private static func testbildDaten() -> AufnahmeSeiteDaten {
        let stand = BildHilfenStand.testbild(lage: .quer)
        var neu = AufnahmeSeiteDaten(
            ansicht: ansicht(.vor, nurRegie: true), bild: AnyView(AufnahmeTestbild(stand: stand)),
            plan: AufnahmePlanDaten(plan: Beispiel.plan, tempo: nil, takes: Beispiel.takes),
            takeNummer: 2, start: AufnahmeStart(gross: .kameras, zeigerMs: 4_000, bildHilfen: [.gitter, .zebra, .schaerfe]),
            beenden: {})
        neu.bildHilfen = BildHilfenQuelle(fest: stand)
        return neu
    }

    /// Ein Take als Film ohne echte Datei (die ruhige Fläche mit den Knöpfen des Spielers).
    private static let beispielWiedergabe = WiedergabeQuelleWahl { teilId, _ in
        let stelle = DateiStelle(dateiname: "beispiel_take.mov", vonMs: 0, bisMs: 12_000)
        return FilmQuelle(film: Film.einzeln(stelle, teilId: teilId), ordner: nil)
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
    private static func probeAblauf(sprache: ProbeSprache = .kanal, art: ProbeArt = .ablesen) -> ProbeAblauf {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-katalog-probe", isDirectory: true)
        let ausruestung = ProbeAusruestung(
            kamera: TestKamera(ordner: ordner),
            neuerZuhoerer: { _, _ in TestZuhoerer(woerter: []) },
            ordnerSetzen: { _ in },
            bereitmachen: {},
            vorschau: .keine,
            dateiname: "clip.mp4",
            moeglichkeiten: { "" },
            piep: {},
            piepWartenMs: 0,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: ordner)
        return ProbeAblauf(ausruestung: ausruestung, texte: { ProbeText.ausPaket($0) }, sprache: sprache, art: art)
    }

    // MARK: - Beispiel-Plan (erfunden)

    /// Ein kleiner Plan mit festen Kennungen, damit die Bilder jedes Mal gleich aussehen (auch für die Dreh-Seite, `KatalogE04`).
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

/// Das Testbild des Kerns (`BildHilfenAnalyse.testbild`) als Bild in der Kamera-Box: die Helligkeit jeder Zelle als Grau, eingepasst
/// wie die Vorschau (`resizeAspect`, schwarze Ränder). Nur für den Katalog; es steht für das Kamerabild, ist also Inhalt, keine Oberfläche.
struct AufnahmeTestbild: View {
    let stand: BildHilfenStand

    var body: some View {
        let raster = BildHilfenAnalyse.testbild().hell
        Canvas { kontext, groesse in
            kontext.fill(Path(CGRect(origin: .zero, size: groesse)), with: .color(.black))
            let bild = stand.bildRechteck(flaecheBreite: groesse.width, flaecheHoehe: groesse.height)
            for zeile in 0..<raster.hoehe {
                for spalte in 0..<raster.breite {
                    let z = bild.zelle(spalte: spalte, zeile: zeile, spalten: raster.breite, zeilen: raster.hoehe)
                    let grau = Double(raster.wert(spalte, zeile)) / 255
                    kontext.fill(Path(CGRect(x: z.x, y: z.y, width: z.breite + 0.5, height: z.hoehe + 0.5)),
                                 with: .color(Color(white: grau)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
