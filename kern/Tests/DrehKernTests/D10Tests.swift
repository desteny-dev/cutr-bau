import Foundation
import Testing
@testable import DrehKern

/// Auftrag D10: Rhythmus Woche/Monat, Ring-Text, Blatt „Neues Video“, Archiv-Darstellung, Tab Dreh als feste Fläche,
/// Farbstufen je Ebene, Zonen der Aufnahme, Menü „Weitere Optionen“, Plan-Seite und „Plan erstellen“.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert (keine im Kopf gerechneten Zahlen).
@Suite("D10: Rhythmus, Ring, Wahl, Zonen, Plan-Seite")
struct D10Tests {
    // MARK: Rhythmus Woche/Monat

    @Test("Ein Ziel im eigenen Zeitraum bleibt gleich")
    func zielGleich() {
        let woche = TaktZiel(anzahl: 3, zeitraum: .woche)
        #expect(RhythmusZeitraum.ziel(woche, in: .woche, tageImMonat: 31) == woche)
        let monat = TaktZiel(anzahl: 2, zeitraum: .monat)
        #expect(RhythmusZeitraum.ziel(monat, in: .monat, tageImMonat: 31) == monat)
    }

    @Test("Woche → Monat: mehr Videos im längeren Monat, Zeitraum Monat")
    func wocheZuMonat() {
        let woche = TaktZiel(anzahl: 3, zeitraum: .woche)
        let lang = RhythmusZeitraum.ziel(woche, in: .monat, tageImMonat: 31)
        let kurz = RhythmusZeitraum.ziel(woche, in: .monat, tageImMonat: 28)
        #expect(lang.zeitraum == .monat)
        #expect(lang.anzahl >= kurz.anzahl)
        // Vier volle Wochen im Februar: genau 4 × 3.
        #expect(kurz.anzahl == woche.anzahl * 4)
    }

    @Test("Monat → Woche: nur wenn mindestens 1 je Woche herauskommt, sonst bleibt der Monat")
    func monatZuWoche() {
        let selten = TaktZiel(anzahl: 1, zeitraum: .monat)
        #expect(RhythmusZeitraum.ziel(selten, in: .woche, tageImMonat: 31) == selten)
        let oft = TaktZiel(anzahl: 8, zeitraum: .monat)
        let umgerechnet = RhythmusZeitraum.ziel(oft, in: .woche, tageImMonat: 28)
        #expect(umgerechnet.zeitraum == .woche)
        #expect(umgerechnet.anzahl == oft.anzahl / 4)
    }

    @Test("Die Zeilen der Wochenanzeige entsprechen dem Takt, wenn alle Ziele Wochen sind; Monatsanzeige zählt den Monat")
    func zeilenWocheUndMonat() throws {
        let day13 = try Day13.laden()
        let takt = Takt.zeilen(
            kanal: day13.kanal, formate: day13.formate, videos: day13.alleVideos, jetzt: Day13.jetzt, zeitzone: Day13.wien)
        let woche = RhythmusZeitraum.zeilen(
            kanal: day13.kanal, formate: day13.formate, videos: day13.alleVideos, jetzt: Day13.jetzt, zeitzone: Day13.wien,
            zeitraum: .woche)
        let monat = RhythmusZeitraum.zeilen(
            kanal: day13.kanal, formate: day13.formate, videos: day13.alleVideos, jetzt: Day13.jetzt, zeitzone: Day13.wien,
            zeitraum: .monat)
        #expect(woche.count == takt.count)
        #expect(monat.count == takt.count)
        let tage = Kalendertag(zeitpunkt: Day13.jetzt, zeitzone: Day13.wien).tageImMonat
        for (stelle, zeile) in takt.enumerated() where zeile.zeitraum == .woche {
            #expect(woche[stelle] == zeile)
            #expect(monat[stelle].zeitraum == .monat)
            // Im Monat zählen mindestens die Videos der Woche.
            #expect(monat[stelle].erledigt >= zeile.erledigt)
            #expect(monat[stelle].ziel >= zeile.ziel)
            let erwartet = RhythmusZeitraum.ziel(
                TaktZiel(anzahl: zeile.ziel, zeitraum: .woche), in: .monat, tageImMonat: tage)
            #expect(monat[stelle].ziel == erwartet.anzahl)
        }
    }

