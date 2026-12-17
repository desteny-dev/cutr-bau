import Foundation
import Testing
@testable import DrehKern

/// Regel 34: jede Regel und Rechnung genau einmal im Kern (Prüfung FP1, Auftrag FKB).
@Suite("Eine Regel, eine Stelle")
struct EineRegelTests {

    // MARK: M7 – Dauer als Text

    @Test("M7: 59 600 ms und 3 700 000 ms ergeben überall denselben Text")
    func dauerTextUeberall() {
        #expect(DauerText.uhr(ms: 59_600) == "1:00")
        #expect(DauerText.uhr(ms: 3_700_000) == "1:01:40")
        #expect(DauerText.uhr(sekunden: 3_700) == "1:01:40")

        let bilanz = Bilanz(aufgenommenMs: 59_600, takeZahl: 1, teilZahl: 1, teile: [])
        #expect(bilanz.text == "1:00 aufgenommen · 1 Take in 1 Teil")
        let lang = Bilanz(aufgenommenMs: 3_700_000, takeZahl: 2, teilZahl: 2, teile: [])
        #expect(lang.text == "1:01:40 aufgenommen · 2 Takes in 2 Teilen")

        #expect(Kennzahlen(durchschnittDauerMs: 59_600).durchschnittDauerText == "1:00")
        #expect(Kennzahlen(durchschnittDauerMs: 3_700_000).durchschnittDauerText == "1:01:40")

        var kurz = MessErgebnis(name: "kurz")
        kurz.dauerMs = 59_600
        var lange = MessErgebnis(name: "lange")
        lange.dauerMs = 3_700_000
        let tabelle = Messung.tabelle([kurz, lange])
        #expect(tabelle.contains("| kurz | 1:00 |"))
        #expect(tabelle.contains("| lange | 1:01:40 |"))
    }

    @Test("M7: Stunden und Minuten an einer Stelle")
    func stundenMinuten() {
        #expect(DauerText.stundenMinuten(minuten: 52) == "0 h 52")
        #expect(DauerText.stundenMinuten(minuten: 130) == "2 h 10")
        #expect(DauerText.stundenMinuten(minuten: -3) == "0 h 00")
        #expect(DauerText.uhr(ms: -5) == "0:00")
    }

    // MARK: M8 – wird gesprochen, eine Wort-Zählung

    /// Vier Wörter; „—“ ist kein Wort.
    static let satz = "Eins zwei — drei vier."

