import Foundation

/// Auftrag DR: der erfundene Dreh aus den Soll-Bildern (`plan/soll_dreh/soll_1` bis `soll_5`): dieselben Namen, Zeiten und Texte. Daraus
/// zeichnet der Katalog seine Bilder, und ein Test prüft, dass die Regeln genau das ergeben, was im Soll-Bild steht.
public enum DrehSollBeispiel {
    /// So langsam, dass die Zeiten der Soll-Bilder herauskommen (Abschnitt b dauert 0:09).
    public static let tempo = 67
    /// Eine Minute auf 400 Punkten.
    public static let massstab = SchnittMassstab(punkteJeSekunde: 400.0 / 60.0)

    static func kennung(_ nummer: Int) -> Kennung {
        let ende = (nummer < 10 ? "0" : "") + String(nummer)
        return Kennung(text: "e7a0b1c2-0000-4000-8000-0000000001" + ende) ?? Kennung()
    }

    static let anfangA = kennung(11)
    static let anfangB = kennung(12)
    /// Szene 2.1 „Wo stehen wir“ mit ihren Abschnitten.
    static let a = kennung(21)
    static let b = kennung(22)
    static let c = kennung(23)
    static let werkstatt = kennung(41)
    static let werkbank = kennung(42)

    public static var orte: [Ort] {
        [Ort(id: werkstatt, name: "Werkstatt"), Ort(id: werkbank, name: "Werkbank")]
    }

    public static var plan: Plan {
        let anfang = Teil(
            id: kennung(10), titel: "Worum es geht", art: .sprechen,
            text: [
                "Vor drei Wochen habe ich angefangen, eine eigene Form zu gießen, und fast alles ging dabei schief.",
                "Heute zeige ich, was ich falsch gemacht habe und wie es beim nächsten Mal sicher klappt.",
            ],
            abschnitte: [TeilAbschnitt(id: anfangA, abSatz: 0), TeilAbschnitt(id: anfangB, abSatz: 1)])
        let stehen = Teil(
            id: kennung(20), titel: "Wo stehen wir", art: .sprechen,
            text: [
                "Seit Montag steht die Form auf der Werkbank.",
                "Der erste Guss hatte einen Riss, quer durch die Form.",
                "Heute gieße ich neu, und diesmal wärme ich die Form vor.",
            ],
            abschnitte: [
                TeilAbschnitt(id: a, abSatz: 0), TeilAbschnitt(id: b, abSatz: 1, ortId: werkbank), TeilAbschnitt(id: c, abSatz: 2),
            ])
        let riss = Teil(
            id: kennung(30), titel: "Der Riss", art: .sprechen,
            text: ["Man sieht ihn erst, wenn das Licht von der Seite kommt, und dann läuft er einmal um die ganze Form herum bis nach unten."])
        let jetzt = Teil(
            id: kennung(31), titel: "Was jetzt", art: .sprechen,
            text: ["Als Nächstes kommt die Form in den Ofen, dann warte ich eine Stunde und gieße alles noch einmal."])
        return Plan(
            id: kennung(1), videoId: kennung(2),
            abschnitte: [
                Abschnitt(id: kennung(3), titel: "Der Anfang", farbe: 5, zielDauerMs: 30_000, teile: [anfang], ortId: werkstatt),
                Abschnitt(id: kennung(4), titel: "Der Stand", farbe: 0, zielDauerMs: 60_000, teile: [stehen, riss, jetzt],
                          ortId: werkstatt),
            ])
    }

    /// Das erste Kapitel und Abschnitt a sind gedreht; von b gibt es schon zwei Takes.
    public static var stand: FilmTakeStand {
        FilmTakeStand(gedreht: [anfangA, anfangB, a], hoechsterTake: [anfangA: 1, anfangB: 1, a: 1, b: 2])
    }