    @Test("Vorschlag: folgt RhythmusAnsicht.passend")
    func vorschlag() {
        func zeile(_ ziel: Int, _ zeitraum: Zeitraum) -> TaktZeile {
            TaktZeile(formatId: nil, name: "x", erledigt: 0, ziel: ziel, zeitraum: zeitraum,
                      von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
        }
        #expect(RhythmusZeitraum.vorschlag(zeilen: [zeile(3, .woche)]) == .woche)
        #expect(RhythmusZeitraum.vorschlag(zeilen: [zeile(1, .monat)]) == .monat)
        #expect(RhythmusZeitraum.vorschlag(zeilen: []) == .woche)
    }

    @Test("Rest und Titel: „Noch … bis Sonntag“, „Ziel erreicht“, Titel mit KW oder Monat")
    func restUndTitel() {
        let heute = Kalendertag(jahr: 2026, monat: 12, tag: 9)
        func zeile(_ erledigt: Int, _ ziel: Int, _ zeitraum: Zeitraum) -> TaktZeile {
            TaktZeile(formatId: nil, name: "x", erledigt: erledigt, ziel: ziel, zeitraum: zeitraum,
                      von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
        }
        #expect(RhythmusZeitraum.rest(zeilen: [zeile(1, 3, .woche)], zeitraum: .woche, heute: heute) == "Noch 2 Videos bis Sonntag")
        #expect(RhythmusZeitraum.rest(zeilen: [zeile(2, 3, .woche), zeile(5, 1, .woche)], zeitraum: .woche, heute: heute)
            == "Noch 1 Video bis Sonntag")
        #expect(RhythmusZeitraum.rest(zeilen: [zeile(3, 3, .woche)], zeitraum: .woche, heute: heute) == "Ziel erreicht")
        #expect(RhythmusZeitraum.rest(zeilen: [zeile(0, 1, .monat)], zeitraum: .woche, heute: heute) == nil)
        let monatText = RhythmusZeitraum.rest(zeilen: [zeile(0, 2, .monat)], zeitraum: .monat, heute: heute)
        #expect(monatText == "Noch 2 Videos bis 31. " + KalenderText.monat(12))
        let kw = heute.montag.kalenderwoche.woche
        #expect(RhythmusZeitraum.titel(.woche, heute: heute) == "Diese Woche · KW " + String(kw))
        #expect(RhythmusZeitraum.titel(.monat, heute: heute) == KalenderText.monat(12))
    }

    // MARK: Ring-Text

    @Test("Ring-Text: groß erledigt, klein „von Ziel“; ohne Takt Zahl und Zeitraum")
    func ringText() throws {
        let text = FormatRing.text(erledigt: 2, ziel: 3)
        #expect(text.gross == "2")
        #expect(text.klein == "von 3")
        #expect(text.vorlesen == "2 von 3")
        #expect(FormatRing.text(erledigt: -1, ziel: 3).gross == "0")

        let day13 = try Day13.laden()
        let heute = Kalendertag(zeitpunkt: Day13.jetzt, zeitzone: Day13.wien)
        let takt = Takt.zeilen(
            kanal: day13.kanal, formate: day13.formate, videos: day13.alleVideos, jetzt: Day13.jetzt, zeitzone: Day13.wien)
        let liste = DrehUebersicht.aktivitaeten(
            formate: day13.formate, videos: day13.alleVideos, drehs: [], heute: heute, takt: takt, zeitzone: Day13.wien)
        for eintrag in liste {
            if eintrag.hatTakt, let zeile = takt.first(where: { $0.formatId == eintrag.formatId }) {
                #expect(eintrag.ringText == FormatRing.text(erledigt: zeile.erledigt, ziel: zeile.ziel))
            } else {
                #expect(eintrag.ringText.gross == eintrag.zahl)
                #expect(eintrag.ringText.klein == eintrag.zahlEinheit)
            }
        }
    }

    // MARK: Neues Video

    @Test("Blatt „Neues Video“: Formate, dann „ohne Format“, dann „neues Format“; Papierkorb fehlt")
    func neuesVideoFelder() throws {
        let day13 = try Day13.laden()
        var formate = day13.formate
        var weg = formate[0]
        weg.id = Kennung()
        weg.geloeschtAm = Day13.jetzt
        formate.append(weg)
        let felder = NeuesVideoFeld.felder(formate: formate)
        #expect(felder.count == day13.formate.count + 2)
        #expect(felder[felder.count - 2] == .ohneFormat)
        #expect(felder.last == .neuesFormat)
        let ids = felder.compactMap { $0.formatId }
        #expect(ids == day13.formate.map { $0.id })
        #expect(NeuesVideoFeld.ohneFormat.legtVideoAn)
        #expect(!NeuesVideoFeld.neuesFormat.legtVideoAn)
        #expect(NeuesVideoFeld.ohneFormat.kennungTeil != NeuesVideoFeld.neuesFormat.kennungTeil)
    }

    // MARK: Archiv

    @Test("Archiv: Umschalter Liste/Kacheln wechselt hin und her; Bildformat nur am einzelnen Video")
    func archivDarstellung() {
        #expect(ArchivDarstellung.liste.umgeschaltet == .kacheln)
        #expect(ArchivDarstellung.kacheln.umgeschaltet == .liste)
        #expect(ArchivDarstellung.liste.symbol != ArchivDarstellung.kacheln.symbol)
        let video = ArchivEintrag(
            id: "v", art: .videos, titel: "T", gruppe: "G", dauerText: "–", datumText: "", videoId: Kennung(),
            bezugszeit: Zeitpunkt(millisekunden: 0))
        let clip = ArchivEintrag(
            id: "c", art: .clips, titel: "T", gruppe: "G", dauerText: "–", datumText: "", bezugszeit: Zeitpunkt(millisekunden: 0))
        #expect(video.zeigtBildformat)
        #expect(!clip.zeigtBildformat)
    }

    // MARK: Tab Dreh

    @Test("Tab Dreh: Passen alle Zeilen, alle zeigen; sonst wird die letzte zu „+ n weitere“")
    func drehFlaeche() {
        let h = DrehFlaeche.zeilenHoehe
        let alle = DrehFlaeche.tagesZeilen(frei: h * 3, anzahl: 3)
        #expect(alle.zeigen == 3)
        #expect(alle.weitere == 0)
        let zuViel = DrehFlaeche.tagesZeilen(frei: h * 3, anzahl: 5)
        #expect(zuViel.zeigen + zuViel.weitere == 5)
        #expect(zuViel.zeigen == 2)
        #expect(DrehFlaeche.weitereText(zuViel.weitere) == "+ " + String(zuViel.weitere) + " weitere")
        #expect(DrehFlaeche.weitereText(0) == nil)
        let leer = DrehFlaeche.tagesZeilen(frei: h * 3, anzahl: 0)
        #expect(leer.zeigen == 0)
    }

    // MARK: Farbstufen je Ebene

    @Test("Familie: Kapitel am kräftigsten, Abschnitt am zartesten; Klar: Kapitel gefüllt, Szene Rand, Abschnitt Punkt")
    func ebenenFarbe() {
        let k = EbenenFarbe.stil(.kapitel, fassung: .familie)
        let s = EbenenFarbe.stil(.szene, fassung: .familie)
        let a = EbenenFarbe.stil(.abschnitt, fassung: .familie)
        #expect(k.fuellProzent > s.fuellProzent)
        #expect(s.fuellProzent > a.fuellProzent)
        #expect(a.fuellProzent > 0)
        #expect(k.kraeftig)
        let kk = EbenenFarbe.stil(.kapitel, fassung: .klar)
        let ks = EbenenFarbe.stil(.szene, fassung: .klar)
        let ka = EbenenFarbe.stil(.abschnitt, fassung: .klar)
        #expect(kk.fuellProzent > 0)
        #expect(ks.randInFarbe)
        #expect(ks.fuellProzent == 0)
        #expect(ka.punkt)
        #expect(ka.fuellProzent == 0)
    }

    @Test("Kopf der Aufnahme: drei Pillen mit Farbe des Kapitels, Take nur als Zusatz")
    func aufnahmeKopf() {
        let abschnitte = [TeilAbschnitt(titel: "Einstieg", abSatz: 0), TeilAbschnitt(abSatz: 1)]
        let szene = Teil(titel: "Elon", art: .sprechen, text: ["Eins zwei drei.", "Vier fünf sechs."], abschnitte: abschnitte)
        let plan = PlanBau.plan([PlanBau.abschnitt("SpaceX", farbe: 3, ziel: 20, [szene])])
        let stellen = AufnahmeStellenBau.bauen(plan: plan, tempo: 150, zeigerMs: 0, takeNummer: 2)
        let kopf = AufnahmeKopf.bauen(stellen, takeNummer: 2)
        #expect(kopf.pillen.count == 3)
        #expect(kopf.pillen.map { $0.ebene } == [.kapitel, .szene, .abschnitt])
        #expect(kopf.pillen.allSatisfy { $0.farbe == 3 })
        #expect(kopf.takeText == "Take 2")
        #expect(kopf.vorlesen == stellen.kopf)
        let ohneTake = AufnahmeKopf.bauen(stellen, takeNummer: nil)
        #expect(ohneTake.takeText == nil)
    }

    // MARK: Zonen der Aufnahme

    @Test("Zonen: Start füllt die Höhe, keine Zone unter ihrer Mindestgröße")
    func zonenStart() {
        let zonen = AufnahmeZonen.start(gesamt: 600)
        #expect(abs(zonen.gesamt - 600) < 0.001)
        #expect(zonen.video >= AufnahmeZonen.mindestVideo)
        #expect(zonen.timeline >= AufnahmeZonen.mindestTimeline)
        #expect(zonen.text >= AufnahmeZonen.mindestText)
        let ohne = AufnahmeZonen.start(gesamt: 600, mitTimeline: false)
        #expect(ohne.timeline == 0)
        #expect(abs(ohne.gesamt - 600) < 0.001)
    }

    @Test("Zonen: Ziehen verschiebt nur die eine Grenze und hält an den Mindestgrößen")
    func zonenZiehen() {
        let start = AufnahmeZonen.start(gesamt: 600)
        let runter = start.gezogen(.videoTimeline, um: 30)
        #expect(runter.video > start.video)
        #expect(abs(runter.text - start.text) < 0.001)
        #expect(abs(runter.gesamt - start.gesamt) < 0.001)
        let weit = start.gezogen(.videoTimeline, um: 10_000)
        #expect(abs(weit.timeline - AufnahmeZonen.mindestTimeline) < 0.001)
        let hoch = start.gezogen(.videoTimeline, um: -10_000)
        #expect(abs(hoch.video - AufnahmeZonen.mindestVideo) < 0.001)
        let text = start.gezogen(.timelineText, um: 10_000)
        #expect(abs(text.text - AufnahmeZonen.mindestText) < 0.001)
        #expect(abs(text.video - start.video) < 0.001)
        let textGross = AufnahmeZonen.start(gesamt: 600, gross: .text)
        #expect(textGross.text > start.text)
        #expect(abs(textGross.gesamt - start.gesamt) < 0.001)
        #expect(textGross.video >= AufnahmeZonen.mindestVideo)
        #expect(textGross.timeline >= AufnahmeZonen.mindestTimeline)
        let klein = AufnahmeZonen.start(gesamt: 100)
        #expect(abs(klein.gesamt - 100) < 0.001)
    }

    @Test("Zonen: Ist der Nachbar am kleinsten, schiebt der Griff den nächsten vor sich her, in beide Richtungen")
    func zonenSchieben() {
        // Der Text ist ganz groß: Der obere Griff nimmt erst der Timeline, dann dem Text den Platz.
        let textGross = AufnahmeZonen(video: 120, timeline: 88, text: 392)
        let runter = textGross.gezogen(.videoTimeline, um: 200)
        #expect(runter == AufnahmeZonen(video: 320, timeline: 88, text: 192))
        let ganz = textGross.gezogen(.videoTimeline, um: 10_000)
        #expect(ganz == AufnahmeZonen(video: 416, timeline: 88, text: 96))
        // Das Video ist ganz groß: Der untere Griff nimmt nach oben erst der Timeline, dann dem Video den Platz.
        let videoGross = AufnahmeZonen(video: 416, timeline: 88, text: 96)
        #expect(videoGross.gezogen(.timelineText, um: -150) == AufnahmeZonen(video: 266, timeline: 88, text: 246))
        #expect(videoGross.gezogen(.timelineText, um: -10_000) == AufnahmeZonen(video: 120, timeline: 88, text: 392))
        // Zurückgezogen steht alles wie vor dem Zug.
        #expect(textGross.gezogen(.videoTimeline, um: 0) == textGross)
    }

    @Test("Rhythmus: Hinter jeder Zeile stehen ihre Videos, die erledigten zuerst, dann die offenen nach Tag")
    func rhythmusVideos() throws {
        let zone = Takt.standardZeitzone
        let heute = Kalendertag(jahr: 2026, monat: 12, tag: 24)
        let jetzt = heute.beginn(in: zone)
        let format = Kennung()
        let kanal = Kennung()
        func video(_ titel: String, _ format: Kennung?, termin: Kalendertag?) -> Video {
            var v = Video(kanalId: kanal, titel: titel, angelegtAm: jetzt)
            v.formatId = format
            v.termin = termin
            return v
        }
        let videos = [
            video("Morgen", format, termin: heute.plus(tage: 1)),
            video("Überfällig", format, termin: heute.plus(tage: -20)),
            video("Nächstes Jahr", format, termin: heute.plus(tage: 60)),
            video("Anderes Format", nil, termin: heute),
        ]
        let grenzen = Takt.zeitraum(.woche, um: jetzt)
        let zeile = TaktZeile(formatId: format, name: "60 Days", erledigt: 0, ziel: 3, zeitraum: .woche, von: grenzen.von, bis: grenzen.bis)
        let eintraege = DrehUebersicht.eintraege(videos: videos, staende: [:], formate: [], heute: heute)
        #expect(zeile.videos(in: eintraege).map(\.video.titel) == ["Überfällig", "Morgen"])
    }

    @Test("Auftrag AS: Ein Video steht hinter seiner Reihe nur einmal, auch wenn es doppelt in der Liste steht")
    func rhythmusVideosEinmal() {
        let zone = Takt.standardZeitzone
        let heute = Kalendertag(jahr: 2026, monat: 12, tag: 24)
        let jetzt = heute.beginn(in: zone)
        let format = Kennung()
        var gepostet = Video(kanalId: Kennung(), titel: "Gepostet", angelegtAm: jetzt)
        gepostet.formatId = format
        gepostet.termin = heute
        gepostet.posts = [Post(plattform: .youtube, zeit: jetzt, link: nil)]
        var morgen = Video(kanalId: gepostet.kanalId, titel: "Morgen", angelegtAm: jetzt)
        morgen.formatId = format
        morgen.termin = heute.plus(tage: 1)
        let grenzen = Takt.zeitraum(.woche, um: jetzt)
        let zeile = TaktZeile(formatId: format, name: "60 Days", erledigt: 1, ziel: 3, zeitraum: .woche, von: grenzen.von, bis: grenzen.bis)
        let eintraege = DrehUebersicht.eintraege(videos: [gepostet, morgen], staende: [:], formate: [], heute: heute)
        #expect(zeile.videos(in: eintraege).map { $0.video.titel } == ["Gepostet", "Morgen"])
        let doppelt = eintraege + eintraege
        #expect(zeile.videos(in: doppelt).map { $0.video.titel } == ["Gepostet", "Morgen"])
    }

    // MARK: Menü „Weitere Optionen“

    @Test("Menü: Warnungen nur mit Warnung und oben; Kameras nur mit mehr als einer")
    func menue() {
        let voll = AufnahmeMenueTeil.teile(hatWarnung: true, kameraAnzahl: 3)
        #expect(voll.first == .warnungen)
        #expect(voll.contains(.kameras))
        #expect(voll.last == .beenden)
        #expect(voll.contains(.sprechArt))
        let ohneText = AufnahmeMenueTeil.teile(hatWarnung: false, kameraAnzahl: 2, mitText: false)
        #expect(!ohneText.contains(.sprechArt))
        let eine = AufnahmeMenueTeil.teile(hatWarnung: false, kameraAnzahl: 1)
        #expect(!eine.contains(.warnungen))
        #expect(!eine.contains(.kameras))
        #expect(eine.contains(.bildHilfen))
        for teil in AufnahmeMenueTeil.allCases {
            #expect(!teil.zweck.isEmpty)
        }
    }

    // MARK: Plan-Seite

    static func planMitAbschnitten(_ video: Video) -> (plan: Plan, szene: Teil, ohne: Teil) {
        let abschnitte = [TeilAbschnitt(titel: "Frage", abSatz: 1, kameraWunsch: .b), TeilAbschnitt(abSatz: 0)]
        let szene = Teil(
            titel: "Elon", art: .sprechen, text: ["Satz eins.", "Satz zwei.", "Satz drei."], stichworte: ["Gründung", " ", "Raketen"],
            kameraWunsch: .a, abschnitte: abschnitte)
        let ohne = PlanBau.sprechen("", woerter: 6)
        let plan = Plan(videoId: video.id, abschnitte: [PlanBau.abschnitt("SpaceX", farbe: 2, ziel: 30, [szene, ohne])])
        return (plan, szene, ohne)
    }

    @Test("Gültige Abschnitte und ihre Sätze: geordnet nach Satz, Sätze bis zum nächsten Abschnitt")
    func abschnittSaetze() {
        let video = BestandHilfen.video("Plan")
        let bau = Self.planMitAbschnitten(video)
        let gueltig = PlanGliederung.gueltigeAbschnitte(von: bau.szene)
        #expect(gueltig.map { $0.abSatz } == [0, 1])
        #expect(PlanGliederung.saetze(von: bau.szene, abschnitt: 0) == [bau.szene.text[0]])
        #expect(PlanGliederung.saetze(von: bau.szene, abschnitt: 1) == [bau.szene.text[1], bau.szene.text[2]])
        #expect(PlanGliederung.saetze(von: bau.szene, abschnitt: 2).isEmpty)
    }

    @Test("Plan-Seite: Kapitel → Szene → Abschnitt mit Text, Kamera-Wunsch und Stand je Bereich")
    func planSeite() throws {
        let video = BestandHilfen.video("Plan")
        let bau = Self.planMitAbschnitten(video)
        let bestand = VideoBestand(video: video, stand: .geplant, bildStand: .geplant, teileMitBrauchbaremTake: [bau.szene.id])
        let seite = try #require(PlanSeite.bauen(plan: bau.plan, bestand: bestand, tempo: 150))
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: bestand, tempo: 150))
        #expect(seite.kapitel.count == 1)
        let kapitel = try #require(seite.kapitel.first)
        #expect(kapitel.name == "SpaceX")
        #expect(kapitel.standText == PlanSeite.standText(zuDrehen: timeline.kapitel[0].zuDrehen, gedreht: timeline.kapitel[0].gedreht))
        #expect(seite.standText == "Gedreht " + timeline.zaehlung.text)
        let erste = kapitel.szenen[0]
        #expect(erste.stand == .gedreht)
        #expect(erste.kameraText == "Kamera A")
        #expect(erste.saetze.isEmpty)
        #expect(erste.abschnitte.count == 2)
        #expect(erste.abschnitte[1].name == "Frage")
        #expect(erste.abschnitte[1].kameraText == "Kamera B")
        #expect(erste.abschnitte[0].kameraText == nil)
        #expect(erste.abschnitte[1].saetze == PlanGliederung.saetze(von: bau.szene, abschnitt: 1))
        let zweite = kapitel.szenen[1]
        #expect(zweite.abschnitte.isEmpty)
        #expect(zweite.saetze == bau.ohne.text)
        #expect(zweite.stand == .dran)
        #expect(PlanSeite.bauen(plan: nil, bestand: bestand, tempo: 150) == nil)
    }

    @Test("Video-Seite: Thema der Szene sind die Stichworte, leere fehlen; ohne Stichworte kein Thema")
    func thema() throws {
        let video = BestandHilfen.video("Plan")
        let bau = Self.planMitAbschnitten(video)
        let bestand = VideoBestand(video: video, stand: .geplant, bildStand: .geplant, teileMitBrauchbaremTake: [])
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: bestand, tempo: 150))
        #expect(timeline.szenen[0].thema == "Gründung · Raketen")
        #expect(timeline.szenen[1].thema == nil)
    }

    // MARK: Plan erstellen

    @Test("Plan erstellen: ohne KI zeigt es den Weg zum Verbinden, mit Claude „Planen lassen“, dann „Claude plant…“")
    func planErstellen() {
        let video = Kennung()
        #expect(PlanErstellen.stand(quelle: nil, auftrag: nil) == .keineKI)
        #expect(PlanErstellen.stand(quelle: .claude, auftrag: nil) == .bereit(.claude))
        let auftrag = PlanErstellen.auftrag(videoId: video, modus: .frei, jetzt: Zeitpunkt(millisekunden: 0))
        #expect(auftrag.art == .planErstellen)
        #expect(auftrag.angaben.contains(PlanErstellen.modusWort(.frei)))
        #expect(PlanErstellen.stand(quelle: .claude, auftrag: auftrag) == .plant(.claude))
        var fertig = auftrag
        fertig.status = .erledigt
        fertig.vorschlag = Plan(videoId: video, abschnitte: [])
        #expect(PlanErstellen.stand(quelle: .claude, auftrag: fertig) == .vorschlag(.claude))

        let ohne = PlanErstellen.bauen(stand: .keineKI, modus: .ablesen)
        #expect(ohne.zeile.contains("Konto"))
        #expect(ohne.hauptKnopf == "Claude verbinden")
        let plant = PlanErstellen.bauen(stand: .plant(.claude), modus: .ablesen)
        #expect(plant.titel == "Wartet auf Claude")
        #expect(plant.hauptKnopf == nil)
        #expect(!plant.modusWaehlbar)
        // Von Hand planen geht in jedem Stand (nichts wird gesperrt).
        #expect(!ohne.vonHandKnopf.isEmpty)
    }

    @Test("Schneiden: der Einstieg erscheint erst mit einem gedrehten Take")
    func schneiden() {
        #expect(!SchneidenEinstieg.sichtbar(zaehlung: nil))
        #expect(!SchneidenEinstieg.sichtbar(zaehlung: SzenenZaehlung(zuDrehen: [Kennung()], gedreht: 0)))
        #expect(SchneidenEinstieg.sichtbar(zaehlung: SzenenZaehlung(zuDrehen: [Kennung()], gedreht: 1)))
    }
}