    /// Wörter, die der Text-Abgleich für diesen Teil hört (über den Plan und über eine Probe).
    static func abgleichWoerter(_ teil: Teil) -> (plan: Int, probe: Int) {
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 10, [teil])])
        let ausPlan = TeilText.ausPlan(plan, teilIds: [teil.id]).first?.saetze ?? []
        let probe = Probe(name: "p", prueft: "M8", sprache: "de", art: .teilFuerTeil,
                          teile: [Probe.Teil(teilId: teil.id, nummer: 1, art: teil.art, text: teil.text)],
                          woerter: [], ereignisse: [], wahrheit: nil)
        let ausProbe = probe.teilTexte.first?.saetze ?? []
        return (PlanRechnung.woerter(saetze: ausPlan), PlanRechnung.woerter(saetze: ausProbe))
    }

    @Test("M8: je Teil-Art sehen Plan-Dauer und Text-Abgleich dieselben Wörter", arguments: TeilArt.allCases)
    func dieselbenWoerter(art: TeilArt) {
        let teil = Teil(titel: "T", art: art, text: [Self.satz], festeDauerMs: 7_000)
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 10, [teil])])
        let planWoerter = PlanRechnung.woerter(plan: plan)
        let gehoert = Self.abgleichWoerter(teil)
        if art == .bRoll {
            // B-Roll kommt im Dreh nicht vor (TeilText.ausPlan lässt sie weg); die Probe hört sie nicht.
            #expect(gehoert.plan == 0)
        } else {
            #expect(gehoert.plan == planWoerter)
        }
        #expect(gehoert.probe == planWoerter)
        let erwartet = art == .sprechen ? 4 : 0
        #expect(planWoerter == erwartet)
        #expect(PlanRechnung.wirdGesprochen(teil) == (art == .sprechen))
        #expect(PlanRechnung.dauerMs(teil: teil, tempo: 60) == (art == .sprechen ? 4_000 : 7_000))
    }

    @Test("M8: Sprechen ohne Wörter wird nicht gesprochen, überall gleich")
    func sprechenOhneWoerter() {
        let teil = Teil(titel: "T", art: .sprechen, text: ["— …", " "], festeDauerMs: 7_000)
        #expect(PlanRechnung.woerter(teil: teil) == 0)
        #expect(!PlanRechnung.wirdGesprochen(teil))
        #expect(PlanRechnung.dauerMs(teil: teil, tempo: 60) == 7_000)
        let gehoert = Self.abgleichWoerter(teil)
        #expect(gehoert.plan == 0 && gehoert.probe == 0)
        #expect(TeilText.ausPlan(PlanBau.plan([PlanBau.abschnitt("A", ziel: 10, [teil])]), teilIds: [teil.id])
            .first?.saetze.isEmpty == true)
    }

    @Test("M8: eine Wort-Zählung, auch für die Stelle im Teil")
    func eineZaehlung() {
        #expect(PlanRechnung.woerter(in: Self.satz) == 4)
        #expect(PlanRechnung.woerter(saetze: [Self.satz, "fünf"]) == 5)
        // „—“ zählt nicht: drei Wörter vorn, eins hinten → bei 80 % liegt die Stelle im zweiten Satz.
        #expect(Zahlen.satz(saetze: ["a — b c", "d"], anteil: 0.8) == "d")
        #expect(Zahlen.satz(saetze: ["— …"], anteil: 0.5) == nil)
    }

    // MARK: M9 – so wird der Teil gerade gezeigt

    @Test("M9: alle vier Kombinationen Teil × Schalter, der Schalter gewinnt")
    func gezeigtVierKombinationen() {
        #expect(PlanRechnung.gezeigt(amTeil: .text, schalter: .ablesen) == .text)
        #expect(PlanRechnung.gezeigt(amTeil: .text, schalter: .frei) == .stichworte)
        #expect(PlanRechnung.gezeigt(amTeil: .stichworte, schalter: .ablesen) == .text)
        #expect(PlanRechnung.gezeigt(amTeil: .stichworte, schalter: .frei) == .stichworte)
        // Nicht umgeschaltet: die Angabe am Teil gilt.
        #expect(PlanRechnung.gezeigt(amTeil: .text, schalter: nil) == .text)
        #expect(PlanRechnung.gezeigt(amTeil: .stichworte, schalter: nil) == .stichworte)
    }

    @Test("M9: der Text-Abgleich folgt dem, was gezeigt wird")
    func abgleichFolgtAnzeige() {
        let stichworte = Teil(titel: "S", art: .sprechen, text: [Self.satz], imDrehZeigen: .stichworte)
        let text = Teil(titel: "T", art: .sprechen, text: [Self.satz], imDrehZeigen: .text)
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 10, [stichworte, text])])
        let ids = [stichworte.id, text.id]
        func saetze(_ schalter: DrehTextModus?) -> [[String]] {
            TeilText.ausPlan(plan, teilIds: ids, schalter: schalter).map(\.saetze)
        }
        #expect(saetze(nil) == [[], [Self.satz]])
        #expect(saetze(.ablesen) == [[Self.satz], [Self.satz]])
        #expect(saetze(.frei) == [[], []])
        // Was nicht gesprochen wird, hört der Abgleich auch beim Ablesen nicht.
        let handlung = Teil(titel: "H", art: .handlung, text: [Self.satz])
        #expect(PlanRechnung.abgleichText(handlung, schalter: .ablesen).isEmpty)
    }

    // MARK: M10 – sichtbar = nicht im Papierkorb

    @Test("M10: ein Video im Papierkorb fehlt in Takt, Ordner, Verlauf und Kalender")
    func papierkorbUeberall() throws {
        let day13 = try Day13.laden()
        var video = day13.video("einzeln2")
        // Montag, 7.12., 11:00 in Wien: in der Woche von Day13.jetzt (Mittwoch, 9.12.).
        video.posts = [Post(plattform: .youtube, zeit: Zeitpunkt(text: "2026-12-07T10:00:00.000Z")!)]
        var geloescht = video
        geloescht.geloeschtAm = Day13.jetzt
        #expect(!video.imPapierkorb && geloescht.imPapierkorb)

        func takt(_ v: Video) -> Int {
            Takt.zeilen(kanal: day13.kanal, formate: [], videos: [v], jetzt: Day13.jetzt, zeitzone: Day13.wien)
                .reduce(0) { $0 + $1.erledigt }
        }
        #expect(takt(video) == 1)
        #expect(takt(geloescht) == 0)
        #expect(Ordner.eintraege(formatId: video.formatId, videos: [video]).count == 1)
        #expect(Ordner.eintraege(formatId: video.formatId, videos: [geloescht]).isEmpty)
        #expect(Verlauf.eintraege(videos: [video]).count == 1)
        #expect(Verlauf.eintraege(videos: [geloescht]).isEmpty)
        #expect(!Kalender.tage(von: video).isEmpty)
        #expect(Kalender.tage(von: geloescht).isEmpty)
    }

    @Test("M10: Shorts im Papierkorb zählen nicht mit, Nachschlagen findet sie noch")
    func papierkorbShorts() throws {
        let day13 = try Day13.laden()
        var short = day13.video("day11_short1")
        short.geloeschtAm = Day13.jetzt
        let videos = day13.alleVideos.map { $0.id == short.id ? short : $0 }
        #expect(Ordner.verweis(von: day13.video("day11"), videos: videos) == .shorts(1))
        #expect(videos.ohnePapierkorb.count == day13.alleVideos.count - 1)
        // Der Short selbst zeigt weiter auf sein Original (Nachschlagen über die Kennung).
        #expect(Ordner.verweis(von: short, videos: videos) == .original(day13.video("day11").id))
    }

    // MARK: G8 – Tag in Wien, Wochentag

    @Test("G8: Tag in Wien an der Mitternacht und bei der Zeitumstellung, überall gleich")
    func tagInWien() throws {
        let wien = Takt.standardZeitzone
        // (Zeitpunkt UTC, Tag in Wien, Wochentag, Uhrzeit in Wien)
        let faelle: [(String, Kalendertag, String, String)] = [
            ("2026-12-06T22:59:59.999Z", Kalendertag(jahr: 2026, monat: 12, tag: 6), "So", "23:59"),
            ("2026-12-06T23:00:00.000Z", Kalendertag(jahr: 2026, monat: 12, tag: 7), "Mo", "00:00"),
            // Oktober: 03:00 Sommerzeit wird 02:00 Winterzeit (25.10.2026).
            ("2026-10-24T21:59:00.000Z", Kalendertag(jahr: 2026, monat: 10, tag: 24), "Sa", "23:59"),
            ("2026-10-24T22:00:00.000Z", Kalendertag(jahr: 2026, monat: 10, tag: 25), "So", "00:00"),
            ("2026-10-25T01:30:00.000Z", Kalendertag(jahr: 2026, monat: 10, tag: 25), "So", "02:30"),
            // März: 02:00 Winterzeit wird 03:00 Sommerzeit (29.3.2026).
            ("2026-03-28T22:59:00.000Z", Kalendertag(jahr: 2026, monat: 3, tag: 28), "Sa", "23:59"),
            ("2026-03-28T23:00:00.000Z", Kalendertag(jahr: 2026, monat: 3, tag: 29), "So", "00:00"),
            ("2026-03-29T01:00:00.000Z", Kalendertag(jahr: 2026, monat: 3, tag: 29), "So", "03:00"),
        ]
        for (text, tag, wochentag, uhrzeit) in faelle {
            let zeit = try #require(Zeitpunkt(text: text))
            let ort = Ortszeit(zeitpunkt: zeit, zeitzone: wien)
            #expect(Kalendertag(zeitpunkt: zeit, zeitzone: wien) == tag)
            #expect(FreiDrehen.tag(zeit, zeitzone: wien) == tag)
            #expect(ort.tag == tag)
            #expect(PostZeit.ortszeit(zeit, zeitzone: wien) == ort)
            #expect(ort.wochentag == tag.wochentag)
            #expect(ort.wochentagName == wochentag)
            #expect(KalenderText.wochentage[tag.wochentag] == wochentag)
            #expect(ort.uhrzeit == uhrzeit)
            // Zahlen: am selben Tag „Wochentag Uhrzeit“.
            #expect(Zahlen.zeitText(zeit, jetzt: zeit, zeitzone: wien) == wochentag + " " + uhrzeit)
            // Takt: Woche ab Montag 00:00, Monat ab dem Ersten 00:00, beides in Wien.
            #expect(Takt.zeitraum(.woche, um: zeit, zeitzone: wien).von == tag.montag.beginn(in: wien))
            #expect(Takt.zeitraum(.woche, um: zeit, zeitzone: wien).bis == tag.montag.plus(tage: 7).beginn(in: wien))
            #expect(Takt.zeitraum(.monat, um: zeit, zeitzone: wien).von == tag.monatsErster.beginn(in: wien))
        }
    }

    @Test("G8: Posten nennt den Wochentag aus derselben Liste")
    func wochentagPosten() throws {
        let wien = Takt.standardZeitzone
        let jetzt = try #require(Zeitpunkt(text: "2026-12-09T12:00:00.000Z"))  // Mi 9.12.
        let freitag = try #require(Zeitpunkt(text: "2026-12-11T17:00:00.000Z"))  // Fr 11.12. 18:00
        #expect(PostZeit.text(freitag, jetzt: jetzt, zeitzone: wien) == KalenderText.wochentage[4] + " 18:00")
        let spaeter = try #require(Zeitpunkt(text: "2026-12-24T17:00:00.000Z"))  // Do 24.12. 18:00
        #expect(PostZeit.text(spaeter, jetzt: jetzt, zeitzone: wien) == "Do 24.12. 18:00")
    }

    // MARK: G9 – Falten, Füllwörter, Dateiname, Kürzel

    @Test("G9: „Mueller“ wird überall gleich gefaltet")
    func muellerUeberallGleich() {
        #expect(TextRegel.falten("Mueller") == "muller")
        #expect(TextRegel.falten("Müller") == "muller")
        #expect(TextRegel.falten("MÜLLER") == "muller")
        #expect(TextRegel.falten("Straße") == "strasse")
        // Text-Abgleich
        #expect(Normalisieren.marken("Mueller").marken.map(\.wort) == ["muller"])
        #expect(Normalisieren.marken("Müller,").marken.map(\.wort) == ["muller"])
        // Material-Suche und Sortierung
        #expect(MaterialSuche.zerlegen("Mueller") == ["muller"])
        #expect(MaterialSuche.zerlegen("Müller") == ["muller"])
        // Füllwörter
        #expect(TextRegel.istFuellwort("Für"))
        #expect(TextRegel.istFuellwort("Fuer"))
        #expect(!TextRegel.istFuellwort("Mueller"))
    }

    @Test("G9: `Feuer_mit_Holz.wav` bekommt nicht den Tag „mit“")
    func feuerMitHolz() {
        let tags = TagVorschlag.vorschlag(dateiname: "Feuer_mit_Holz.wav", bereich: .sounds)
        #expect(tags == ["feuer", "holz"])
        #expect(!tags.contains("mit"))
        // Ordner-Namen gehen durch dieselbe Regel.
        #expect(TagVorschlag.vorschlag(dateiname: nil, ordnerName: "Holz und Metall", bereich: .sounds) == ["holz", "metall"])
        // Füllwörter sind dieselben wie beim Kurztitel.
        for wort in ["mit", "Mit", "und", "the", "With"] { #expect(TextRegel.istFuellwort(wort), "\(wort)") }
    }

    @Test("G9: Dateiname ohne Endung, eine Regel", arguments: [
        ("Feuer_mit_Holz.wav", "Feuer_mit_Holz"),
        ("D12_S1.mp4", "D12_S1"),
        ("D13_L02_D_001.mov", "D13_L02_D_001"),
        ("a.b.c.mov", "a.b.c"),
        ("Version 1.0 final", "Version 1.0 final"),
        ("ohne", "ohne"),
        (".hidden", ".hidden"),
        ("lang.abcdef", "lang.abcdef"),
        ("ende.", "ende."),
    ])
    func dateinameOhneEndung(name: String, erwartet: String) {
        #expect(TextRegel.ohneEndung(name) == erwartet)
    }

    @Test("G9: Video-Kürzel prüft die Buchstaben wie das Format-Kürzel")
    func kuerzelEineRegel() {
        for gut in ["D13", "ABC1", "W7"] { #expect(Clipname.istKuerzel(gut), "\(gut)") }
        for schlecht in ["", "D", "13", "ABCD1", "d13", "Ä1", "D1a", "D 13"] {
            #expect(!Clipname.istKuerzel(schlecht), "\(schlecht)")
        }
        for buchstaben in ["D", "W", "ABC", "", "ABCD", "d", "Ä"] {
            #expect(Clipname.istKuerzel(buchstaben + "7") == Format.istGueltigesKuerzel(buchstaben), "\(buchstaben)")
        }
    }
}