    static func video(_ titel: String) -> Video {
        Video(id: kennung(2), kanalId: kennung(5), titel: titel, angelegtAm: Zeitpunkt(millisekunden: 1_780_000_000_000))
    }

    /// Der Zeiger steht auf Abschnitt b (die erste Stelle ohne Aufnahme).
    public static var sitzung: FilmSitzung { FilmSitzung(plan: plan, tempo: tempo, stand: stand) }

    /// Soll-Bild 1, 4 und 5: bereit.
    public static func bereit(geraete: [AufnahmeGeraet] = [], sitzung: FilmSitzung? = nil, spielt: Bool = false) -> FilmSeitenEingabe {
        FilmSeitenEingabe(plan: plan, video: video("Der zweite Guss"), tempo: tempo, stand: stand, sitzung: sitzung ?? Self.sitzung,
                          phase: .bereit, geraete: geraete, bildKamera: geraete.first?.buchstabe,
                          filmDa: Set(geraete.map { $0.buchstabe }), spielt: spielt, orte: orte)
    }

    /// Soll-Bild 2: die Aufnahme läuft seit vier Sekunden (`aufnahmeMs`).
    public static func aufnahme(geraete: [AufnahmeGeraet] = []) -> FilmSeitenEingabe {
        var s = sitzung
        s.aufnahmeBeginnt(stand: stand)
        var e = bereit(geraete: geraete, sitzung: s)
        e.phase = .aufnahme
        e.live = FilmLive(bereichId: b, satz: 1, gelaufenMs: aufnahmeMs)
        return e
    }

    public static let aufnahmeMs = 4_000

    /// Der Zeiger steht auf Abschnitt a, der gedreht ist: Das Bild zeigt den Film, die Kamera ist klein.
    public static func ansehen(geraete: [AufnahmeGeraet] = []) -> FilmSeitenEingabe {
        var s = sitzung
        s.antippen(a)
        s.abspielen(filmAmZeiger: true)
        return bereit(geraete: geraete, sitzung: s)
    }

    /// Der Zeiger steht auf Szene 2.2, dort ist noch nichts gedreht: Das Bild zeigt die Titelkarte.
    public static func titelkarte(geraete: [AufnahmeGeraet] = []) -> FilmSeitenEingabe {
        var s = sitzung
        s.antippen(kennung(30))
        s.abspielen(filmAmZeiger: false)
        return bereit(geraete: geraete, sitzung: s)
    }

    /// Soll-Bild 5: die Takes an der Stelle des Zeigers.
    public static var takes: [DrehTakeZeile] {
        [
            DrehTakeZeile(id: "take_2", takeId: kennung(62), bereichId: b, nummer: 2, titel: "Take 2", dauer: DauerText.uhr(ms: 9_000),
                          imFilm: true, hinweis: nil),
            DrehTakeZeile(id: "take_1", takeId: kennung(61), bereichId: b, nummer: 1, titel: "Take 1", dauer: DauerText.uhr(ms: 11_000),
                          imFilm: false, hinweis: DrehTakes.nichtZuEnde),
        ]
    }

    // MARK: Ohne Plan (Soll-Bild 3)

    public static let stichworte = ["Begrüßung", "Werkstatt zeigen", "Frage an die Zuschauer"]

    public static func ohnePlan(geraete: [AufnahmeGeraet] = []) -> FilmSeitenEingabe {
        let stuecke = [
            FilmFreiStueck(id: kennung(51), dauerMs: 4_100),
            FilmFreiStueck(id: kennung(52), dauerMs: 7_300),
            FilmFreiStueck(id: kennung(53), dauerMs: 5_100),
        ]
        return FilmSeitenEingabe(
            plan: nil, video: video("Werkstatt-Runde"), tempo: nil, stand: FilmTakeStand(),
            sitzung: FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand()), phase: .bereit, geraete: geraete,
            bildKamera: geraete.first?.buchstabe, freiStuecke: stuecke, freiStichworte: stichworte)
    }
}
